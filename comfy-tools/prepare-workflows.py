import json,pathlib
root=pathlib.Path('ComfyUI/user/default/workflows')
z=json.load(open('work/z-workflow.json'))
for g in z.get('definitions',{}).get('subgraphs',[]):
 for n in g['nodes']:
  if n['type']=='EmptySD3LatentImage': n['widgets_values']=[512,512,1]
json.dump(z,open(root/'Z-Image-Turbo-Mac-512.json','w'),ensure_ascii=False,indent=2)
w=json.load(open('work/wan-workflow.json'))
for n in w['nodes']:
 if n['type']=='Wan22ImageToVideoLatent': n['widgets_values']=[512,288,17,1]
 if n['type']=='KSampler': n['widgets_values']=[42,'fixed',20,5,'uni_pc','simple',1]
json.dump(w,open(root/'Wan-2.2-Mac-short-test.json','w'),ensure_ascii=False,indent=2)
def node(t,**kw):return {'class_type':t,'inputs':kw}
zapi={'1':node('UNETLoader',unet_name='z_image_turbo_bf16.safetensors',weight_dtype='default'),'2':node('CLIPLoader',clip_name='qwen_3_4b.safetensors',type='lumina2',device='default'),'3':node('VAELoader',vae_name='ae.safetensors'),'4':node('CLIPTextEncode',clip=['2',0],text='A red ceramic teapot on a wooden table, soft window light, product photography.'),'5':node('ConditioningZeroOut',conditioning=['4',0]),'6':node('EmptySD3LatentImage',width=512,height=512,batch_size=1),'7':node('ModelSamplingAuraFlow',model=['1',0],shift=3),'8':node('KSampler',model=['7',0],positive=['4',0],negative=['5',0],latent_image=['6',0],seed=42,steps=8,cfg=1,sampler_name='res_multistep',scheduler='simple',denoise=1),'9':node('VAEDecode',samples=['8',0],vae=['3',0]),'10':node('SaveImage',images=['9',0],filename_prefix='Mac-test-Z-Image')}
json.dump(zapi,open('work/z-api.json','w'),indent=2)
wapi={'1':node('UNETLoader',unet_name='wan2.2_ti2v_5B_fp16.safetensors',weight_dtype='default'),'2':node('CLIPLoader',clip_name='umt5_xxl_fp8_e4m3fn_scaled.safetensors',type='wan',device='default'),'3':node('VAELoader',vae_name='wan2.2_vae.safetensors'),'4':node('CLIPTextEncode',clip=['2',0],text='A red ceramic teapot on a wooden table. The camera slowly moves sideways. Soft window light, realistic product video.'),'5':node('CLIPTextEncode',clip=['2',0],text='blurry, distorted, text, watermark'),'6':node('Wan22ImageToVideoLatent',vae=['3',0],width=512,height=288,length=17,batch_size=1),'7':node('ModelSamplingSD3',model=['1',0],shift=8),'8':node('KSampler',model=['7',0],positive=['4',0],negative=['5',0],latent_image=['6',0],seed=42,steps=20,cfg=5,sampler_name='uni_pc',scheduler='simple',denoise=1),'9':node('VAEDecode',samples=['8',0],vae=['3',0]),'10':node('CreateVideo',images=['9',0],fps=24),'11':node('SaveVideo',video=['10',0],filename_prefix='video/Mac-test-Wan22',format='auto',codec='auto')}
json.dump(wapi,open('work/wan-api.json','w'),indent=2)
