import bpy, math, os
from mathutils import Vector
from math import sin,cos,pi
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT=ROOT+'/outputs'; WORK=ROOT+'/work'
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
sc=bpy.context.scene; sc.frame_start=1; sc.frame_end=360; sc.render.fps=24
sc.render.engine='CYCLES'; sc.cycles.samples=12
sc.render.engine='BLENDER_EEVEE'; sc.render.resolution_x=960; sc.render.resolution_y=540; sc.render.resolution_percentage=100
sc.world.color=(.025,.025,.025)
sc.world.use_nodes=True; sc.world.node_tree.nodes['Background'].inputs[0].default_value=(.045,.065,.12,1); sc.world.node_tree.nodes['Background'].inputs[1].default_value=.35
sc.view_settings.view_transform='AgX'
def mat(n,c,em=0):
 m=bpy.data.materials.new(n); m.diffuse_color=(*c,1); m.use_nodes=True
 bs=m.node_tree.nodes.get('Principled BSDF'); bs.inputs['Base Color'].default_value=(*c,1);bs.inputs['Roughness'].default_value=.8
 if em: bs.inputs['Emission Color'].default_value=(*c,1);bs.inputs['Emission Strength'].default_value=em
 return m
asphalt=mat('Asphalt',(.045,.057,.078)); concrete=mat('Concrete',(.16,.19,.24)); building=mat('City blocks',(.055,.078,.12)); black=mat('Rubber and masks',(.018,.024,.035)); truckmat=mat('Armored truck • grey green',(.23,.31,.29)); suvmat=mat('Escalade • midnight blue',(.035,.075,.12)); trim=mat('Metal trim',(.35,.42,.48)); glass=mat('Dark glass',(.025,.055,.08)); amber=mat('Streetlight',(.95,.57,.21),4); white=mat('Headlights',(.75,.87,1),3); red=mat('Tail lamps',(.8,.015,.008),3); money=mat('Money sacks',(.56,.44,.25)); paper=mat('Scattered notes',(.42,.58,.38)); eyes=mat('Eye openings',(.57,.58,.55)); clothes=[mat('Leader • rust',(.48,.18,.08)),mat('Driver • teal',(.08,.3,.32)),mat('Loader • ochre',(.53,.4,.1))]
def empty(n,loc=(0,0,0),parent=None):
 o=bpy.data.objects.new(n,None);sc.collection.objects.link(o);o.location=loc;o.parent=parent;return o
def box(n,loc,size,ma,parent=None):
 bpy.ops.mesh.primitive_cube_add(size=1,location=loc);o=bpy.context.object;o.name=n;o.dimensions=size;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);o.data.materials.append(ma);o.parent=parent;return o
def ball(n,loc,size,ma,parent=None):
 bpy.ops.mesh.primitive_uv_sphere_add(segments=12,ring_count=6,radius=1,location=loc);o=bpy.context.object;o.name=n;o.scale=size;o.data.materials.append(ma);o.parent=parent;return o
def rod(n,a,b,r,ma,parent=None):
 bpy.ops.mesh.primitive_cylinder_add(vertices=10,radius=r,depth=1);o=bpy.context.object;o.name=n;o.data.materials.append(ma);o.parent=parent;segment(o,a,b);return o
def segment(o,a,b):
 a,b=Vector(a),Vector(b);o.location=(a+b)/2;o.rotation_euler=(b-a).to_track_quat('Z','Y').to_euler();o.scale.z=(b-a).length
 return o
def key(o,f):
 for p in ('location','rotation_euler','scale'):o.keyframe_insert(data_path=p,frame=f)
def text(n,body,loc,size,ma,rot=(pi/2,0,0),parent=None):
 cu=bpy.data.curves.new(n,'FONT');cu.body=body;cu.size=size;cu.align_x='CENTER';ob=bpy.data.objects.new(n,cu);sc.collection.objects.link(ob);ob.location=loc;ob.rotation_euler=rot;ob.data.materials.append(ma);ob.parent=parent;return ob
box('Road',(0,2,-.12),(18,65,.2),asphalt)
for x in [-8,8]:
 box('Sidewalk',(x,2,.02),(3,65,.3),concrete)
 for y in [-6,3,12,21]:
  box('Building',(x+(-3 if x<0 else 3),y,5),(5,7,10),building)
  for z in [2.7,5.2,7.7]:
   for dy in [-2,0,2]:box('Window',(x+(-.45 if x<0 else .45),y+dy,z),(.04,.65,1),glass)
for y in range(-25,30,5):box('Lane dash',(0,y,.005),(.1,2,.015),concrete)
for x,y in [(-6,-3),(6,4),(-6,12),(6,-13)]:
 rod('Lamp post',(x,y,0),(x,y,6),.065,trim);box('Lamp head',(x,y,6),(.5,.7,.12),amber)
 bpy.ops.object.light_add(type='AREA',location=(x,y,5.8));l=bpy.context.object;l.data.energy=650;l.data.color=(1,.65,.35);l.data.shape='DISK';l.data.size=5
bpy.ops.object.light_add(type='AREA',location=(0,-4,9));bpy.context.object.data.energy=1800;bpy.context.object.data.color=(.4,.58,1);bpy.context.object.data.size=10
bpy.ops.object.light_add(type='AREA',location=(1,-9,4));bpy.context.object.data.energy=450;bpy.context.object.data.size=6

def vehicle(n,pos,ma,is_truck=False):
 root=empty(n,pos);w=2.35;length=5.3
 box(n+' chassis',(0,0,.75),(w,length,.65),ma,root)
 for x in [-1.2,1.2]:
  for y in [-1.65,1.6]:
   wh=rod('Wheel',(x-.14,y,.58),(x+.14,y,.58),.48,black,root)
   rod('Hub',(x-.15,y,.58),(x+.15,y,.58),.23,trim,root)
 box('Grille',(0,-2.68,.95),(1.5,.07,.48),trim,root)
 for x in [-.93,.93]:
  box('Headlight',(x,-2.7,1.18),(.22,.07,.53 if not is_truck else .25),white,root)
  box('Tail light',(x,2.68,1.18),(.18,.06,.45),red,root)
 if is_truck:
  box('Armored cash compartment',(0,1,1.9),(2.35,3.2,2.15),ma,root)
  box('Cab roof',(0,-1.7,2.5),(2.35,1.9,.16),ma,root)
  box('Cab rear',(0,-.75,1.85),(2.3,.12,1.4),ma,root)
  box('Windshield',(0,-2.53,2.05),(2.08,.09,.65),glass,root)
  box('Hood',(0,-2.3,1.4),(2.3,.7,.4),ma,root)
  door=empty('Armored cab door • open',(1.18,-2.5,1.5),root)
  box('Open door panel',(0,.6,0),(.12,1.2,.8),ma,door);box('Open door window',(0,.6,.6),(.09,1.2,.5),glass,door);door.rotation_euler.z=-1.15
  text('Truck side marking','CASH / 07',(1.19,1,2),.32,eyes,(pi/2,0,pi/2),root)
  box('Broken mirror',(1.38,-2.25,1.1),(.14,.25,.35),black,root)
 else:
  box('Roof',(0,.05,2.55),(2.35,4.65,.15),ma,root)
  box('Hood',(0,-2,1.4),(2.32,1.25,.35),ma,root)
  
  for side in [-1,1]:box('Rear quarter pillar',(side*1.08,2.35,1.8),(.18,.55,1.45),ma,root)
  for x in [-1.14,1.14]:
   for y in [-1.42,.35,1.9]:box('Window pillar',(x,y,2.04),(.1,.1,.9),ma,root)
   
   if x<0:box('Rear side glass',(x,1.15,2.07),(.07,1.45,.72),glass,root)
  # Open front glazing preserves readable inside selfie blocking.
  for x in [-.57,.57]:
   box('Seat cushion',(x,-.7,1.02),(.68,.68,.18),black,root);box('Seat back',(x,-.3,1.45),(.68,.17,.95),black,root)
  box('Rear bench',(0,.9,1.13),(1.85,.7,.25),black,root)
  box('Dashboard',(0,-1.57,1.48),(2,.34,.2),black,root)
  rod('Steering wheel',(-.58,-1.43,1.58),(-.58,-1.35,1.58),.24,black,root)
  text('Escalade badge','ESCALADE',(0,-2.725,1.08),.13,black,parent=root)
 return root
truck=vehicle('ARMORED TRUCK',(-3,1,0),truckmat,True)
suv=vehicle('ESCALADE',(2.5,2,0),suvmat)
suv.rotation_euler.z=pi
bpy.ops.object.light_add(type='AREA',location=(0,0,0));cabin=bpy.context.object;cabin.name='Cabin fill';cabin.parent=suv;cabin.location=(0,-.4,2.4);cabin.data.energy=35;cabin.data.size=1.5
doors=[]
for side in [-1,1]:
 d=empty('Escalade front door '+str(side),(side*1.2,-1.42,1.4),suv)
 box('Door panel',(0,.84,-.08),(.1,1.65,.75),suvmat,d);box('Door upper rim',(0,.84,.99),(.08,1.65,.07),suvmat,d);doors.append(d)
rear_door=empty('Escalade rear passenger door',(1.2,.35,1.4),suv)
box('Rear door panel',(0,.76,-.08),(.1,1.5,.75),suvmat,rear_door);box('Rear door glass',(0,.76,.67),(.07,1.5,.65),glass,rear_door)
hatch=empty('Rear hatch',(0,2.59,2.53),suv);box('Hatch',(0,0,-.63),(2.3,.12,1.25),suvmat,hatch);hatch.rotation_euler.x=1.65
for i in range(9):
 o=box('Scattered banknote',(-1.5+(i%3)*.3,-.8+(i//3)*.36,.035),(.2,.1,.015),paper);o.rotation_euler.z=i*.72

def human(n,ma):
 root=empty(n);parts={}
 parts['torso']=box(n+' torso',(0,0,1.12),(.5,.32,.66),ma,root)
 parts['head']=ball(n+' balaclava',(0,0,1.67),(.205,.185,.25),black,root)
 for x in [-.075,.075]:ball('Mask eye slit',(x,-.174,1.71),(.053,.024,.025),eyes,root)
 for s in [-1,1]:
  for limb in ['upperarm','forearm','thigh','shin']:parts[(limb,s)]=rod(n+' '+limb+str(s),(0,0,0),(0,0,1),.085 if 'arm' in limb else .105,ma if limb!='shin' else black,root)
  parts[('hand',s)]=ball('Gloved hand',(0,0,0),(.075,.07,.09),black,root)
  parts[('foot',s)]=box('Boot',(0,0,0),(.19,.31,.13),black,root)
 return root,parts
chars=[human('LEADER',clothes[0]),human('DRIVER',clothes[1]),human('LOADER',clothes[2])]
def sack(n):
 root=empty(n);ball('Canvas sack',(0,0,0),(.27,.22,.34),money,root);ball('Tied neck',(0,0,.34),(.1,.1,.12),money,root);return root
bags=[sack('Money sack '+str(i+1)) for i in range(5)]

def interp(t,pts):
 if t<=pts[0][0]:return Vector(pts[0][1])
 for (a,p),(b,q) in zip(pts,pts[1:]):
  if t<=b:
   u=(t-a)/(b-a);u=u*u*(3-2*u);return Vector(p).lerp(Vector(q),u)
 return Vector(pts[-1][1])
leadpath=[(0,(-.1,-1.3,0)),(1.3,(-.5,-1,0)),(4.65,(0,-6.7,0)),(5.6,(0,-6.7,0)),(8,(.4,-3,0)),(10,(.8,1.5,0)),(11.3,(.8,2.7,0)),(12.35,(1.92,2.75,.38)),(15,(1.92,2.75,.38))]
p2=[(0,(-1.2,-1.95,0)),(.9,(-1.2,-1.95,0)),(3.5,(2.1,-1.05,0)),(4.3,(2.1,-1.05,0)),(6.1,(-1.4,-.6,0)),(7,(-1.4,-.6,0)),(9.35,(2.1,-1.05,0)),(10,(4.1,-1,0)),(11.1,(4.1,2.75,0)),(12,(3.1,2.75,.38)),(15,(3.1,2.75,.38))]
p3=[(0,(.75,-.8,0)),(1.6,(-1.15,-.5,0)),(2.3,(-1.15,-.5,0)),(5,(2.9,-1.05,0)),(5.7,(2.9,-1.05,0)),(7.25,(-1.05,-.35,0)),(7.9,(-1.05,-.35,0)),(8.6,(2.95,-1.8,0)),(10,(2.95,-1.05,0)),(10.5,(.8,-1,0)),(11.5,(.8,1.2,0)),(12.1,(2.05,1.2,.4)),(15,(2.05,1.2,.4))]
bpy.ops.object.camera_add();cam=bpy.context.object;cam.name='SHOT • stationary to right-hand selfie';sc.camera=cam;cam.data.lens=23;cam.data.clip_start=.05;cam.data.clip_end=150
cam.rotation_mode='QUATERNION'
fixed=Vector((0,-8,1.55));fixedq=(Vector((.1,1,1.4))-fixed).to_track_quat('-Z','Y')
for f in range(1,361):
 t=(f-1)/24;sc.frame_set(f);drive=max(0,t-13)**2*2.8;offset=Vector((0,drive,0));suv.location=Vector((2.5,2,0))+offset;key(suv,f)
 positions=[]
 for idx,path in enumerate([leadpath,p2,p3]):
  root,parts=chars[idx];pos=interp(t,path)+(offset if t>12.4 else Vector((0,0,0)));positions.append(pos);root.location=pos
  vel=interp(min(t+.04,14.99),path)-interp(max(t-.04,0),path);walking=vel.length>.002 and t<12.15
  angle=0 if idx==0 or t>=11.5 else math.atan2(vel.x,-vel.y) if walking else (0 if t<2 else pi)
  angle=angle if t<11.5 else pi*max(0,min(1,(t-11.5)/.7))
  root.rotation_euler.z=angle;key(root,f)
  seat=max(0,min(1,(t-11.7)/.6));step=sin(t*9+idx*2)*.28 if walking else 0
  for s in [-1,1]:
   hip=(s*.15,0,.84); knee=(s*.15,-.32*seat +step*s*.5,.48);ankle=(s*.15,-.4*seat+step*s,.13)
   shoulder=Vector((s*.29,0,1.4))
   if idx==0 and s==-1 and t>4.1:
    u=max(0,min(1,(t-4.1)/.7));hand=Vector((-.31,-.15,1.02)).lerp(Vector((-.39,-1.0,1.43)),u);elbow=Vector((-.39,-.39,1.29))
   elif idx==0 and s==1 and 5.6<t<11:
    hand=Vector((.5,-.28,1.26+.18*sin(t*5)));elbow=Vector((.5,-.03,1.13))
   else:
    carry=idx>0 and ((idx==1 and (t<4 or 6.7<t<9.5)) or (idx==2 and (1.8<t<5.4 or 7.6<t<10.2)))
    hand=Vector((s*.31,-.32 if carry else step*s,.8 if carry else .88));elbow=Vector((s*.36,-.22 if carry else step*s*.4,1.12))
   segment(parts[('upperarm',s)],shoulder,elbow);segment(parts[('forearm',s)],elbow,hand);parts[('hand',s)].location=hand
   segment(parts[('thigh',s)],hip,knee);segment(parts[('shin',s)],knee,ankle);parts[('foot',s)].location=Vector(ankle)+Vector((0,-.08,-.04))
  if idx==0 and 5.6<t<11.2:parts['head'].rotation_euler.x=.055*sin(t*4)
  for ob in parts.values():key(ob,f)
 # Each sack follows a different timed cab -> carrier -> cargo route.
 for i,b in enumerate(bags):
  idx=1 if i in [0,2] else 2
  start,end=[(0,3.9),(2.1,5.3),(6.8,9.5),(7.8,10.1),(0,0)][i]
  if i==4:bp=Vector((2.5,.2,1.25))+offset
  elif t<start:bp=Vector((-1.9,-.5+i*.15,1.25))
  elif t<end:
   r=chars[idx][0];ang=r.rotation_euler.z;bp=positions[idx]+r.rotation_euler.to_matrix()@Vector((0,-.4,.62))
   u=max(0,min(1,(t-(end-.45))/.45));bp=bp.lerp(Vector((2.15+(i%2)*.55,.3-(i//2)*.35,1.25)),u)
  else:bp=Vector((2.15+(i%2)*.55,.3-(i//2)*.35,1.25))+offset
  b.location=bp;key(b,f)
 for j,d in enumerate(doors):
  op=max(0,min(1,(t-10.1-j*.15)/.6))*max(0,min(1,(12.9-t)/.55));d.rotation_euler.z=(-1 if j==0 else 1)*1.15*op;key(d,f)
 rear_door.rotation_euler.z=1.2*max(0,min(1,(t-10.2)/.5))*max(0,min(1,(12.6-t)/.5));key(rear_door,f)
 hatch.rotation_euler.x=1.65*max(0,min(1,(11.2-t)/.8));key(hatch,f)
 if t<=5:cam.location=fixed;cam.rotation_quaternion=fixedq
 else:
  u=min(1,(t-5)/.7);u=u*u*(3-2*u)
  lp=positions[0];rot=chars[0][0].rotation_euler.to_matrix();dest=lp+rot@Vector((-.39,-1.08,1.72));target=lp+rot@Vector((-.14,0,1.59))
  q=(target-dest).to_track_quat('-Z','Y');cam.location=fixed.lerp(dest,u);cam.location.z+=sin(u*pi)*.18;cam.rotation_quaternion=fixedq.slerp(q,u)
 cam.keyframe_insert(data_path='location',frame=f);cam.keyframe_insert(data_path='rotation_quaternion',frame=f)
 cam.data.lens=23 if t<=5 else 23-7*min(1,(t-5)/.7);cam.data.keyframe_insert(data_path='lens',frame=f)
for name,frame in [('01 • LOCKED CAMERA',1),('02 • RIGHT HAND PICKUP',121),('03 • SELFIE / LOADING',138),('04 • BOARDING',241),('05 • DRIVE AWAY',313)]:sc.timeline_markers.new(name,frame=frame)
sc['Description']='15-second single-take blocking. Stationary 0–5s; right-hand selfie pickup; bags loaded; boarding; getaway. 24fps. No audio.'
sc.frame_set(1)
for area in bpy.context.screen.areas:
 if area.type=='VIEW_3D':area.spaces.active.region_3d.view_perspective='CAMERA'
sc.render.image_settings.file_format='PNG';sc.render.filepath=WORK+'/frames/'
bpy.ops.wm.save_as_mainfile(filepath=OUT+'/Night_Getaway_Blocking.blend')
for f in [1,120,145,216,276,312,360]:
 sc.frame_set(f);sc.render.filepath=WORK+'/check_%03d.png'%f;bpy.ops.render.render(write_still=True)
