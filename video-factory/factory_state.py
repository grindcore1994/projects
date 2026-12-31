import contextlib
import fcntl
import json
import os
import re
import sqlite3
import time
import tomllib
import uuid
from pathlib import Path


ROOT = Path(__file__).resolve().parent
PROJECT_ID = re.compile(r"[A-Za-z0-9][A-Za-z0-9_-]{0,63}")
SCENE_SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "required": ["scenes"],
    "properties": {
        "scenes": {
            "type": "array",
            "items": {
                "type": "object",
                "additionalProperties": False,
                "required": ["id", "prompt"],
                "properties": {"id": {"type": "string"}, "prompt": {"type": "string"}},
            },
        },
    },
}


class FactoryError(Exception):
    pass


def config():
    result = tomllib.loads((ROOT / "config.toml").read_text())
    path = ROOT / "config.local.toml"
    if path.exists():
        for section, overrides in tomllib.loads(path.read_text()).items():
            result[section].update(overrides)
    if "FACTORY_COMFY_URL" in os.environ:
        result["comfy"]["url"] = os.environ["FACTORY_COMFY_URL"]
    return result


class State:
    def __init__(self):
        self.home = Path(os.environ.get("FACTORY_HOME", ROOT)).resolve()
        self.private = self.home / ".factory"
        self.private.mkdir(parents=True, exist_ok=True)
        self.db = sqlite3.connect(self.private / "state.db", timeout=10, isolation_level=None)
        self.db.row_factory = sqlite3.Row
        self.db.execute("PRAGMA journal_mode=WAL")
        self.db.execute("PRAGMA foreign_keys=ON")
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS projects (
                id TEXT PRIMARY KEY, backend TEXT NOT NULL, workflow TEXT NOT NULL,
                status TEXT NOT NULL DEFAULT 'paused', error TEXT
            );
            CREATE TABLE IF NOT EXISTS jobs (
                project TEXT NOT NULL REFERENCES projects(id), scene TEXT NOT NULL,
                position INTEGER NOT NULL, prompt TEXT NOT NULL,
                status TEXT NOT NULL DEFAULT 'queued', attempts INTEGER NOT NULL DEFAULT 0,
                request_id TEXT, remote_id TEXT, endpoint TEXT, submitted REAL,
                path TEXT, sha256 TEXT, error TEXT, seconds REAL,
                PRIMARY KEY (project, scene), UNIQUE (project, position)
            );
            CREATE TABLE IF NOT EXISTS settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS leases (
                label TEXT PRIMARY KEY, project TEXT NOT NULL REFERENCES projects(id),
                offer INTEGER NOT NULL, instance INTEGER,
                created REAL NOT NULL, expires REAL NOT NULL, closed REAL,
                reserve_usd REAL NOT NULL, rate_usd REAL NOT NULL, error TEXT
            );
            CREATE UNIQUE INDEX IF NOT EXISTS one_open_lease ON leases ((1)) WHERE closed IS NULL;
        """)

    @contextlib.contextmanager
    def transaction(self):
        self.db.execute("BEGIN IMMEDIATE")
        try:
            yield
        except BaseException:
            self.db.rollback()
            raise
        else:
            self.db.commit()

    @contextlib.contextmanager
    def lock(self, name):
        with (self.private / f"{name}.lock").open("a") as file:
            try:
                fcntl.flock(file, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError as exc:
                raise FactoryError(f"Операция {name} уже выполняется") from exc
            yield

    def project_dir(self, name):
        if not PROJECT_ID.fullmatch(name):
            raise FactoryError("ID проекта должен содержать максимум 64 латинские буквы, цифры, дефисы или подчёркивания")
        return self.home / "projects" / name

    def project(self, name):
        self.project_dir(name)
        row = self.db.execute("SELECT * FROM projects WHERE id=?", (name,)).fetchone()
        if row is None:
            raise FactoryError(f"Проект {name} не импортирован через factory start")
        return row

    def jobs(self, name):
        return list(self.db.execute("SELECT * FROM jobs WHERE project=? ORDER BY position", (name,)))

    def status(self, name):
        project = self.project(name)
        jobs = self.jobs(name)
        counts = {key: sum(job["status"] == key for job in jobs) for key in
                  ("queued", "submitting", "running", "done", "failed", "uncertain")}
        lease = self.open_lease()
        reserved = self.db.execute(
            "SELECT COALESCE(SUM(reserve_usd),0) FROM leases WHERE project=?", (name,)
        ).fetchone()[0]
        completed = [j["seconds"] for j in jobs if j["status"] == "done" and j["seconds"] is not None]
        return dict(project=name, backend=project["backend"], state=project["status"],
                    error=project["error"], agent=self.agent(), scenes=counts, total=len(jobs),
                    mean_seconds_per_clip=round(sum(completed) / len(completed), 2) if completed else None,
                    reserved_usd=round(reserved, 4),
                    lease=dict(lease) if lease and lease["project"] == name else None,
                    issues=[dict(scene=j["scene"], error=j["error"]) for j in jobs if j["error"]])

    def set_project(self, name, status, error=None):
        self.db.execute("UPDATE projects SET status=?, error=? WHERE id=?", (status, error, name))

    def agent(self):
        row = self.db.execute("SELECT value FROM settings WHERE key='agent'").fetchone()
        return row[0] if row else "auto"

    def set_agent(self, value):
        self.db.execute("INSERT OR REPLACE INTO settings VALUES ('agent', ?)", (value,))

    def start(self, name, workflow, backend):
        location = self.project_dir(name)
        with self.transaction():
            existing = self.db.execute("SELECT status FROM projects WHERE id=?", (name,)).fetchone()
            if existing:
                return
            scenes = validate_storyboard(json.loads((location / "storyboard.json").read_text()))
            from factory_media import load_workflow
            graph = load_workflow(workflow)
            self.db.execute("INSERT INTO projects VALUES (?, ?, ?, 'active', NULL)",
                            (name, backend, json.dumps(graph)))
            self.db.executemany("INSERT INTO jobs(project, scene, position, prompt) VALUES (?, ?, ?, ?)",
                                [(name, scene["id"], i, scene["prompt"]) for i, scene in enumerate(scenes)])

    def claim(self, name, endpoint):
        with self.transaction():
            if self.project(name)["status"] != "active":
                return None
            job = self.db.execute("SELECT * FROM jobs WHERE project=? AND status='queued' ORDER BY position LIMIT 1",
                                  (name,)).fetchone()
            if job is None:
                return None
            self.update_job(job, status="submitting", request_id=str(uuid.uuid4()),
                            endpoint=endpoint, submitted=time.time(), attempts=job["attempts"] + 1,
                            remote_id=None, error=None)
            return self.db.execute("SELECT * FROM jobs WHERE project=? AND scene=?",
                                   (name, job["scene"])).fetchone()

    def update_job(self, job, **fields):
        changes = ", ".join(f"{key}=?" for key in fields)
        self.db.execute(f"UPDATE jobs SET {changes} WHERE project=? AND scene=?",
                        (*fields.values(), job["project"], job["scene"]))

    def retry_failed(self, name, limit):
        with self.transaction():
            self.project(name)
            cursor = self.db.execute(
                "UPDATE jobs SET status='queued', error=NULL WHERE project=? AND status='failed' AND attempts<?",
                (name, 1 + limit),
            )
            return cursor.rowcount

    def reject(self, name, scene, reason, expected):
        cursor = self.db.execute(
            "UPDATE jobs SET status='failed', error=? WHERE project=? AND scene=? AND status=?",
            (reason, name, scene, expected),
        )
        if not cursor.rowcount:
            raise FactoryError(f"Сцена {scene} отсутствует или её статус отличается от {expected}")
        if expected == "done":
            self.db.execute("UPDATE projects SET status='paused' WHERE id=? AND status='done'", (name,))

    def open_lease(self):
        return self.db.execute("SELECT * FROM leases WHERE closed IS NULL").fetchone()


def validate_storyboard(data):
    if not isinstance(data, dict) or not isinstance(data.get("scenes"), list):
        raise FactoryError("storyboard.json должен содержать массив scenes")
    scenes = data["scenes"]
    if not scenes or len(scenes) > 2000:
        raise FactoryError("В раскадровке должно быть от 1 до 2000 сцен")
    seen = set()
    for scene in scenes:
        if not isinstance(scene, dict):
            raise FactoryError("Каждая сцена должна содержать id и prompt")
        key, prompt = scene.get("id"), scene.get("prompt")
        if not isinstance(key, str) or not PROJECT_ID.fullmatch(key) or key in seen:
            raise FactoryError("ID сцен должны быть уникальны и состоять из латинских букв, цифр, дефисов и подчёркиваний")
        if not isinstance(prompt, str) or not prompt.strip() or len(prompt) > 8000:
            raise FactoryError(f"У сцены {key} должен быть промпт длиной до 8000 символов")
        seen.add(key)
    return scenes
