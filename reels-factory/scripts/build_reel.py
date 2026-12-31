# -*- coding: utf-8 -*-
"""Собирает вертикальный рилс 1080x1920 в DaVinci Resolve из reel.json.

usage: build_reel.py <папка рилса>
reel.json: {"project", "timeline", "shots": [{"path","start","end","label","vo"}], ...}
Длина шота подгоняется под длину его VO-файла, если vo указан.
"""
import json, os, sys, pathlib
from resolve import connect

FPS = 30000 / 1001
REEL = pathlib.Path(sys.argv[1]).expanduser()
cfg = json.load(open(REEL / "reel.json"))


def f(sec):
    return int(round(sec * FPS))


def wav_dur(p):
    import wave
    with wave.open(str(p)) as w:
        return w.getnframes() / w.getframerate()


# --- длительности шотов ---
shots = []
for s in cfg["shots"]:
    dur = s["end"] - s["start"]
    if s.get("vo"):
        vo = REEL / "audio/vo" / (s["vo"] + ".wav")
        dur = wav_dur(vo) + s.get("vo_pad", 0.20)
    shots.append({**s, "dur": dur})

resolve, pm, _ = connect()
resolve.OpenPage("edit")

proj = pm.GetCurrentProject()
if not proj or proj.GetName() != cfg["project"]:
    proj = pm.LoadProject(cfg["project"]) or pm.CreateProject(cfg["project"])
if not proj:
    raise SystemExit("не удалось открыть проект")

for k, v in [("timelineResolutionWidth", "1080"), ("timelineResolutionHeight", "1920"),
             ("timelineFrameRate", "29.97"), ("timelinePlaybackFrameRate", "29.97"),
             ("timelineOutputResolutionWidth", "1080"),
             ("timelineOutputResolutionHeight", "1920")]:
    proj.SetSetting(k, v)

mp = proj.GetMediaPool()
root = mp.GetRootFolder()

existing = {}


def index(folder):
    for c in folder.GetClipList():
        existing[c.GetClipProperty("File Name")] = c
    for sub in folder.GetSubFolderList():
        index(sub)


index(root)

need = sorted({s["path"] for s in shots
               if os.path.basename(s["path"]) not in existing})
need += sorted({str(REEL / "audio/vo" / (s["vo"] + ".wav")) for s in shots if s.get("vo")}
               - set(existing))
need = [p for p in need if os.path.basename(p) not in existing]
if need:
    mp.SetCurrentFolder(root)
    for c in (mp.ImportMedia(need) or []):
        existing[c.GetClipProperty("File Name")] = c
    print("импортировано:", len(need))

# --- таймлайн заново ---
name = cfg["timeline"]
old = next((proj.GetTimelineByIndex(i + 1) for i in range(proj.GetTimelineCount())
            if proj.GetTimelineByIndex(i + 1).GetName() == name), None)
if old:
    mp.DeleteTimelines([old])
tl = mp.CreateEmptyTimeline(name)
proj.SetCurrentTimeline(tl)
tl.SetSetting("useCustomSettings", "1")
for k, v in [("timelineResolutionWidth", "1080"), ("timelineResolutionHeight", "1920")]:
    tl.SetSetting(k, v)

# --- видео ---
items = []
for s in shots:
    clip = existing[os.path.basename(s["path"])]
    a = f(s["start"])
    items.append({"mediaPoolItem": clip, "startFrame": a,
                  "endFrame": a + f(s["dur"]) - 1, "mediaType": 1, "trackIndex": 1})
vid = mp.AppendToTimeline(items)
print("видео-склеек:", len(vid or []))

# --- Smart Reframe (Studio, AI): кадрирует 16:9 в 9:16 с трекингом объекта ---
if cfg.get("smart_reframe", True):
    ok = 0
    for it in (vid or []):
        try:
            ok += bool(it.SmartReframe())
        except Exception as e:
            print("SmartReframe упал:", e)
            break
    print(f"Smart Reframe: {ok}/{len(vid or [])}")

# --- живой звук только там, где он нужен ---
pos = 0
for s, _ in zip(shots, vid or []):
    if s.get("live_audio"):
        clip = existing[os.path.basename(s["path"])]
        a = f(s["start"])
        mp.AppendToTimeline([{"mediaPoolItem": clip, "startFrame": a,
                              "endFrame": a + f(s["dur"]) - 1, "mediaType": 2,
                              "trackIndex": 1, "recordFrame": pos}])
    pos += f(s["dur"])

# --- VO на A2 ---
while tl.GetTrackCount("audio") < 3:
    tl.AddTrack("audio", "stereo")
pos = 0
for s in shots:
    if s.get("vo"):
        clip = existing[s["vo"] + ".wav"]
        n = f(wav_dur(REEL / "audio/vo" / (s["vo"] + ".wav")))
        mp.AppendToTimeline([{"mediaPoolItem": clip, "startFrame": 0, "endFrame": n - 1,
                              "mediaType": 2, "trackIndex": 2,
                              "recordFrame": pos + f(s.get("vo_offset", 0.15))}])
    pos += f(s["dur"])

# --- бипы на A3 ---
beeps = cfg.get("beeps", [])
if beeps:
    src = os.path.expanduser(cfg.get("beep_dir", "./audio"))
    for b in beeps:
        ln = int(round((b["end"] - b["start"]) * 100 / 5) * 5)
        p = os.path.join(src, f"beep_{ln:03d}.wav")
        if not os.path.exists(p):
            print("нет бипа", p)
            continue
        if os.path.basename(p) not in existing:
            for c in (mp.ImportMedia([p]) or []):
                existing[c.GetClipProperty("File Name")] = c
        clip = existing[os.path.basename(p)]
        n = f(wav_dur(p))
        mp.AppendToTimeline([{"mediaPoolItem": clip, "startFrame": 0, "endFrame": n - 1,
                              "mediaType": 2, "trackIndex": 3,
                              "recordFrame": f(b["start"])}])
    print("бипов:", len(beeps))

# --- маркеры ---
pos = 0
for s in shots:
    tl.AddMarker(pos, "Blue", s["label"], s["label"], 1)
    pos += f(s["dur"])

total = (tl.GetEndFrame() - tl.GetStartFrame()) / FPS
print(f"итого: {total:.1f} с, шотов {len(shots)}")
for s in shots:
    print(f'  {s["dur"]:5.2f}s  {s["label"]}')
pm.SaveProject()
import os as _o
sys.stdout.flush()
_o._exit(0)
