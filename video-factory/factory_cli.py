import argparse
import json
import signal
import sys
import time
from pathlib import Path

import factory_vast as vast
from factory_agent import plan
from factory_media import export
from factory_state import FactoryError, State, config
from factory_worker import work


def parser():
    cli = argparse.ArgumentParser(prog="factory", description="Dark Rec Video Factory")
    subs = cli.add_subparsers(dest="action", required=True)
    for action in ("start", "status", "pause", "resume", "reject", "retry-failed", "export", "work", "plan"):
        sub = subs.add_parser(action)
        sub.add_argument("project")
        if action == "start":
            sub.add_argument("--backend", choices=("mock", "comfy", "vast"), default="mock")
            sub.add_argument("--workflow", default="ltx", help="ltx, wan или путь к JSON в формате ComfyUI API")
        if action == "work":
            sub.add_argument("--pilot-start-credit", type=float, help="Баланс Vast перед первой попыткой теста")
            sub.add_argument("--fhd-budget", type=float, help="Лимит одной аренды TON 618 в долларах")
            sub.add_argument("--sample-only", action="store_true")
            sub.add_argument("--comparison", action="store_true")
            sub.add_argument("--accept-budget", action="store_true")
            sub.add_argument("--offer", type=int)
            sub.add_argument("--watch", action="store_true", help="Ждать новых команд для локального проекта")
        if action == "plan":
            sub.add_argument("script", type=Path)
            sub.add_argument("--scenes", type=int)
        if action == "reject":
            sub.add_argument("scene")
            sub.add_argument("--reason", default="Клип отклонён после просмотра")
        if action == "retry-failed":
            sub.add_argument("--confirm-missing", metavar="SCENE",
                             help="Разрешить повтор после ручной сверки отсутствующего задания ComfyUI")
    agent = subs.add_parser("agent")
    agent.add_argument("mode", nargs="?", choices=("codex", "claude", "auto"))
    subs.add_parser("offers")
    cleanup = subs.add_parser("cleanup")
    cleanup.add_argument("--confirm-missing", action="store_true",
                         help="Закрыть неопределённую аренду после ручной сверки в Vast")
    subs.add_parser("watchdog", help="Завершить просроченную аренду, оставшуюся после сбоя воркера")
    for sub in ("offers", "work", "export"):
        subs.choices[sub].add_argument("--pilot", action="store_true", help="Минутный тест Wan на RTX 5090")
    return cli


def run(args, state, settings):
    action = args.action
    if getattr(args, "pilot", False):
        settings["vast"].update(wan_pilot=True, preferred=["RTX_5090"], disk_gb=80,
                                image="vastai/pytorch:@vastai-automatic-tag", lease_minutes=45,
                                startup_minutes=18, max_usd_per_hour=0.65, transfer_reserve_usd=0.25)
        settings["budget"]["project_usd"] = min(1.0, settings["budget"]["project_usd"])
        settings["export"]["pilot"] = True
    if action == "agent":
        if args.mode:
            state.set_agent(args.mode)
        return {"agent": state.agent()}
    if action == "offers":
        vast.validate_limits(settings["vast"], settings["budget"])
        return vast.offers(settings["vast"])
    if action == "cleanup":
        with state.lock("worker"):
            return {"closed": vast.cleanup(state, args.confirm_missing)}
    if action == "watchdog":
        lease = state.open_lease()
        if lease is None or lease["expires"] > time.time():
            return {"closed": False}
        with state.lock("worker"):
            lease = state.open_lease()
            return {"closed": bool(lease and lease["expires"] <= time.time() and vast.cleanup(state))}
    name = args.project
    if action == "plan":
        return plan(state, name, args.script, settings["agent"], args.scenes)
    if action == "start":
        state.start(name, args.workflow, args.backend)
        return state.status(name)
    project = state.project(name)
    if action in ("resume", "pause"):
        state.set_project(name, "active" if action == "resume" else "paused")
    if action == "reject":
        with state.lock(f"export-{name}"), state.transaction():
            state.reject(name, args.scene, args.reason, "done")
    if action == "retry-failed":
        if args.confirm_missing:
            with state.lock("worker"), state.transaction():
                state.reject(name, args.confirm_missing, "Оператор подтвердил отсутствие задания в ComfyUI",
                             "uncertain")
        return {"queued_again": state.retry_failed(name, settings["generation"]["max_retries"])}
    if action == "work":
        if name=="ton-h3-up" or args.fhd_budget is not None or args.sample_only:
            if (name!="ton-h3-up" or not args.accept_budget or args.pilot or args.comparison
                    or not args.fhd_budget or not 0 < args.fhd_budget <= settings["budget"]["project_usd"]):
                raise FactoryError("Для ton-h3-up нужны --fhd-budget и --accept-budget")
            from factory_compare import compare
            from factory_fhd import master
            if state.status(name)["state"]!="done":
                compare(state,name,args.fhd_budget,args.sample_only)
            if state.status(name)["state"]=="done":
                print(master(state))
            return state.status(name)
        if args.comparison:
            if name not in ("ton-h3","ton-ltx") or not args.accept_budget or args.pilot:
                raise FactoryError("Требуется ton-h3 или ton-ltx и --accept-budget")
            from factory_compare import compare
            compare(state, name)
            return state.status(name)
        if args.pilot:
            from factory_media import load_workflow
            if args.pilot_start_credit is not None:
                settings["vast"]["start_credit"] = args.pilot_start_credit
            if (project["backend"] != "vast" or json.loads(project["workflow"]) != load_workflow("wan")
                    or len(state.jobs(name)) != 8):
                raise FactoryError("Для теста требуется проект Vast с графом Wan и восемью сценами")
        if args.watch and project["backend"] == "vast":
            raise FactoryError("--watch доступен для mock и comfy. Vast запускается ограниченными сессиями")
        with state.lock("worker"):
            while True:
                work(state, name, settings, args.accept_budget, args.offer, automatic=args.pilot)
                if not args.watch:
                    break
                time.sleep(3)
    if action == "export" and name=="ton-h3-up":
        from factory_fhd import master
        with state.lock(f"export-{name}"):
            return {"video":str(master(state))}
    if action == "export":
        with state.lock(f"export-{name}"):
            return {"video": str(export(state, name, settings["export"]))}
    return state.status(name)


def main():
    def stop(signum, frame):
        raise KeyboardInterrupt

    signal.signal(signal.SIGTERM, stop)
    try:
        result = run(parser().parse_args(), State(), config())
        print(json.dumps(result, indent=2, ensure_ascii=False))
    except (FactoryError, OSError, ValueError) as exc:
        print(str(exc), file=sys.stderr)
        sys.exit(1)
    except KeyboardInterrupt:
        sys.exit(130)
