import bpy,os
root=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sc=bpy.context.scene
sc.frame_set(1)
sc.render.filepath='//Night_Getaway_'
text=bpy.data.texts.get('README') or bpy.data.texts.new('README')
text.write(open(root+'/outputs/README.txt').read())
# Keep the delivered scene self contained and immediately ready to inspect.
for area in bpy.context.screen.areas:
 if area.type=='VIEW_3D':
  area.spaces.active.region_3d.view_perspective='CAMERA'
  area.spaces.active.shading.type='MATERIAL'
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=root+'/outputs/Night_Getaway_Blocking.blend')
