import os
import sys
sys.path.append(os.getenv("RESOLVE_SCRIPT_API", "/Library/Application Support/Blackmagic Design/DaVinci Resolve/Developer/Scripting") + "/Modules")
import DaVinciResolveScript as dvr

def connect():
    app = dvr.scriptapp("Resolve")
    if not app:
        raise RuntimeError("Start DaVinci Resolve and enable local scripting")
    manager = app.GetProjectManager()
    return app, manager, manager.GetCurrentProject()
