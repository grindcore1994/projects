import contextlib
import json
import math
import socket
import subprocess
import time
import uuid
from datetime import datetime, timezone
from urllib.parse import urlsplit

from factory_media import Comfy, Unavailable
from factory_state import FactoryError, ROOT


def cli(*args, raw=True, timeout=20):
    bundled = ROOT / ".factory/venv/bin/vastai"
    cmd = [str(bundled) if bundled.is_file() else "vastai", *map(str, args)]
    if raw:
        cmd.append("--raw")
    try:
        result = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, check=True)
        return json.loads(result.stdout) if raw else result.stdout.strip()
    except (OSError, ValueError, subprocess.SubprocessError) as exc:
        # CLI stderr can include request details and credentials.
        raise FactoryError(f"Vast CLI: команда {' '.join(args[:2])} не выполнена ({type(exc).__name__})") from exc


def offers(options):
    results = []
    for gpu in options["preferred"]:
        if not gpu.replace("_", "").isalnum():
            raise FactoryError("Некорректное имя GPU в vast.preferred")
        query = (f"gpu_name={gpu} num_gpus=1 verified=true rentable=true direct_port_count>=1 "
                 f"reliability>={options['min_reliability']} dph_total<={options['max_usd_per_hour']}")
        if options.get("wan_pilot"):
            query += " gpu_ram>=30 inet_down>=500 inet_down_cost<=0.003 inet_up_cost<=0.004 cuda_max_good>=12.8"
        rows = cli("search", "offers", query, "--type", "on-demand", "--storage", options["disk_gb"],
                   "--order", "dph_total", "--limit", 5)
        if not isinstance(rows, list):
            raise FactoryError("Vast вернул неизвестный формат списка предложений")
        for row in rows:
            rate = float(row["dph_total"])
            reliability = float(row.get("reliability", row.get("reliability2", 0)))
            if options.get("wan_pilot"):
                if not (0 <= float(row.get("inet_down_cost", -1)) <= 0.003
                        and 0 <= float(row.get("inet_up_cost", -1)) <= 0.004):
                    continue
                if float(row.get("gpu_ram", 0)) < 30000 or float(row.get("inet_down", 0)) < 500:
                    continue
            if 0 < rate <= options["max_usd_per_hour"] and options["min_reliability"] <= reliability <= 1:
                results.append(dict(id=int(row["id"]), gpu=row["gpu_name"], usd_per_hour=rate,
                                    reliability=reliability))
    return sorted(results, key=lambda offer: offer["usd_per_hour"])


def validate_limits(options, budget):
    for key in ("max_usd_per_hour", "lease_minutes", "startup_minutes", "idle_minutes", "disk_gb",
                "remote_port", "transfer_reserve_usd", "min_reliability"):
        value = options[key]
        if type(value) not in (int, float) or not math.isfinite(value) or value <= 0:
            raise FactoryError(f"vast.{key} должен быть положительным числом")
    if options["startup_minutes"] >= options["lease_minutes"]:
        raise FactoryError("Срок запуска Vast должен быть меньше срока аренды")
    for key in ("project_usd", "daily_usd"):
        value = budget[key]
        if type(value) not in (int, float) or not math.isfinite(value) or value <= 0:
            raise FactoryError(f"budget.{key} должен быть положительным числом")


def reserve(state, name, offer, options, budget):
    validate_limits(options, budget)
    now = time.time()
    utc_midnight = datetime.now(timezone.utc).replace(hour=0, minute=0, second=0, microsecond=0).timestamp()
    max_rate = options["max_usd_per_hour"]
    lease_seconds = options["lease_minutes"] * 60
    # Reserve for the full selected window plus teardown and data transfer.
    amount = math.ceil((max_rate * (lease_seconds + 120) / 3600 + options["transfer_reserve_usd"]) * 10000) / 10000
    label = "darkrec-" + uuid.uuid4().hex
    spent = None
    if options.get("wan_pilot") and "start_credit" in options:
        spent = options["start_credit"] - float(cli("show", "user")["credit"])
        if not math.isfinite(spent) or spent < 0:
            raise FactoryError("Не удалось сверить баланс Vast перед повторной арендой")
    with state.transaction():
        if state.project(name)["status"] != "active":
            raise FactoryError("Проект поставлен на паузу")
        if state.open_lease():
            raise FactoryError("Сначала завершите предыдущую аренду через factory cleanup")
        project_total = state.db.execute(
            "SELECT COALESCE(SUM(reserve_usd),0) FROM leases WHERE project=?", (name,)
        ).fetchone()[0]
        if spent is not None:
            # Keep full reservations in the daily ledger. For a retry, account
            # for observed debits and a buffer for delayed provider billing.
            project_total = spent + 0.10
        day_total = state.db.execute(
            "SELECT COALESCE(SUM(reserve_usd),0) FROM leases WHERE closed IS NULL OR closed>=?", (utc_midnight,)
        ).fetchone()[0]
        if round(project_total + amount, 4) > budget["project_usd"] or round(day_total + amount, 4) > budget["daily_usd"]:
            raise FactoryError(f"Лимит резерва не позволяет арендовать GPU. Следующая аренда резервирует ${amount:.4f}")
        state.db.execute(
            "INSERT INTO leases(label, project, offer, created, expires, reserve_usd, rate_usd) VALUES(?,?,?,?,?,?,?)",
            (label, name, offer["id"], now, now + lease_seconds, amount, max_rate),
        )
    return label


def create(state, name, options, budget, offer_id):
    validate_limits(options, budget)
    image = options["image"].strip()
    if not image:
        raise FactoryError("Укажите vast.image с установленным ComfyUI и моделями в config.local.toml")
    choices = offers(options)
    offer = next((row for row in choices if offer_id is None or row["id"] == offer_id), None)
    if not offer:
        raise FactoryError("Подходящее предложение Vast не найдено или выбранный оффер уже недоступен")
    if options.get("wan_pilot"):
        key = state.private / "pilot_ed25519"
        if not key.exists():
            subprocess.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-C", "darkrec-pilot",
                            "-f", str(key)], check=True, stdin=subprocess.DEVNULL)
        if not key.with_suffix(".pub").is_file():
            raise FactoryError("Нет публичной части SSH-ключа для теста")
        options["identity"] = str(key)
        instances()
    return launch(state, name, options, budget, offer, image)


def launch(state, name, options, budget, offer, image):
    label = reserve(state, name, offer, options, budget)
    result = cli("create", "instance", offer["id"], "--image", image, "--disk", options["disk_gb"],
                 "--ssh", "--direct", "--cancel-unavail", "--label", label)
    if not isinstance(result, dict) or result.get("success") is not True or not result.get("new_contract"):
        raise FactoryError(f"Vast не подтвердил аренду {label}. Проверьте её через factory cleanup")
    instance = int(result["new_contract"])
    state.db.execute("UPDATE leases SET instance=? WHERE label=?", (instance, label))
    if options.get("wan_pilot"):
        cli("attach", "ssh", instance, options["identity"] + ".pub", raw=False)
    return state.open_lease()


def instances():
    result = cli("show", "instances")
    if not isinstance(result, list) or not all(isinstance(row, dict) and "id" in row for row in result):
        raise FactoryError("Vast вернул неизвестный формат списка инстансов")
    return result


def cleanup(state, assume_missing=False):
    lease = state.open_lease()
    if lease is None:
        return False

    def matching(row):
        return row.get("label") == lease["label"] or (
            lease["instance"] is not None and int(row["id"]) == lease["instance"]
        )

    try:
        rows = [row for row in instances() if matching(row)]
        if lease["instance"] is None and not rows and not assume_missing:
            raise FactoryError(f"Неизвестен результат создания {lease['label']}. "
                               "Проверьте Vast и повторите cleanup после сверки")
        for row in rows:
            # Some Vast CLI versions discard the JSON response to destroy.
            cli("destroy", "instance", int(row["id"]), "-y", raw=False)
        if rows:
            for delay in (0, 2, 5, 10):
                time.sleep(delay)
                if not any(matching(row) for row in instances()):
                    break
            else:
                raise FactoryError("Удаление ещё не подтверждено. Повторите factory cleanup")
    except FactoryError as exc:
        state.db.execute("UPDATE leases SET error=? WHERE label=?", (str(exc), lease["label"]))
        raise

    with state.transaction():
        state.db.execute("UPDATE leases SET closed=?, error=NULL WHERE label=?", (time.time(), lease["label"]))
        state.db.execute(
            """UPDATE jobs SET status='failed', error='Аренда завершена до сохранения клипа'
               WHERE project=? AND endpoint=? AND status IN ('submitting','running','uncertain')""",
            (lease["project"], lease["label"]),
        )
    return True


@contextlib.contextmanager
def tunnel(lease, options, active):
    deadline = min(lease["expires"] - 30, time.time() + options["startup_minutes"] * 60)
    process = None
    try:
        while time.time() < deadline and active():
            rows = instances()
            row = next((row for row in rows if int(row["id"]) == lease["instance"]), None)
            if row:
                if row.get("dph_total") is not None and float(row["dph_total"]) > lease["rate_usd"]:
                    raise FactoryError("Фактическая почасовая ставка Vast выше установленного лимита")
                if row.get("actual_status") in ("exited", "offline"):
                    raise FactoryError(f"Vast не запустил контейнер ({row['actual_status']})")
                if row.get("actual_status") == "running":
                    url = urlsplit(cli("ssh-url", lease["instance"], raw=False))
                    if url.scheme != "ssh" or not url.hostname or not url.port or not url.username:
                        raise FactoryError("Vast вернул некорректный SSH URL")
                    with socket.socket() as sock:
                        sock.bind(("127.0.0.1", 0))
                        local_port = sock.getsockname()[1]
                    command = [
                        "ssh", "-N", "-o", "BatchMode=yes", "-o", "ExitOnForwardFailure=yes",
                        "-o", "StrictHostKeyChecking=accept-new", "-o", "ConnectTimeout=10",
                        "-p", str(url.port), "-L", f"127.0.0.1:{local_port}:127.0.0.1:{options['remote_port']}",
                        "--", f"{url.username}@{url.hostname}",
                    ]
                    if options.get("wan_pilot"):
                        command[1:2] = ["-T", "-i", options["identity"], "-o", "IdentitiesOnly=yes",
                                        "-o", "ForwardAgent=no", "-o", "ServerAliveInterval=20"]
                        command.extend(["cat >/tmp/darkrec-start.sh && (bash /tmp/darkrec-start.sh || "
                                        "{ echo 'Bootstrap failed; waiting 180s for repair' >&2; sleep 180; })"])
                        with (ROOT / "vast_wan.sh").open("rb") as script:
                            process = subprocess.Popen(command, stdin=script)
                    else:
                        process = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
                    comfy = Comfy(f"http://127.0.0.1:{local_port}")
                    while time.time() < deadline and active() and process.poll() is None:
                        try:
                            comfy.json("/system_stats")
                        except Unavailable:
                            time.sleep(2)
                        else:
                            yield comfy
                            return
                    if process.poll() is not None:
                        if process.returncode == 255 and options.get("wan_pilot"):
                            time.sleep(5)
                            continue
                        raise FactoryError("SSH-туннель к Vast завершился до подключения ComfyUI")
                    break
            time.sleep(5)
        raise FactoryError("ComfyUI на Vast не стал доступен до срока запуска или проект поставлен на паузу")
    finally:
        if process and process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
