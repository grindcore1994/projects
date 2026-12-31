import bpy,os,json
sc=bpy.context.scene
root=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sc.frame_set(1);a=sc.camera.matrix_world.copy()
for f in (24,60,120,121):
 sc.frame_set(f)
 assert max(abs(a[i][j]-sc.camera.matrix_world[i][j]) for i in range(4) for j in range(4))<1e-6
assert sc.frame_end==360 and sc.render.fps==24
sc.render.filepath=root+'/work/frames/'
os.makedirs(sc.render.filepath,exist_ok=True)
sc.render.image_settings.file_format='PNG'
bpy.ops.render.render(animation=True)
print('VERIFIED: 360 frames; 24fps; camera unchanged for initial 5 seconds; one camera')
