"""Vercel Python function entry point."""
import os

if os.getenv("DEMO_EPHEMERAL_STORAGE") == "1":
    os.environ.setdefault("STORAGE_BACKEND", "sqlite")
    os.environ.setdefault("TANK_DB", "/tmp/polny-bak.db")
    os.environ.setdefault("BASE_URL", "https://" + os.getenv("VERCEL_PROJECT_PRODUCTION_URL", "polny-bak-rf.vercel.app"))
else:
    required = ["DATABASE_URL", "APP_SECRET", "CRON_SECRET", "BASE_URL"]
    missing = [name for name in required if not os.getenv(name)]
    if missing:
        raise RuntimeError("Missing required production environment: " + ", ".join(missing))
    if os.getenv("PAYMENT_MODE", "mock") != "lava":
        raise RuntimeError("Production payments require PAYMENT_MODE=lava; mock checkout is for local development only")
    os.environ.setdefault("STORAGE_BACKEND", "postgres")
os.environ.setdefault("PAYMENT_MODE", "mock")

from server import App, init_db

init_db()

class handler(App):
    pass
