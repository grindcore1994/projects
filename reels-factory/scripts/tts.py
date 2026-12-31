#!/usr/bin/env python3
"""Генерация войсовера клоном голоса через Chatterbox Multilingual.

usage: tts.py <script.json> <ref.wav> <outdir>
script.json — список {"id": "vo1", "text": "..."}
"""
import json, sys, pathlib, torch, torchaudio
from chatterbox.mtl_tts import ChatterboxMultilingualTTS

script, ref, outdir = sys.argv[1], sys.argv[2], pathlib.Path(sys.argv[3])
outdir.mkdir(parents=True, exist_ok=True)

dev = "mps" if torch.backends.mps.is_available() else "cpu"
print("device:", dev, flush=True)
model = ChatterboxMultilingualTTS.from_pretrained(device=dev)

for item in json.load(open(script)):
    wav = model.generate(item["text"], language_id="ru", audio_prompt_path=ref,
                         exaggeration=item.get("exaggeration", 0.45),
                         cfg_weight=item.get("cfg_weight", 0.5))
    p = outdir / f'{item["id"]}.wav'
    torchaudio.save(str(p), wav.cpu(), model.sr)
    print(f'{item["id"]}  {wav.shape[-1]/model.sr:5.2f}s  {item["text"][:50]}', flush=True)
print("TTS_DONE")
