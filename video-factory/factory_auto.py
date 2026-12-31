"""One-click macOS entry point for the shared production queue."""
import hashlib
import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

from factory_agent import plan
from factory_media import Comfy, Unavailable, export, load_workflow, verify_video
from factory_state import FactoryError, State, config, validate_storyboard
from factory_worker import work

COMFY = Path.home() / "Developer/local-ai/ComfyUI"
MODEL_FILES = {
    "diffusion_models/wan2.2_ti2v_5B_fp16.safetensors": "Wan_2.2_ComfyUI_Repackaged",
    "vae/wan2.2_vae.safetensors": "Wan_2.2_ComfyUI_Repackaged",
    "text_encoders/umt5_xxl_fp8_e4m3fn_scaled.safetensors": "Wan_2.1_ComfyUI_repackaged",
}


def dialog(script, *args):
    result = subprocess.run(["osascript", "-e", "on run argv", "-e", script, "-e", "end run", *args],
                            capture_output=True, text=True)
    if result.returncode:
        if "-128" in result.stderr:
            raise SystemExit(0)
        raise FactoryError("Не удалось открыть окно macOS. " + result.stderr.strip())
    return result.stdout.strip()


def choose(text, yes, no):
    result = dialog('return button returned of (display dialog (item 1 of argv) with title "Dark Rec" '
                    'buttons {item 2 of argv, item 3 of argv} default button 1)', text, no, yes)
    return result == yes


def prepare(state, source, settings):
    raw = source.read_bytes()
    name = "film-" + hashlib.sha256(raw).hexdigest()[:20]
    folder = state.project_dir(name)
    folder.mkdir(parents=True, exist_ok=True)
    board = folder / "storyboard.json"
    if not board.exists():
        if source.suffix.lower() == ".json":
            data = json.loads(raw)
            validate_storyboard(data)
            temp = folder / "storyboard.tmp"
            temp.write_bytes(raw)
            temp.replace(board)
        else:
            if source.suffix.lower() in (".docx", ".rtf"):
                raw = subprocess.check_output(["textutil", "-convert", "txt", "-stdout", str(source.resolve())])
            script = folder / "script.txt"
            script.write_text(raw.decode("utf-8-sig"))
            print("Готовлю раскадровку по сценарию…")
            plan(state, name, script, settings["agent"], None)
    scenes = validate_storyboard(json.loads(board.read_text()))
    summary = folder / "Раскадровка.txt"
    summary.write_text("\n\n".join(f"Сцена {i} · {scene['id']}\n{scene['prompt']}"
                                   for i, scene in enumerate(scenes, 1)))
    print(f"Раскадровка готова. Сцен — {len(scenes)}.\n{summary}")
    return name, summary


def install_wan():
    models = COMFY / "models"
    missing = [key for key in MODEL_FILES if not (models / key).is_file()]
    if not missing:
        return True
    if not choose("Раскадровка готова. Для видео на Mac нужно один раз скачать модели Wan "
                  "(полный комплект около 18 ГБ). Рендер на Mac может занять много времени. "
                  "Можно отложить его и вернуться с тем же файлом.", "Скачать и начать", "Только раскадровка"):
        return False
    if shutil.disk_usage(models).free < 23_000_000_000:
        raise FactoryError("Для установки полного комплекта Wan нужно около 23 ГБ свободного места с запасом.")
    for key in missing:
        target = models / key
        target.parent.mkdir(exist_ok=True)
        partial = target.with_suffix(".partial")
        url = f"https://huggingface.co/Comfy-Org/{MODEL_FILES[key]}/resolve/main/split_files/{key}"
        print(f"Скачиваю {target.name}…")
        subprocess.run(["curl", "-fL", "--retry", "3", "--progress-bar", "-C", "-", "-o", str(partial), url],
                       check=True)
        with partial.open("rb") as file:
            size = int.from_bytes(file.read(8), "little")
            if not 0 < size < 100_000_000:
                raise FactoryError(f"Некорректный файл {target.name}")
            tensors = json.loads(file.read(size))
            end = max(v["data_offsets"][1] for k, v in tensors.items() if k != "__metadata__")
            if partial.stat().st_size != end + size + 8:
                raise FactoryError(f"Модель {target.name} скачана не полностью")
        partial.replace(target)
    return True


def local_server(state, settings):
    url = settings["comfy"]["url"]
    client = Comfy(url)
    try:
        client.json("/system_stats")
        return True
    except Unavailable:
        if url != "http://127.0.0.1:8188" or not (COMFY / ".venv/bin/python").exists():
            raise FactoryError("Нет подключения к настроенному ComfyUI. Раскадровка сохранена.")
    if not install_wan():
        return False
    print("Запускаю ComfyUI на Mac…")
    log = state.private / "comfy.log"
    with log.open("ab") as stream:
        process = subprocess.Popen(
            [str(COMFY / ".venv/bin/python"), "main.py", "--listen", "127.0.0.1", "--port", "8188",
             "--preview-method", "none", "--cache-none", "--disable-smart-memory"],
            cwd=COMFY, stdout=stream, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL,
            start_new_session=True, env={**os.environ, "PYTORCH_ENABLE_MPS_FALLBACK": "1"},
        )
    for _ in range(90):
        if process.poll() is not None:
            break
        try:
            client.json("/system_stats")
            return True
        except Unavailable:
            time.sleep(1)
    raise FactoryError(f"ComfyUI не запустился. Подробности в {log}")


def run(state, source, settings):
    name, summary = prepare(state, source, settings)
    folder = summary.parent
    exists = state.db.execute("SELECT 1 FROM projects WHERE id=?", (name,)).fetchone()
    status = state.status(name) if exists else None
    if status and status["state"] == "done":
        movie = folder / "output/assembly.mp4"
        if movie.exists() and movie.stat().st_mtime_ns >= max(
            (folder / job["path"]).stat().st_mtime_ns for job in state.jobs(name)
        ):
            verify_video(movie, timeout=None)
            return movie
    else:
        paid = status["backend"] == "vast" if status else bool(settings["vast"]["image"])
        if paid:
            options = settings["vast"]
            if state.open_lease():
                raise FactoryError("Осталась незакрытая аренда Vast. Сначала нужно проверить её статус.")
            if not choose(f"Подтвердить одну аренду Vast на {options['lease_minutes']} мин. со ставкой до "
                          f"${options['max_usd_per_hour']}/ч? Трафик и хранение могут оплачиваться отдельно.",
                          "Арендовать", "Только раскадровка"):
                return summary
        elif not local_server(state, settings):
            return summary
        if not exists:
            workflow = "ltx" if paid else "wan"
            if not paid:
                client = Comfy(settings["comfy"]["url"])
                for workflow in ("wan", "ltx"):
                    try:
                        client.preflight(json.dumps(load_workflow(workflow)))
                        break
                    except FactoryError:
                        if workflow == "ltx":
                            raise FactoryError("ComfyUI запущен, но подходящие модели не найдены. "
                                               "Раскадровка сохранена. Проверьте комплект Wan или LTX.")
            state.start(name, workflow, "vast" if paid else "comfy")
        if state.status(name)["state"] == "paused":
            state.set_project(name, "active")
        if paid:
            state.retry_failed(name, settings["generation"]["max_retries"])
        work(state, name, settings, paid, None, automatic=True)
        status = state.status(name)
        if status["state"] == "paused" or status["scenes"]["uncertain"]:
            raise FactoryError("Работа приостановлена. Откройте тот же сценарий для продолжения.")
        if status["state"] != "done":
            raise FactoryError(f"Готово {status['scenes']['done']} из {status['total']}. "
                               "Прогресс сохранён. " + (status["issues"][0]["error"][:300]
                                                      if status["issues"] else "Сессия завершена."))
    print("Собираю итоговое видео…")
    with state.lock(f"export-{name}"):
        return export(state, name, settings["export"])


def main():
    source = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(dialog(
        'return POSIX path of (choose file with prompt "Выберите сценарий. Текст будет передан '
        'планировщику Codex или Claude. Готовую раскадровку можно выбрать в JSON." '
        'of type {"txt", "md", "docx", "rtf", "json"})'))
    state = State()
    with state.lock("worker"):
        result = run(state, source, config())
    print(f"Готово!\n{result}")
    subprocess.run(["open", str(result)], check=True)


if __name__ == "__main__":
    try:
        main()
    except (FactoryError, OSError, ValueError, subprocess.SubprocessError) as exc:
        print(exc)
        dialog('display dialog (item 1 of argv) with title "Dark Rec" buttons {"Закрыть"}', str(exc)[:500])
        sys.exit(1)
