# -*- coding: utf-8 -*-
"""Рендер таймлайна рилса в MP4. usage: render_reel.py <папка рилса>"""
import json, os, sys, time, pathlib
from resolve import connect

REEL = pathlib.Path(sys.argv[1]).expanduser()
cfg = json.load(open(REEL / "reel.json"))
out = REEL / "render"
out.mkdir(exist_ok=True)

resolve, pm, _ = connect()
proj = pm.GetCurrentProject()
if proj.GetName() != cfg["project"]:
    proj = pm.LoadProject(cfg["project"])

tl = next((proj.GetTimelineByIndex(i + 1) for i in range(proj.GetTimelineCount())
           if proj.GetTimelineByIndex(i + 1).GetName() == cfg["timeline"]), None)
if not tl:
    raise SystemExit("нет таймлайна " + cfg["timeline"])
proj.SetCurrentTimeline(tl)
resolve.OpenPage("deliver")

name = cfg.get("out_name", "reel")
proj.DeleteAllRenderJobs()
proj.SetCurrentRenderFormatAndCodec("mp4", "H264")
proj.SetRenderSettings({
    "TargetDir": str(out), "CustomName": name,
    "SelectAllFrames": True,
    "FormatWidth": 1080, "FormatHeight": 1920,
    "VideoQuality": 0, "AudioCodec": "aac", "AudioBitRate": 192000,
})
for old_f in out.glob(name + "*.mp4"):
    old_f.unlink()
job = proj.AddRenderJob()
proj.StartRendering([job])
while proj.IsRenderingInProgress():
    time.sleep(2)
st = proj.GetRenderJobStatus(job) or {}
print("статус:", st.get("JobStatus", "?"), st.get("CompletionPercentage", "?"), "%")
for p in sorted(out.glob(name + "*")):
    print(p, f"{p.stat().st_size/1e6:.1f} МБ")
sys.stdout.flush()
os._exit(0)
