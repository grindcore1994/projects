"""FIFINE mount v2: fully printed, no cable ties, no metal hardware. mm.

Assembly frame: arm front face is z=0, arm body is z<0, arm axis is Y (up the
arm is +Y), microphone side is -X. The C-clamp opens towards +X.
"""
import sys
sys.dont_write_bytecode = True
from geometry import *

ARM_W, ARM_T = 45., 36.
IN_W, IN_D = 48.5, 43.          # clamp opening: width, depth
FRONT_T, REAR_T, SPINE = 12., 12., 13.
W = 50.                         # body width along the arm
LIP = 4.5
XL, XR = -IN_W/2, IN_W/2
REAR = -IN_D-REAR_T             # back face of the rear jaw
MIC = (-67., -5.)
TAB_X = -84.
SCREW_Y = 15.
SHOE_T, SOCKET = 5., 2.
SCREW_L, KNOB_H, KNOB_R = 20., 12., 12.
HOOK_X = 23.
HOOKS = (-14., 8.)              # lower end of each 10 mm hook
HOOK_L, TRAVEL, REEL_DY = 10., 11., -3.
KFLOOR, BHEAD, BPROJ, SLAB = 4., 5., 9., 6.4

def poly(p):
    p=np.array(p,float); q=np.roll(p,-1,0)
    if (p[:,0]*q[:,1]-p[:,1]*q[:,0]).sum()<0: p=p[::-1].copy()
    return C(p)
def rnd(c,r):                   # round convex corners, then concave ones
    c=c.offset(-r,md.JoinType.Round,2,64).offset(r,md.JoinType.Round,2,64)
    return c
def fillet(c,r):
    return c.offset(r,md.JoinType.Round,2,64).offset(-r,md.JoinType.Round,2,64)
def rrect(w,h,r,x=0,y=0):
    return C.batch_hull([C.circle(r,48).translate((x+i*(w/2-r),y+j*(h/2-r))) for i in(-1,1) for j in(-1,1)])
def prism(c,z0,z1): return shift(M.extrude(c,z1-z0),z=z0)
def slab(c,z,t=.004): return prism(c,z,z+t)
def xz(c,y0,y1):                # section in (x,z) extruded along y
    return shift(M.extrude(c,y1-y0).rotate((90,0,0)),y=y1)

def thread(rmax,depth,pitch,length,z0=0.,tip=0.,flat=.061,n=120,start=0.):
    """Right hand 60 degree thread, z0..z0+length, optional tapered tip."""
    a=np.arange(n)/n
    z=np.append(np.arange(0,length,pitch/36),length)
    ph=np.abs(((z[:,None]/pitch)-a[None,:]+.5)%1-.5)
    r=np.clip(rmax-(ph-flat)*pitch*math.sqrt(3),rmax-depth,rmax)
    if tip: r=np.minimum(r,rmax-depth-.6+np.maximum(0,(length-z[:,None])))
    if start: r=np.minimum(r,rmax-depth+np.maximum(0,z[:,None]-start))
    return shift(loft_radii(z,r),z=z0)

def knob(r,h,lobes=10,c=1.):
    t=np.arange(240)/240*math.tau
    rr=r-.7+.7*np.cos(lobes*t)
    return loft_radii(np.array([0,c,h-c,h]),np.array([rr-c,rr,rr,rr-c]))

def profile():
    f=poly([(TAB_X,0),(XR+6,0),(XR+6,FRONT_T),(TAB_X,FRONT_T)])
    sp=poly([(XL-SPINE,REAR),(XL,REAR),(XL,FRONT_T),(XL-SPINE,FRONT_T)])
    rj=poly([(XL-SPINE,REAR),(30,REAR),(30,-IN_D),(XL-SPINE,-IN_D)])
    lip=poly([(XR,-LIP),(XR+6,-LIP),(XR+6,1),(XR,1)])
    return rnd(fillet(f+sp+rj+lip,2.0),1.6)

def hook(y,grow=0.,extra=0.,chamfer=True):
    """Dovetail tooth on the rear jaw. grow: flank clearance."""
    n,h=2.5+grow,5.+grow
    d=6.0+grow
    c=poly([(-n,1),(n,1),(n,-.6),(h,-.6-(h-n)),(h,-d),(-h,-d),(-h,-.6-(h-n)),(-n,-.6)])
    s=xz(c,y,y+HOOK_L+extra)
    if chamfer:                 # 45 degree underside, prints without support
        cut=M.extrude(poly([(0,0),(0,-8),(8,-8)]),20)      # (y,z) triangle
        cut=cut.transform([[0,0,1,-10],[1,0,0,y],[0,1,0,0]])
        s=s-cut
    return s

def body():
    s=xz(profile(),-W/2,W/2)
    # chamfer the outline at both ends of the extrusion
    core=profile()
    s=M.batch_boolean([xz(core.offset(-.8,md.JoinType.Miter),-W/2,-W/2+.004)]+
        [xz(core.offset(-.8+i*.2,md.JoinType.Miter),-W/2+i*.2,-W/2+(i+1)*.2+.001) for i in range(4)]+
        [xz(core,-W/2+.8,W/2-.8)]+
        [xz(core.offset(-i*.2-.2,md.JoinType.Miter),W/2-.8+i*.2-.001,W/2-.8+(i+1)*.2) for i in range(4)],md.OpType.Add)
    # trim the upper corner of the microphone tab
    s=s-shift(M.extrude(poly([(TAB_X-1,14),(TAB_X+3,14),(XL-SPINE-4,W/2+1),(TAB_X-1,W/2+1)]),40),z=-20)
    # microphone bolt hole, chamfered on both faces
    s=s-shift(ring_profile([(0,-.1),(6.1,-.1),(5.2,.8),(5.2,FRONT_T-.8),(6.1,FRONT_T+.1),(0,FRONT_T+.1)]),*MIC)
    for y in(-SCREW_Y,SCREW_Y):
        t=thread(8.45,1.6,3.,REAR_T+6)
        lead=ring_profile([(0,-.1),(9.2,-.1),(7,2.1),(7,REAR_T-2.1),(9.2,REAR_T+.1),(0,REAR_T+.1)])
        s=s-shift(t,0,y,REAR-3)-shift(lead,0,y,REAR)
    for x in(-HOOK_X,HOOK_X):
        for y in HOOKS: s=s+shift(hook(y),x,0,REAR)
        # detent ridge on the back of the upper hook
        ridge=M.cylinder(5,1.3,1.3,48,True).rotate((0,90,0))
        s=s+shift(ridge,x,HOOKS[1]+8.2,REAR-6+.45)
    return s.simplify(.002)

def clamp_screw():
    s=knob(KNOB_R,KNOB_H,8)+thread(8.,1.6,3.,SCREW_L+.5,KNOB_H-.5,tip=1.)
    s=s+cyl(6.4,KNOB_H-1,KNOB_H+SCREW_L)
    return s.simplify(.002)

def shoe():
    s=M.batch_hull([slab(rrect(39,49,4),0),slab(rrect(40,50,4.5),.5),slab(rrect(40,50,4.5),SHOE_T-.5),slab(rrect(39,49,4),SHOE_T-.004)])
    for y in(-SCREW_Y,SCREW_Y): s=s-cyl(7.4,SHOE_T-SOCKET,SHOE_T+1,0,y,8.2)
    return s

def mic_bolt(r=4.60):
    """Prints lying on its side, so layers run along the bolt."""
    L=KFLOOR+FRONT_T+BPROJ
    s=M.batch_hull([slab(rrect(19,SLAB+4,1),0),slab(rrect(20,SLAB+4,1),.6),slab(rrect(20,SLAB+4,1),BHEAD-.004)])
    s=s+cyl(4.5,BHEAD-1,BHEAD+L-14)+cyl(5.3,BHEAD-.01,BHEAD+.8,rt=4.5)
    s=s+thread(r,.95,25.4/16,14.5,BHEAD+L-14.5,tip=1.,n=96)+cyl(r-.95,BHEAD+L-16,BHEAD+L-1)
    s=s^box(-30,-SLAB/2,-1,30,SLAB/2,99)
    if r<4.6: s=s-M.cylinder(20,1.0,1.0,24,True).rotate((90,0,0))   # notch = looser one
    return s.simplify(.001)

def mic_knob():
    s=knob(15.5,KFLOOR+BHEAD+1.5,10)
    s=s-prism(rrect(20.8,SLAB+.7,.8),KFLOOR,30)
    s=s-ring_profile([(0,-.1),(5.6,-.1),(5.,.5),(5.,KFLOOR-.9),(5.9,KFLOOR+.1),(0,KFLOOR+.1)])
    return s

def washer(): return cyl(11,0,1.6)-cyl(5.2,-1,3)

# --- cable reel, Codex geometry without tie tunnels, plus hook sockets
CORE,SPAN,RIM,FRONT,REEL_H=20.,24.,34.,31.5,40.
def stadium(r,l=SPAN): return C.batch_hull([C.circle(r,112).translate((0,j*l)) for j in(-1,1)])
def reel():
    p=[(RIM-.75,0),(RIM,.75),(RIM,2.95),(RIM-.85,3.8),(CORE+1.,3.8),(CORE,4.8),(CORE,20.8),
       (FRONT,32.3),(FRONT,REEL_H-.8),(FRONT-.8,REEL_H)]
    half=ring_profile([(0,0)]+p+[(0,REEL_H)],112)
    s=xz(poly(p+[(-x,z) for x,z in reversed(p)]),-SPAN,SPAN)+shift(half,y=SPAN)+shift(half,y=-SPAN)
    s=s-prism(stadium(14.75),-1,REEL_H+1)
    for za,zb,ra,rb in((-.05,.9,15.65,14.75),(REEL_H-.9,REEL_H+.05,14.75,15.65)):
        s=s-M.batch_hull([slab(stadium(ra),za),slab(stadium(rb),zb-.004)])
    for x in(-HOOK_X,HOOK_X):
        for y0 in HOOKS:
            y=y0-REEL_DY
            # in the reel frame the jaw face is z=REEL_H; the hook points down
            slot=hook(y-TRAVEL,.3,TRAVEL+.3,False)
            pocket=xz(poly([(-5.5,1),(5.5,1),(5.5,-6.8),(-5.5,-6.8)]),y-TRAVEL-.6,y-TRAVEL+HOOK_L+.6)
            s=s-shift(slot+pocket,x,0,REEL_H)
        ridge=M.cylinder(5.8,1.45,1.45,48,True).rotate((0,90,0))
        s=s-shift(ridge,x,HOOKS[1]+8.2-REEL_DY,REEL_H-6+.35)
    def piece(a,b):
        def seg(r): return C.batch_hull([C.circle(r,64).translate(q) for q in(a,b)])
        return (prism(seg(3.25),-.1,3.9)+M.batch_hull([slab(seg(4.05),-.1),slab(seg(3.25),.7)])
                +M.batch_hull([slab(seg(3.25),3.1),slab(seg(4.05),3.9)]))
    t=piece((38,6),(28,-1))+piece((28,-1),(28,-7))
    return (s-t-t.rotate((0,0,180))).simplify(.002)

def test_slice():
    """5 mm slice of the clamp profile: checks the arm width and depth."""
    c=profile() ^ poly([(XL-SPINE-1,REAR-1),(99,REAR-1),(99,99),(XL-SPINE-1,99)])
    c=c-c.offset(-5,md.JoinType.Round,2,48)
    return M.extrude(c,4.)
def test_nut():
    s=prism(rrect(26,26,4),0,REAR_T)
    s=s-shift(thread(8.45,1.6,3.,REAR_T+6),z=-3)
    s=s-ring_profile([(0,-.1),(9.2,-.1),(7,2.1),(7,REAR_T-2.1),(9.2,REAR_T+.1),(0,REAR_T+.1)])
    return s.rotate((90,0,0))   # same thread orientation as in the body

def placed(t=ARM_T, reel_dy=REEL_DY):
    """All parts in the assembly frame for arm thickness t."""
    tip=-t-(SHOE_T-SOCKET)
    p=dict(body=body(), shoe=shift(shoe().rotate((180,0,0)),z=-t),
           reel=shift(reel(),0,reel_dy,REAR-REEL_H-.15),
           arm=box(-ARM_W/2,-90,-t,ARM_W/2,90,0))
    for i,y in enumerate((-SCREW_Y,SCREW_Y)):
        z=tip-SCREW_L-KNOB_H
        # rotation that meshes the thread phases of screw and jaw
        ang=360*(((z+KNOB_H-.5)-(REAR-3))/3.)
        p[f'screw{i}']=shift(clamp_screw().rotate((0,0,ang)),0,y,z)
    p['mic_bolt']=shift(mic_bolt(),MIC[0],MIC[1],-KFLOOR-BHEAD)
    p['mic_knob']=shift(mic_knob().rotate((180,0,0)),MIC[0],MIC[1],0)
    return p
