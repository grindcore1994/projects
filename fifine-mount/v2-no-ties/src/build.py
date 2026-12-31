from clamp import *
import json
from itertools import combinations
R=[save(body().rotate((90,0,0)),'1_Clamp'),save(reel(),'2_Reel'),save(clamp_screw(),'3_Clamp_Screw_x2'),
 save(shoe(),'4_Shoe'),save(mic_bolt().rotate((90,0,0)),'5_Mic_Bolt'),save(mic_bolt(4.45).rotate((90,0,0)),'5_Mic_Bolt_loose'),
 save(mic_knob(),'6_Mic_Knob'),save(washer(),'7_Washer'),save(test_slice(),'T_Arm_Test')]
rep={'parts':R,'fit':{}}
for t in(34.,36.,38.):
    p=placed(t); bad={}
    for a,b in combinations(p,2):
        v=(p[a]^p[b]).volume()
        if v>.01: bad[a+'/'+b]=round(v,3)
    rep['fit'][t]=bad; print('arm',t,'overlaps',bad)
    print('  tip beyond jaw',IN_D-t-3,'knob gap',round(REAR-(-t-3-SCREW_L),2))
p=placed(36.,REEL_DY+TRAVEL); print('reel entry overlap',{k:round((p['reel']^p[k]).volume(),3) for k in p if k!='reel'})
# straight pull-off in z at the entry position
r=p['reel']; print('pull off',[round((shift(r,z=-d)^p['body']).volume(),3) for d in(0,1,2,3,5,7)])
r=placed()['reel']; b=body()
print('locked pull (must be >0)',round((shift(r,z=-1.5)^b).volume(),2))
print('slide path',[round((shift(r,y=d)^b).volume(),3) for d in(0,.5,1,2,4,6,8,10,11)])
print('slide past stop (>0)',round((shift(r,y=-1)^b).volume(),2))
# put the clamp on the arm sideways, without shoe
print('slip on, arm lifted',[round((b^box(XL+d,-90,-LIP-.3-38,XL+d+45,90,-LIP-.3)).volume(),3) for d in(0,5,20,40,60)])
(OUT/'src'/'build.json').write_text(json.dumps(rep,indent=2,default=str))
