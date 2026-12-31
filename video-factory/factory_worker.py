import time

import factory_vast as vast
from factory_media import Comfy, Unavailable, VideoError, graph_for, simulate
from factory_state import FactoryError


IN_FLIGHT = ("submitting", "running", "uncertain")


def output_for(state, job):
    return state.project_dir(job["project"]) / "output" / "clips" / f"{job['scene']}-{job['attempts']:02d}.mp4"


def finish(state, job, output, digest):
    state.update_job(job, status="done", path=str(output.relative_to(state.project_dir(job["project"]))),
                     sha256=digest, seconds=round(time.time() - job["submitted"], 2), error=None)


def settle(state, job, comfy, endpoint, deadline):
    if job["endpoint"] != endpoint:
        raise FactoryError("Активное задание привязано к другому адресу ComfyUI")
    output = output_for(state, job)
    while time.time() < deadline:
        try:
            remote, item = comfy.inspect(job)
            if remote is not None:
                state.update_job(job, status="running", remote_id=remote, error=None)
                job = dict(job, remote_id=remote)
            if item is not None:
                finish(state, job, output, comfy.download(item, output, deadline))
                return
        except Unavailable:
            pass
        except VideoError as exc:
            state.update_job(job, status="failed", error=str(exc))
            return
        time.sleep(min(2, max(0, deadline - time.time())))
    state.update_job(job, status="uncertain", error="Истёк срок ожидания. Повторный запуск проверит историю ComfyUI")


def process(state, project, settings, comfy=None, endpoint="mock", expiry=float("inf"), automatic=False):
    name = project["id"]
    job_timeout = settings["comfy"]["job_timeout_seconds"]
    idle_deadline = None
    while time.time() < expiry:
        jobs = state.jobs(name)
        pending = next((job for job in jobs if job["status"] in IN_FLIGHT), None)
        if pending and comfy:
            # Give an older submission a short history lookup after a worker restart.
            end = max(pending["submitted"] + job_timeout, time.time() + 8)
            settle(state, pending, comfy, endpoint, min(expiry, end))
            if any(job["status"] == "uncertain" for job in state.jobs(name)):
                return
            idle_deadline = None
            continue
        if state.project(name)["status"] != "active":
            return
        if not pending and not any(job["status"] == "queued" for job in jobs):
            counts = state.status(name)["scenes"]
            if counts["done"] == len(jobs):
                state.db.execute("UPDATE projects SET status='done' WHERE id=? AND status='active'", (name,))
                return
            if automatic:
                if state.retry_failed(name, settings["generation"]["max_retries"]):
                    print("Повторяю неудачные сцены…")
                    continue
                return
            if expiry == float("inf"):
                return
            idle_deadline = idle_deadline or time.time() + settings["vast"]["idle_minutes"] * 60
            if time.time() >= idle_deadline:
                return
            time.sleep(min(2, max(0, expiry - time.time())))
            continue

        job = pending or state.claim(name, endpoint)
        if job is None:
            continue
        idle_deadline = None
        output = output_for(state, job)
        if automatic:
            print(f"Сцена {job['position'] + 1} из {len(jobs)} · попытка {job['attempts']}")
        try:
            if comfy is None:
                finish(state, job, output, simulate(output))
            else:
                remote = comfy.submit(job, graph_for(project["workflow"], job))
                state.update_job(job, status="running", remote_id=remote)
        except VideoError as exc:
            state.update_job(job, status="failed", error=str(exc))
        except Unavailable:
            # Transport failure is ambiguous. Reconcile this request before any new submission.
            continue


def work(state, name, settings, accept_budget, offer_id, automatic=False):
    project = state.project(name)
    backend = project["backend"]
    if backend != "vast" and (accept_budget or offer_id is not None):
        raise FactoryError("--accept-budget и --offer действуют только для проектов с backend vast")
    if backend == "mock":
        process(state, project, settings, automatic=automatic)
    elif backend == "comfy":
        base = settings["comfy"]["url"]
        comfy = Comfy(base)
        comfy.json("/system_stats")
        if project["status"] == "active" and any(job["status"] == "queued" for job in state.jobs(name)):
            comfy.preflight(project["workflow"])
        process(state, project, settings, comfy, base, automatic=automatic)
    else:
        if state.open_lease():
            vast.cleanup(state)
        if project["status"] != "active" or not any(job["status"] == "queued" for job in state.jobs(name)):
            return
        if not accept_budget:
            raise FactoryError("Для новой аренды Vast нужен явный флаг --accept-budget")
        try:
            lease = vast.create(state, name, settings["vast"], settings["budget"], offer_id)
            active = lambda: state.project(name)["status"] == "active"
            with vast.tunnel(lease, settings["vast"], active) as comfy:
                comfy.preflight(project["workflow"])
                process(state, project, settings, comfy, lease["label"], lease["expires"] - 30, automatic)
        finally:
            vast.cleanup(state)
