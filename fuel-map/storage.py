"""Small database adapter for local SQLite and production PostgreSQL."""

from __future__ import annotations

import os
import sqlite3
from pathlib import Path


DATABASE_URL = os.getenv("DATABASE_URL", "")
BACKEND = os.getenv("STORAGE_BACKEND", "postgres" if DATABASE_URL else "")
SQLITE_PATH = Path(os.getenv("TANK_DB", Path(__file__).parent / "tank.db"))


class Database:
    def __init__(self, connection, postgres: bool):
        self.connection = connection
        self.postgres = postgres

    def _sql(self, statement: str) -> str:
        return statement.replace("?", "%s") if self.postgres else statement

    def execute(self, statement: str, params=()):
        return self.connection.execute(self._sql(statement), params)

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc, traceback):
        if exc_type:
            self.connection.rollback()
        else:
            self.connection.commit()
        self.connection.close()


def connect() -> Database:
    if BACKEND == "postgres":
        if not DATABASE_URL:
            raise RuntimeError("DATABASE_URL is required for STORAGE_BACKEND=postgres")
        try:
            import psycopg
            from psycopg.rows import dict_row
        except ImportError as exc:
            raise RuntimeError("Install requirements.txt for PostgreSQL support") from exc
        return Database(psycopg.connect(DATABASE_URL, row_factory=dict_row), True)
    if BACKEND != "sqlite":
        raise RuntimeError("Set STORAGE_BACKEND=postgres or explicitly choose STORAGE_BACKEND=sqlite for local use")
    connection = sqlite3.connect(SQLITE_PATH, timeout=10)
    connection.row_factory = sqlite3.Row
    return Database(connection, False)


def is_integrity_error(exc: Exception) -> bool:
    if isinstance(exc, sqlite3.IntegrityError):
        return True
    return exc.__class__.__name__ in {"IntegrityError", "UniqueViolation"}


SCHEMA = [
    """CREATE TABLE IF NOT EXISTS schema_migrations(
      version INTEGER PRIMARY KEY, applied_at INTEGER NOT NULL
    )""",
    """CREATE TABLE IF NOT EXISTS sessions(
      id TEXT PRIMARY KEY, created_at INTEGER NOT NULL, free_day TEXT,
      free_station TEXT, access_until INTEGER NOT NULL DEFAULT 0,
      telegram_id TEXT, autopay INTEGER NOT NULL DEFAULT 0, account_id TEXT
    )""",
    """CREATE TABLE IF NOT EXISTS notify_codes(
      code TEXT PRIMARY KEY, session_id TEXT NOT NULL, config TEXT NOT NULL,
      expires_at INTEGER NOT NULL, consumed_at INTEGER, telegram_id TEXT
    )""",
    """CREATE TABLE IF NOT EXISTS payments(
      id TEXT PRIMARY KEY, session_id TEXT NOT NULL, plan TEXT NOT NULL,
      amount INTEGER NOT NULL, status TEXT NOT NULL, created_at INTEGER NOT NULL,
      expires_at INTEGER NOT NULL, idempotency_key TEXT NOT NULL UNIQUE,
      provider_id TEXT UNIQUE, recurring INTEGER NOT NULL DEFAULT 0,
      refunded_at INTEGER, checkout_url TEXT, buyer_email TEXT
    )""",
    """CREATE TABLE IF NOT EXISTS subscriptions(
      telegram_id TEXT PRIMARY KEY, session_id TEXT NOT NULL, config TEXT NOT NULL,
      access_until INTEGER NOT NULL DEFAULT 0, autopay INTEGER NOT NULL DEFAULT 0,
      updated_at INTEGER NOT NULL, active INTEGER NOT NULL DEFAULT 1,
      last_checked_at INTEGER NOT NULL DEFAULT 0, last_sent_at INTEGER NOT NULL DEFAULT 0
    )""",
    """CREATE TABLE IF NOT EXISTS webhook_events(
      provider_event_id TEXT PRIMARY KEY, received_at INTEGER NOT NULL
    )""",
    """CREATE TABLE IF NOT EXISTS geocode_cache(
      query TEXT PRIMARY KEY, result TEXT NOT NULL, fetched_at INTEGER NOT NULL
    )""",
    """CREATE TABLE IF NOT EXISTS rate_limits(
      key TEXT PRIMARY KEY, next_allowed_at INTEGER NOT NULL
    )""",
    """CREATE TABLE IF NOT EXISTS notification_deliveries(
      idempotency_key TEXT PRIMARY KEY, telegram_id TEXT NOT NULL,
      station_id TEXT NOT NULL, fingerprint TEXT NOT NULL,
      delivery_status TEXT NOT NULL, created_at INTEGER NOT NULL
    )""",
    """CREATE TABLE IF NOT EXISTS cron_runs(
      run_key TEXT PRIMARY KEY, started_at INTEGER NOT NULL,
      completed_at INTEGER, stats TEXT
    )""",
    """CREATE TABLE IF NOT EXISTS recovery_keys(
      token_hash TEXT PRIMARY KEY, account_id TEXT NOT NULL UNIQUE,
      created_at INTEGER NOT NULL
    )""",
    """CREATE TABLE IF NOT EXISTS chat_messages(
      id TEXT PRIMARY KEY, city TEXT NOT NULL, user_id TEXT NOT NULL,
      display_name TEXT NOT NULL, body TEXT NOT NULL, created_at INTEGER NOT NULL
    )""",
    "CREATE INDEX IF NOT EXISTS chat_messages_city_time ON chat_messages(city, created_at)",
    """CREATE TABLE IF NOT EXISTS advertising_inquiries(
      id TEXT PRIMARY KEY, name TEXT NOT NULL, platform TEXT NOT NULL,
      contact TEXT NOT NULL, topic TEXT NOT NULL, created_at INTEGER NOT NULL
    )""",
]


def init_db(timestamp: int) -> None:
    with connect() as db:
        for statement in SCHEMA:
            db.execute(statement)
        # Migration for databases created by the first prototype.
        columns = {
            "active": "INTEGER NOT NULL DEFAULT 1",
            "last_checked_at": "INTEGER NOT NULL DEFAULT 0",
            "last_sent_at": "INTEGER NOT NULL DEFAULT 0",
        }
        if db.postgres:
            for name, definition in columns.items():
                db.execute(f"ALTER TABLE subscriptions ADD COLUMN IF NOT EXISTS {name} {definition}")
            existing = set(columns)
        else:
            existing = {row["name"] for row in db.execute("PRAGMA table_info(subscriptions)").fetchall()}
        for name, definition in columns.items():
            if name not in existing:
                db.execute(f"ALTER TABLE subscriptions ADD COLUMN {name} {definition}")
        payment_columns = {
            "checkout_url": "TEXT",
            "buyer_email": "TEXT",
        }
        if db.postgres:
            for name, definition in payment_columns.items():
                db.execute(f"ALTER TABLE payments ADD COLUMN IF NOT EXISTS {name} {definition}")
            payment_existing = set(payment_columns)
        else:
            payment_existing = {row["name"] for row in db.execute("PRAGMA table_info(payments)").fetchall()}
        for name, definition in payment_columns.items():
            if name not in payment_existing:
                db.execute(f"ALTER TABLE payments ADD COLUMN {name} {definition}")
        identity_columns = {"account_id": "TEXT"}
        if db.postgres:
            for name, definition in identity_columns.items():
                db.execute(f"ALTER TABLE sessions ADD COLUMN IF NOT EXISTS {name} {definition}")
            identity_existing = set(identity_columns)
        else:
            identity_existing = {row["name"] for row in db.execute("PRAGMA table_info(sessions)").fetchall()}
        for name, definition in identity_columns.items():
            if name not in identity_existing:
                db.execute(f"ALTER TABLE sessions ADD COLUMN {name} {definition}")
        db.execute(
            "INSERT INTO schema_migrations(version,applied_at) VALUES(?,?) ON CONFLICT(version) DO NOTHING",
            (1, timestamp),
        )
