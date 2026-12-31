import json,pathlib,hashlib
root=pathlib.Path('ComfyUI/models')
checks=[]
for meta in ['work/z-integrity.json','work/wan-integrity.json']:
 d=json.load(open(meta))
 for f in d['siblings']:
  rel=f['rfilename'].removeprefix('split_files/');p=root/rel
  if not p.is_file() or not f.get('lfs'):continue
  h=hashlib.sha256()
  with p.open('rb') as stream:
   for b in iter(lambda:stream.read(8*1024*1024),b''):h.update(b)
  ok=h.hexdigest()==f['lfs']['sha256'];print(rel,ok,flush=True)
  checks.append({'file':rel,'size':p.stat().st_size,'sha256':h.hexdigest(),'verified':ok,'revision':d['sha']})
  if not ok:raise RuntimeError('Checksum mismatch '+str(p))
pathlib.Path('outputs/model-integrity.json').write_text(json.dumps(checks,indent=2))
