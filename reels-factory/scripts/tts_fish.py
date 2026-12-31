#!/usr/bin/env python3
"""Генерация войсовера клоном голоса через Fish Audio.

usage:
  tts_fish.py clone <ref.wav> "<название модели>"   -> создаёт модель, печатает model_id
  tts_fish.py say <script.json> <model_id> <outdir> -> синтез реплик

Ключ берётся из FISH_API_KEY или из ~/.config/fish-audio/key.
"""
import json, os, pathlib, sys
from fish_audio_sdk import Session, TTSRequest


def api_key():
    k = os.environ.get("FISH_API_KEY")
    if k:
        return k.strip()
    p = pathlib.Path.home() / ".config/fish-audio/key"
    if p.exists():
        return p.read_text().strip()
    raise SystemExit("нет ключа: положи его в ~/.config/fish-audio/key или в FISH_API_KEY")


s = Session(api_key())
cmd = sys.argv[1]

if cmd == "clone":
    ref, title = sys.argv[2], sys.argv[3]
    model = s.create_model(
        title=title,
        description="клон голоса для рилсов",
        voices=[pathlib.Path(ref).read_bytes()],
    )
    print("model_id:", model.id)

elif cmd == "say":
    script, model_id, outdir = sys.argv[2], sys.argv[3], pathlib.Path(sys.argv[4])
    outdir.mkdir(parents=True, exist_ok=True)
    for item in json.load(open(script)):
        p = outdir / f'{item["id"]}.mp3'
        with open(p, "wb") as fh:
            for chunk in s.tts(TTSRequest(reference_id=model_id, text=item["text"],
                                          format="mp3", latency="normal")):
                fh.write(chunk)
        print(f'{item["id"]}  {p.stat().st_size/1000:.0f} КБ  {item["text"][:45]}', flush=True)
    print("FISH_DONE")

else:
    raise SystemExit(__doc__)
