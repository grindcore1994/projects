"""Thin cable reel. Same hooks, winding space and slide-on fit as reel() in clamp.py."""
from clamp import *
RIM_T=2.4; CUT=3.8-RIM_T; H=REEL_H-CUT      # thinner rim, so the reel is shorter
WALL=2.4; HOLE=14.75; WIDE=CORE-WALL        # hollow drum; narrow hole only near the hooks
def reel_thin():
    p=[(RIM-.6,0),(RIM,.6),(RIM,RIM_T-.6),(RIM-.6,RIM_T),(CORE+1.,RIM_T),(CORE,RIM_T+1),(CORE,20.8-CUT),
       (FRONT,32.3-CUT),(FRONT,H-.8),(FRONT-.8,H)]
    half=ring_profile([(0,0)]+p+[(0,H)],112)
    s=xz(poly(p+[(-x,z) for x,z in reversed(p)]),-SPAN,SPAN)+shift(half,y=SPAN)+shift(half,y=-SPAN)
    s=s-prism(stadium(HOLE),-1,H+1)
    top=H-6.8-2.                            # 2 mm of material under the hook pockets
    s=s-prism(stadium(WIDE),-1,top-(WIDE-HOLE))
    s=s-M.batch_hull([slab(stadium(WIDE),top-(WIDE-HOLE)-.01),slab(stadium(HOLE),top)])   # 45 deg
    s=s-M.batch_hull([slab(stadium(HOLE),H-.9),slab(stadium(HOLE+.9),H+.05)])
    # flared ends carry no hooks: leave only a shell there
    g=3.2; z0=20.8-CUT; z1=32.3-CUT
    f=ring_profile([(0,z0-6),(WIDE,z0-6),(WIDE,z0+g-WALL),(FRONT-g,z1),(FRONT-g,H+1),(0,H+1)],112)
    for j in(-1,1):
        far=box(-50,SPAN+3,-1,50,99,60) if j>0 else box(-50,-99,-1,50,-SPAN-3,60)
        s=s-(shift(f,y=j*SPAN)^far)
    for x in(-HOOK_X,HOOK_X):
        for y0 in HOOKS:
            y=y0-REEL_DY
            slot=hook(y-TRAVEL,.3,TRAVEL+.3,False)
            pocket=xz(poly([(-5.5,1),(5.5,1),(5.5,-6.8),(-5.5,-6.8)]),y-TRAVEL-.6,y-TRAVEL+HOOK_L+.6)
            s=s-shift(slot+pocket,x,0,H)
        ridge=M.cylinder(5.8,1.45,1.45,48,True).rotate((0,90,0))
        s=s-shift(ridge,x,HOOKS[1]+8.2-REEL_DY,H-6+.35)
    def piece(a,b):
        def seg(r): return C.batch_hull([C.circle(r,64).translate(q) for q in(a,b)])
        return (prism(seg(3.25),-.1,RIM_T+.1)+M.batch_hull([slab(seg(3.85),-.1),slab(seg(3.25),.5)])
                +M.batch_hull([slab(seg(3.25),RIM_T-.5),slab(seg(3.85),RIM_T+.1)]))
    t=piece((38,6),(28,-1))+piece((28,-1),(28,-7))
    return (s-t-t.rotate((0,0,180))).simplify(.002)
if __name__=='__main__':
    s=reel_thin(); save(s,'2_Reel_Thin'); old=reel()
    print('volume cc old/new',round(old.volume()/1000,1),round(s.volume()/1000,1))
    b=body(); p=placed(); at=lambda dy,z=0: shift(s,0,REEL_DY+dy,REAR-H-.15-z)
    v=lambda a,c: round((a^c).volume(),3)
    print('locked fit',{k:v(at(0),p[k]) for k in p if k!='reel'})
    print('entry fit',{k:v(at(TRAVEL),p[k]) for k in p if k!='reel'})
    print('pull off at entry',[v(at(TRAVEL,d),b) for d in(0,1,2,3,5,7)])
    print('locked pull (>0)',v(at(0,1.5),b),' old',v(shift(old,0,REEL_DY,REAR-REEL_H-1.65),b))
    print('slide',[v(at(d),b) for d in(0,.5,1,2,4,6,8,10,11)],'past stop',v(at(-1),b))
    for t in(34.,38.): q=placed(t); print('arm',t,[v(at(0),q[k]) for k in('screw0','screw1','mic_knob','arm')])
    # thinnest material above the drum hole, sampled from horizontal sections
    print('section area mm2',{z:round(s.slice(z).area()) for z in(1,10,18,24,26,28,30,34,37)})
