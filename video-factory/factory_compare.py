import os,json,time,subprocess,socket,base64,urllib.request,urllib.error
from pathlib import Path
from factory_state import config,ROOT,FactoryError
from factory_media import Comfy,Unavailable,graph_for,VideoError
from factory_worker import settle
from factory_vast import cli,instances,launch,cleanup

def compare(state,name,limit=None,sample=False):
    fhd=name=='ton-h3-up'
    model='h3' if fhd else name[4:]
    project=state.project(name)
    base=ROOT/'projects/ton-compare'
    key=state.private/'pilot_ed25519'
    initial=5.0
    def credit():
        return float(cli('show','user')['credit'])

    def offers():
        query='gpu_name in [RTX_A6000,RTX_PRO_5000,RTX_5090,A100_SXM4,L40S,RTX_6000Ada] num_gpus=1 gpu_ram>=30 cpu_ram>=48 verified=true rentable=true direct_port_count>=1 inet_down>=800 reliability>=0.985 cuda_max_good>=12.8 dph_total<=0.85 inet_down_cost<=0.003'
        rows=cli('search','offers',query,'--storage',100,'--order','dph_total','--limit',100)
        rows=[r for r in rows if 0<r['dph_total']<=.85 and 0<=r['inet_down_cost']<=.003 and 0<=r['inet_up_cost']<=.007 and r['gpu_ram']>=30000]
        rows.sort(key=lambda r:r['inet_down_cost']*70+r['dph_total']*.4+(.12 if r['gpu_ram']<40000 else 0))
        if fhd:
            rows=[r for r in rows if r['gpu_ram']>=46000 and r['cpu_ram']>=60000]
            rows.sort(key=lambda r:r['gpu_name']!='RTX PRO 5000')
        return rows

    class NoRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self,*args): return None

    def urls():
        paths={}
        for node in json.loads(project['workflow']).values():
            folder={'UNETLoader':'diffusion_models','CLIPLoader':'text_encoders','VAELoader':'vae','LatentUpscaleModelLoader':'latent_upscale_models'}.get(node['class_type'])
            if not folder: continue
            fname=next(v for v in node['inputs'].values() if str(v).endswith('.safetensors'))
            path=folder+'/'+fname
            if model=='h3':
                paths[path]='https://huggingface.co/Comfy-Org/MiniMax-H3/resolve/main/'+path
            else:
                token=(state.private/'ltx-read').read_text().strip()
                req=urllib.request.Request('https://huggingface.co/Lightricks/LTX-2.5/resolve/main/'+path,headers={'Authorization':'Bearer '+token},method='HEAD')
                try: urllib.request.build_opener(NoRedirect).open(req,timeout=20)
                except urllib.error.HTTPError as ex:
                    if ex.code not in (302,307):raise FactoryError('LTX access denied')
                    paths[path]=ex.headers['Location']
        if len(paths)!=(4 if model=='h3' else 5):raise FactoryError('Incomplete weights list')
        return paths

    def rent(row,remaining):
        options=config()['vast']
        rate=row['dph_total']+.01
        transfer=(52 if model=='ltx' else 72)*row['inet_down_cost']+2*row['inet_up_cost']+.025
        options.update(max_usd_per_hour=rate,transfer_reserve_usd=transfer,lease_minutes=min(240 if fhd else 65,int((remaining-transfer)*60/rate)-3),startup_minutes=14,disk_gb=100)
        if options['lease_minutes']<15:raise FactoryError('Budget too low')
        assert key.exists()
        print(row['gpu_name'],row['id'],rate,transfer,options['lease_minutes'],flush=True)
        options.update(wan_pilot=True,identity=str(key))
        return launch(state,name,options,config()['budget'],row,'vastai/pytorch:@vastai-automatic-tag')

    def prepare(lease,paths):
        until=min(lease['expires']-90,time.time()+900)
        while time.time()<until:
            row=next((x for x in instances() if x['id']==lease['instance']),None)
            if row and row['actual_status']=='running':
                if float(row['dph_total'])>lease['rate_usd']:raise FactoryError('Rate changed')
                host=row['ssh_host']
                if not host.endswith('.vast.ai'):raise FactoryError('Unexpected SSH host')
                ssh=['ssh','-T','-i',str(key),'-o','IdentitiesOnly=yes','-o','ForwardAgent=no','-o','ServerAliveInterval=15','-o','BatchMode=yes','-o','StrictHostKeyChecking=accept-new','-o','ConnectTimeout=10','-p',str(int(row['ssh_port'])),'root@'+host]
                if subprocess.run(ssh+['true'],timeout=20).returncode==0:break
            time.sleep(5)
        else: raise FactoryError('SSH unavailable')
        script=(ROOT/'vast_wan.sh').read_text()
        script=script[:script.index('fetch_model()')]+"""
mkdir -p input
python3 - <<'FETCH' &
import json,base64,subprocess,concurrent.futures,os
paths=json.loads(base64.b64decode('PAYLOAD'))
def fetch(item):
 path,url=item
 target='models/'+path
 os.makedirs(os.path.dirname(target),exist_ok=True)
 if os.path.isfile(target):return
 print('fetch',path,flush=True)
 result=subprocess.run(['curl','-fsSL','--retry','3','--max-time','790','-C','-','-o',target+'.part','-K','-'],input='url = "'+url+'"',text=True,stderr=subprocess.DEVNULL)
 if result.returncode:raise RuntimeError('Download failure '+path+' '+str(result.returncode))
 with open(target+'.part','rb') as f:
  n=int.from_bytes(f.read(8),'little')
  assert 0<n<100_000_000
  meta=json.loads(f.read(n))
  assert os.path.getsize(target+'.part')==8+n+max(v['data_offsets'][1] for k,v in meta.items() if k!='__metadata__')
 os.rename(target+'.part',target)
 print('ready',path,flush=True)
with concurrent.futures.ThreadPoolExecutor(5) as pool:list(pool.map(fetch,paths.items()))
FETCH
fetcher=$!
""".replace('PAYLOAD',base64.b64encode(json.dumps(paths).encode()).decode())+script[script.index('mkdir -p api-root'):]
        script=script[:script.index('wait "$diffusion"')]+'wait "$fetcher"\ncp /tmp/ref/*.png input/\n'+script[script.index('exec "$py" main.py'):]
        if fhd:
            script=script.replace('wait "$fetcher"', """mkdir -p models/upscale_models
curl -fsSL --retry 3 https://github.com/xinntao/Real-ESRGAN/releases/download/v0.2.1/RealESRGAN_x2plus.pth -o models/upscale_models/RealESRGAN_x2plus.pth
echo '49fafd45f8fd7aa8d31ab2a22d14d91b536c34494a5cfe31eb5d89c2fa266abb  models/upscale_models/RealESRGAN_x2plus.pth' | sha256sum -c -
wait "$fetcher" """)
        subprocess.run(ssh+['umask 077; cat >/tmp/setup-bench.sh; nohup bash /tmp/setup-bench.sh >/tmp/bench.log 2>&1 </dev/null &'],input=script,text=True,check=True,timeout=30)
        archive=subprocess.check_output(['tar','-C',str(base/'refs'),'-cf','-','disk.png','lens.png','earth.png'],env={**os.environ,'COPYFILE_DISABLE':'1'})
        subprocess.run(ssh+['mkdir -p /tmp/ref; tar -xf - -C /tmp/ref'],input=archive,check=True,timeout=100)
        return ssh

    def graph(job):
        g=graph_for(project['workflow'],job)
        scene,mode=job['scene'].split('-')
        seed=61800+(job['position'] if fhd else ['disk','earth','lens'].index(scene))
        for node in g.values():
            if node['class_type']=='RandomNoise':node['inputs']['noise_seed']=seed
        if mode=='image':
            g['ref']={'class_type':'LoadImage','inputs':{'image':scene+'.png'}}
            if model=='h3':g['140:131']['inputs']['first_frame']=['ref',0]
            else:
                g['pre']={'class_type':'LTXVPreprocess','inputs':{'image':['ref',0],'img_compression':18}}
                for target,src,strength in [('377','356',.7),('340','348',1)]:
                    g['guide'+src]={'class_type':'LTXVImgToVideoInplace','inputs':{'vae':['405:385',0],'image':['pre',0],'latent':['405:'+src,0],'strength':strength,'bypass':False}}
                    g['405:'+target]['inputs']['video_latent']=['guide'+src,0]
        return g

    def render(lease,ssh):
        end=lease['expires']-45
        with socket.socket() as sock:
            sock.bind(('127.0.0.1',0))
            port=sock.getsockname()[1]
        command=ssh[:-1]+['-N','-L',f'127.0.0.1:{port}:127.0.0.1:8188',ssh[-1]]
        server=Comfy(f'http://127.0.0.1:{port}')
        tunnel=None
        try:
            until=min(end,lease['created']+1100)
            while time.time()<until:
                if not tunnel or tunnel.poll()!=None:
                    tunnel=subprocess.Popen(command,stderr=subprocess.DEVNULL)
                try:
                    server.json('/system_stats')
                    break
                except Unavailable:time.sleep(5)
            else: raise FactoryError('Startup timeout')
            server.preflight(project['workflow'])
            while time.time()<end-25:
                if fhd:
                    queued=sum(j['status']=='queued' for j in state.jobs(name))
                    if not queued:break
                    done=[j['seconds'] for j in state.jobs(name) if j['status']=='done']
                    try:
                        debit=balance-credit()
                    except FactoryError:
                        debit=(time.time()-lease['created'])*lease['rate_usd']/3600+overhead
                    if debit<0 or debit>=limit-.08:break
                    if done:
                        seconds=1.2*max(done)*queued
                        forecast=max(debit,(time.time()-lease['created'])*lease['rate_usd']/3600)+seconds*lease['rate_usd']/3600+overhead
                        record.update(completed=len(done),forecast_usd=round(forecast,4),seconds_per_clip=done)
                        report.write_text(json.dumps(record,indent=2))
                        print('Forecast USD',round(forecast,3),flush=True)
                        if forecast>limit or seconds>end-time.time():break
                elif initial-credit()>=.94:break
                job=state.claim(name,lease['label'])
                if not job:break
                print('render',job['scene'],flush=True)
                try:
                    remote=server.submit(job,graph(job))
                    state.update_job(job,status='running',remote_id=remote)
                except VideoError as e:
                    state.update_job(job,status='failed',error=str(e))
                    raise
                except Unavailable:pass
                while time.time()<end:
                    if tunnel.poll()!=None:tunnel=subprocess.Popen(command,stderr=subprocess.DEVNULL)
                    job=state.jobs(name)[job['position']]
                    settle(state,job,server,lease['label'],min(end,time.time()+90))
                    job=state.jobs(name)[job['position']]
                    if job['status']!='uncertain':break
                print(job['status'],job['seconds'],job['error'],flush=True)
                if job['status']!='done':break
                if fhd:
                    from factory_fhd import check_clip
                    check_clip(state.project_dir(name)/job['path'])
                    if sample:break
            if all(j['status']=='done' for j in state.jobs(name)):state.set_project(name,'done')
        finally:
            if tunnel:tunnel.terminate()


    with state.lock('worker'):
        if state.open_lease() is not None or instances():
            raise FactoryError('Уже есть активная аренда')
        if not any(j['status']=='queued' for j in state.jobs(name)):
            raise FactoryError('Нет ожидающих заданий')
        rows=offers()
        if not rows:raise FactoryError('Нет подходящих предложений')
        paths=urls()
        balance=credit()
        if not fhd and not 4.0 < balance <= 4.574824:raise FactoryError('Нужно сверить баланс')
        if fhd:
            if not limit or not 0<limit<=balance:raise FactoryError('Проверьте лимит и баланс')
            remaining=limit-.08
            overhead=.08+72*rows[0]['inet_down_cost']+2*rows[0]['inet_up_cost']
            report=state.project_dir(name)/f'cost-{time.time_ns()}.json'
            record=dict(start_credit=balance,limit_usd=limit,gpu=rows[0]['gpu_name'],hourly=rows[0]['dph_total'])
            report.write_text(json.dumps(record,indent=2))
        else:
            remaining=min(.53,.96-(initial-balance))
        try:
            lease=rent(rows[0],remaining)
            ssh=prepare(lease,paths)
            render(lease,ssh)
        finally:
            cleanup(state)
            if fhd:
                try:
                    record.update(observed_debit_usd=round(balance-credit(),6))
                except FactoryError:
                    record.update(observed_debit_usd=None)
                record.update(completed=sum(j['status']=='done' for j in state.jobs(name)))
                report.write_text(json.dumps(record,indent=2))
