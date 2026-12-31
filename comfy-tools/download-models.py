import pathlib, subprocess, shutil
base=pathlib.Path('ComfyUI/models')
items=[('Comfy-Org/z_image_turbo','diffusion_models/z_image_turbo_bf16.safetensors'),('Comfy-Org/z_image_turbo','text_encoders/qwen_3_4b.safetensors'),('Comfy-Org/z_image_turbo','vae/ae.safetensors'),('Comfy-Org/Wan_2.2_ComfyUI_Repackaged','diffusion_models/wan2.2_ti2v_5B_fp16.safetensors'),('Comfy-Org/Wan_2.2_ComfyUI_Repackaged','text_encoders/umt5_xxl_fp8_e4m3fn_scaled.safetensors'),('Comfy-Org/Wan_2.2_ComfyUI_Repackaged','vae/wan2.2_vae.safetensors')]
for repo,rel in items:
 p=base/rel;p.parent.mkdir(parents=True,exist_ok=True)
 if p.exists(): print('Already present',p,flush=True);continue
 if shutil.disk_usage(base).free<12*1024**3: raise RuntimeError('Disk reserve below 12 GiB')
 print('Downloading',rel,flush=True)
 subprocess.run(['curl','-L','--fail','--retry','5','--retry-delay','3','-C','-','--output',str(p)+'.part','https://huggingface.co/'+repo+'/resolve/main/split_files/'+rel],check=True)
 pathlib.Path(str(p)+'.part').rename(p)
 print('Finished',rel,p.stat().st_size,flush=True)
