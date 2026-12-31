import json,time,urllib.request,sys,pathlib
api='http://127.0.0.1:8188'
prompt=json.load(open(sys.argv[1]))
req=urllib.request.Request(api+'/prompt',data=json.dumps({'prompt':prompt}).encode(),headers={'Content-Type':'application/json'})
try:
 result=json.load(urllib.request.urlopen(req)); print(result,flush=True)
except urllib.error.HTTPError as e:
 print(e.read().decode(),flush=True);raise
pid=result['prompt_id']; start=time.time()
while True:
 history=json.load(urllib.request.urlopen(api+'/history/'+pid))
 if pid in history:
  out={'elapsed_seconds':time.time()-start,'history':history[pid]}
  pathlib.Path(sys.argv[2]).write_text(json.dumps(out,indent=2));print(json.dumps(out),flush=True);break
 time.sleep(10)
