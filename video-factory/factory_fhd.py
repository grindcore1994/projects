"""TON 618 • Full HD master. Run locally after releasing the GPU."""
import json
import subprocess
from pathlib import Path
from factory_media import probe, verify_video, sha256
from factory_state import FactoryError, ROOT

def check_clip(path):
    v=next(s for s in probe(path)['streams'] if s['codec_type']=='video')
    if (v['width'],v['height'])!=(1920,1088) or int(v.get('nb_frames',0))<120 or v['r_frame_rate']!='24/1':
        raise FactoryError(f'Неверный формат исходника {path}')

def assemble(sources, dest):
    if len(sources)!=12: raise FactoryError('Нужно 12 клипов')
    cmd=['ffmpeg','-nostdin','-v','error','-y']
    filters=[]
    for i,path in enumerate(sources):
        check_clip(path)
        cmd+=['-i',str(path)]
        filters.append(f'[{i}:v]trim=end_frame=120,crop=1920:1080:0:4,setsar=1,setpts=N/(24*TB)[v{i}]')
    cmd+=['-i',str(ROOT/'.factory/ton-voice')]
    for file in ('ton-title','ton-light'):
        cmd+=['-loop','1','-framerate','24','-t','7','-i',str(ROOT/f'.factory/{file}.png')]
    filters+=[
        ''.join(f'[v{i}]' for i in range(12))+'concat=n=12:v=1:a=0,fade=t=out:st=59.35:d=0.65[film]',
        '[13:v]format=rgba,fade=t=in:st=1.9:d=0.65:alpha=1,fade=t=out:st=5.8:d=0.55:alpha=1[title]',
        '[film][title]overlay=x=-615:y=400:eof_action=pass[opening]',
        '[14:v]format=rgba,fade=t=in:st=0:d=0.5:alpha=1,fade=t=out:st=3.9:d=0.45:alpha=1,setpts=PTS+17.5/TB[light]',
        '[opening][light]overlay=x=-930:y=-170:eof_action=pass[out]',
        '[12:a]atrim=end=59.28,afade=t=out:st=59.02:d=0.24,apad,atrim=end=60[a]']
    temp=dest.with_suffix('.tmp.mp4')
    subprocess.run(cmd+['-filter_complex',';'.join(filters),'-map','[out]','-map','[a]','-c:v','libx264','-preset','fast','-crf','16','-pix_fmt','yuv420p','-c:a','aac','-b:a','192k','-ar','48000','-movflags','+faststart',str(temp)],check=True)
    verify_video(temp)
    info=probe(temp)
    v,a=info['streams']
    if (v['width'],v['height'],int(v['nb_frames']),v['r_frame_rate'])!=(1920,1080,1440,'24/1') or a['codec_type']!='audio' or any(abs(float(s['duration'])-60)>.025 for s in (v,a)):
        raise FactoryError('Не прошла проверка готового видео')
    temp.replace(dest)
    return dest

def master(state):
    folder=state.project_dir('ton-h3-up')
    sources=[]
    for j in state.jobs('ton-h3-up'):
        if j['status']!='done':raise FactoryError('Рендер ещё не завершён')
        path=folder/j['path']
        if sha256(path)!=j['sha256']:raise FactoryError('Клип изменён')
        sources.append(path)
    return assemble(sources,folder/'output/TON618-H3-1080p.mp4')
