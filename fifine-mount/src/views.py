"""Generate explanatory assembly views, using the delivered meshes. Blender CLI."""
from pathlib import Path
import math,sys,os
from math import sin,cos,pi,sqrt,tau
import bpy
from mathutils import Vector, Matrix
root=Path(__file__).resolve().parents[1]
argv=sys.argv[sys.argv.index('--')+1:]
out=Path(argv[0]).resolve()
out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
sc.render.engine='CYCLES'
sc.cycles.samples=10 if 'draft' in argv else 36
sc.cycles.use_denoising=True
sc.cycles.max_bounces=5
sc.render.resolution_percentage=100
sc.render.film_transparent=True
sc.render.image_settings.file_format='PNG'
sc.render.image_settings.color_mode='RGBA'
sc.view_settings.view_transform='AgX'
sc.view_settings.look='AgX - Medium High Contrast'
sc.world=bpy.data.worlds.new('Studio')
sc.world.use_nodes=True
sc.world.node_tree.nodes.get('Background').inputs[0].default_value=(.80,.88,1,1)
sc.world.node_tree.nodes.get('Background').inputs[1].default_value=.6
group='base'
sets={}
def add(ob,mat=None):
    if mat: ob.data.materials.append(mat)
    sets.setdefault(group,[]).append(ob)
    return ob
def material(name,col,metal=0,r=.36):
    mat=bpy.data.materials.new(name)
    mat.diffuse_color=(*col,1)
    mat.use_nodes=True
    nd=mat.node_tree.nodes.get('Principled BSDF')
    nd.inputs['Base Color'].default_value=mat.diffuse_color
    nd.inputs['Metallic'].default_value=metal
    nd.inputs['Roughness'].default_value=r
    return mat
petg=material('PETG',(.012,.20,.215),.16,.33)
rubber=material('Rubber',(.018,.023,.032),0,.72)
alu=material('Anodised',(.21,.245,.28),.75,.41)
cover=material('Cover',(.045,.054,.072),.34)
nylon=material('Straps',(.91,.146,.018),.08,.32)
steel=material('Steel',(.5,.53,.58),.87,.23)
wire=material('USB',(.046,.060,.094),.08,.39)
red=material('Bungee',(.62,.016,.012),0,.57)
foam=material('Foam',(.008,.010,.014),0,.96)
def filepart(f,xyz,rot,mat):
    bpy.ops.wm.stl_import(filepath=str(root/'STL'/(f+'.stl')))
    ob=add(bpy.context.object,mat)
    ob.location=xyz; ob.rotation_euler=rot
    return ob
def bevel(o,amt):
    if amt:
        m=o.modifiers.new('Round','BEVEL');m.width=amt;m.segments=5;m.harden_normals=True
        o.modifiers.new('Normals','WEIGHTED_NORMAL')
    return o
def cube(pos,dims,col,edge=.4):
    bpy.ops.mesh.primitive_cube_add(size=1,location=pos)
    o=add(bpy.context.object,col)
    o.dimensions=dims
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    return bevel(o,edge)
def cylinder(pt,r,h,col,edge=.4,rot=(0,0,0),n=96):
    bpy.ops.mesh.primitive_cylinder_add(vertices=n,radius=r,depth=h,location=pt,rotation=rot)
    o=add(bpy.context.object,col)
    for p in o.data.polygons: p.use_smooth=len(p.vertices)==4
    return bevel(o,edge)
def line(pts,rad,col,closed=False,smooth=False):
    data=bpy.data.curves.new('Line','CURVE'); data.dimensions='3D';data.resolution_u=16
    data.bevel_depth=rad;data.bevel_resolution=4;data.use_fill_caps=True
    sp=data.splines.new('BEZIER' if smooth else 'POLY')
    nodes=sp.bezier_points if smooth else sp.points
    nodes.add(len(pts)-1)
    for a,b in zip(nodes,pts):
        if smooth:
            a.co=b;a.handle_left_type='AUTO';a.handle_right_type='AUTO'
        else:a.co=(*b,1)
    sp.use_cyclic_u=closed
    o=bpy.data.objects.new('Line',data);sc.collection.objects.link(o)
    return add(o,col)
def belt(y):
    # shell of a continuous 4.8 by 1.5 strap, radius at corners 3.25
    vs=[];fs=[]
    for x,z,a in [(28.25,-2.45,0),(-28.25,-2.45,pi/2),(-28.25,-49.7,pi),(28.25,-49.7,3*pi/2)]:
        for i in range(13):
            b=a+i*pi/24
            for r,dy in [(2.5,-2.4),(4,-2.4),(4,2.4),(2.5,2.4)]: vs.append((x+r*cos(b),y+dy,z+r*sin(b)))
    for f in range(0,len(vs),4):
        for j in range(4):
            one=f+j; two=f+(j+1)%4
            fs.append((one,two,(two+4)%len(vs),(one+4)%len(vs)))
    data=bpy.data.meshes.new('Band');data.from_pydata(vs,[],fs);data.update()
    o=bpy.data.objects.new('Band',data);sc.collection.objects.link(o)
    bevel(add(o,nylon),.18)
    cube((0,y,2.85),(9,7.3,5.6),nylon,.8)
    cube((0,y,5.56),(6.1,4.9,.45),nylon,.18)
    for x in range(-2,3): cube((x,y,5.83),(.45,4.35,.17),nylon,.06)
group='printed'
top=filepart('A_Saddle',(0,0,0),(pi,0,0),petg)
bot=filepart('B_Reel',(0,0,-87.5),(0,0,0),petg)
group='arm'
cube((0,0,-32.1),(44.8,203,28.8),alu,3.8)
cube((0,0,-14.13),(45,203,7.25),cover,2.05)
cube((0,0,-10),(42,58,1),rubber,.42)
for x in [-18.5,18.5]: cube((x,0,-47),(6,68,1),rubber,.35)
group='ties'
for y in [-20,20]: belt(y)
group='fastener'
def bolt(z):
    cylinder((-65,0,z-2.95),9.2,5.9,steel,.85)
    cylinder((-65,0,z+7.82),3.93,15.77,steel,.3)
    pts=[]
    for i in range(880):
        a=i*tau/90
        pts.append((-65+4.19*cos(a),4.19*sin(a),z+.22+1.5875*i/90))
    line(pts,.54,steel)
    cube((-65,0,z-5.91),(11.8,1.35,.08),cover,.025)
bolt(-9.5)
group='cable'
def loop(radius,z):
    pts=[]
    for side in [0,1]:
        for j in range(100):
            a=side*pi+pi*j/99
            pts.append((radius*cos(a),((-1)**side)*24+radius*sin(a),z))
    line(pts,2.08,wire,True)
for r in [22.25,26.65]:
    for zz in [-76.7,-72.25,-67.8]:loop(r,zz)
# Leads shown at either side of the reel, clear of the fastening channels.
for sgn in [-1,1]:
    def lead(x,y,z): return (x*sgn,y*sgn,z)
    line([lead(26.65,14,-76.7),lead(27,-5,-80.8),lead(28,-18,-81.4),
          lead(33,-37,-77.7),lead(43,-54,-63),lead(46,-74,-51)],2.1,wire,False,True)
group='mic'
cylinder((-65,0,11.5),10.6,23,cover,1.2)
for i in range(28):
    a=i*tau/28
    cylinder((-65+10.55*cos(a),10.55*sin(a),8.35),.44,14.7,cover,.2,n=10)
cylinder((-65,0,23),9.4,22,cover,.7,(pi/2,0,0))
cylinder((-65,-12,23),6.2,6,rubber,.5,(pi/2,0,0))
cube((-79,0,24),(26,8.8,10),cover,2)
mx=-131.
# Representative shock mount for scale only
cylinder((mx,0,57),21,107,cover,2)
cylinder((mx,0,5),16,10,alu,1)
cylinder((mx,0,28),24.8,41,rubber,1.3)
cylinder((mx,0,123),34,78,foam,21)
def circle(x,y,z,r,thick,c):
    line([(x+r*cos(i*tau/160),y+r*sin(i*tau/160),z) for i in range(160)],thick,c,True)
circle(mx,0,24,46,3.2,cover)
for j in range(8):
    a=j*tau/8
    for z in [4,44]:
        line([(mx+45*cos(a),45*sin(a),24),(mx+25.8*cos(a+.39),25.8*sin(a+.39),z),
              (mx+45*cos(a+.7854),45*sin(a+.7854),24)],1.34,red)
        p=cube((mx+25*cos(a+.39),25*sin(a+.39),z),(5,7,9),cover,1)
        p.rotation_euler.z=a+.39
line([(mx,0,0),(mx,0,-15),(-119,4,-43),(-81,18,-59),(-46,48,-62)],2.05,wire,False,True)
group='checks'
filepart('Gauge_Arm',(0,0,0),(0,0,0),petg)
filepart('Gauge_38_16',(1,-18,0),(0,0,0),nylon)
group='loose'
filepart('A_Saddle',(0,0,0),(0,0,0),petg)
filepart('B_Reel',(86,0,0),(0,0,0),petg)
def area(pos,power,size,rgb):
    bpy.ops.object.light_add(type='AREA',location=pos)
    o=bpy.context.object
    o.rotation_euler=(Vector((-18,0,-21))-o.location).to_track_quat('-Z','Y').to_euler()
    o.data.shape='DISK';o.data.size=size;o.data.energy=power;o.data.color=rgb
for xyz,w,s,c in [((-170,-150,260),1450000,195,(1,.96,.91)),((110,90,210),900000,135,(.81,.94,1)),((220,80,-200),1250000,168,(.89,.94,1)),((-175,-110,-240),1040000,144,(1,.96,.93)),((40,-280,0),340000,140,(.88,.94,1))]: area(xyz,w,s,c)
bpy.ops.object.camera_add();cam=bpy.context.object;sc.camera=cam
cam.data.type='ORTHO';cam.data.clip_end=2500
def shot(name,target,eye,span,aspect,groups,roll=0):
    if 'all' not in argv and name not in argv:return
    g=groups.split()
    for k,ls in sets.items():
        for o in ls: o.hide_render=k not in g
    target=Vector(target);n=Vector(eye).normalized()
    cam.location=target+n*600
    x=Vector((0,1,0)).cross(n).normalized()
    y=n.cross(x).normalized()
    cam.rotation_euler=(Matrix([x,y,n]).transposed()@Matrix.Rotation(roll,3,'Z')).to_euler()
    cam.data.ortho_scale=span
    width=800 if 'draft' in argv else 1800
    sc.render.resolution_x=width;sc.render.resolution_y=int(width/aspect)
    sc.render.filepath=str(out/(name+'.png'))
    bpy.ops.render.render(write_still=True)
ag='printed arm ties fastener'
shot('front',(-11,0,-35),(-.58,-.82,1.14),259,1.08,ag,.47)
shot('rear',(-13,0,-40),(-1.3,-.67,-1.03),252,1.03,ag+' cable',-.40)
shot('hero',(-59,0,28),(.32,-1.45,.88),387,1.29,ag+' mic cable',.25)
shot('other',(-64,0,23),(-.32,-1.35,.96),375,1.24,ag+' mic cable',.36)
shot('check',(0,-8,2),(.5,-.87,1.53),76,1.73,'checks',.0)
shot('parts',(18,0,12),(.45,-1.2,1.57),245,1.56,'loose',.12)
shot('bare',(-12,0,-38),(-1.24,-.36,-.79),254,1.10,ag,-.25)
