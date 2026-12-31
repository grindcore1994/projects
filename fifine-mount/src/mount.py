"""FIFINE mount and open reel for the monitor arm. All dimensions in mm.
Coordinates in the STL files correspond to the flat print faces.
Assembly origin = centre of the visible face of the saddle. The reel is
translated in -Z and the saddle is turned by 180 degrees about X.
"""
from geometry import *
import json
from probe import PLATE, HEAD, LENGTH, screw
# Values inferred from a ruler, adjustable by pads and two standard ties.
ARM_W,ARM_T = 45.,36.
CLEAR = 48.5
PAD = 1.
REACH = 65.
TIE_Y = 20.
TIE_X = 31.5
LIP_H = 11.
# Stadium-shaped drum. End radii and half length of centre segment.
CORE=20.
SPAN=24.
RIM=34.
FRONT=31.5
REEL_H=40.
TUBE_Z=34.55
SLOT_W=6.6
def stadium(r,l=SPAN,x=0,y=0):
    return C.batch_hull([C.circle(r,112).translate((x,y+j*l)) for j in [-1,1]])
def stadium3(r,l,z0,z1,x=0,y=0):
    return shift(M.extrude(stadium(r,l,x,y),z1-z0),z=z0)
def roundrect(w,h,r,x=0,y=0):
    return C.batch_hull([C.circle(r,64).translate((x+i*(w/2-r),y+j*(h/2-r))) for i in [-1,1] for j in [-1,1]])
def prism(poly,z0,z1):
    return shift(M.extrude(poly,z1-z0),z=z0)
def course(sections):
    # Convex sections only. Small slabs meet at the requested break points.
    pieces=[]
    for (a,za),(b,zb) in zip(sections,sections[1:]):
        if za>=zb: raise ValueError('Non-monotone profile')
        pieces.append(M.batch_hull([prism(a,za,za+.003),prism(b,zb-.003,zb)]))
    return M.batch_boolean(pieces,md.OpType.Add).simplify(.004)
def material_xz(pts,mid_y,w):
    shape=np.array(pts,dtype=float)
    if np.sum(shape[:,0]*np.roll(shape[:,1],-1)-shape[:,1]*np.roll(shape[:,0],-1))<0:
        shape=shape[::-1].copy()
    return shift(M.extrude(C(shape),w).rotate((90,0,0)),y=mid_y+w/2)
def fairlead(y):
    # Flared lead-in distributes contact at the turn on the outside of the part.
    cut=course([(roundrect(7.6,8.2,1.6,TIE_X,y),-.15),
                (roundrect(4.2,7.2,1.0,TIE_X,y),1.55),
                (roundrect(4.2,7.2,1.0,TIE_X,y),PLATE-.6),
                (roundrect(5.6,7.8,1.3,TIE_X,y),PLATE+.1)])
    return cut
def upper():
    def wing(d):
        return C.batch_hull([roundrect(78-2*d,65-2*d,10-d),C.circle(17.5-d,112).translate((-REACH,0))])
    s=course([(wing(.8),0),(wing(0),.8),(wing(0),PLATE-1.6),(wing(1.6),PLATE)])
    for sign in (-1,1):
        # The lips register the edges, tension is supplied by the two ties.
        x=(CLEAR/2+2.0)*sign
        def rail(w,h,r,xx=x): return roundrect(w,h,r,xx,0)
        lip=course([(rail(5.0,56,2,x+sign*.5),PLATE-.7),
                    (rail(5.0,56,2,x+sign*.5),PLATE),
                    (rail(4,52,1.8),PLATE+2.0),
                    (rail(4,52,1.8),PLATE+LIP_H-1.1),
                    (rail(2.2,50,1),PLATE+LIP_H)])
        s=s+lip
    for y in [-TIE_Y,TIE_Y]:
        p=fairlead(y)
        s=s-(p+p.mirror((1,0,0)))
    # Flat seat, straight clearance bore and two chamfers, no tapered screw required.
    bore=ring_profile([(0,-.1),(6.0,-.1),(5.2,.7),(5.2,PLATE-.95),(6.25,PLATE+.1),(0,PLATE+.1)],112)
    s=s-shift(bore,-REACH)
    # Independent tether eye for cord to the rigid outer ring.
    eye=course([(stadium(3.35,3.8,-44),-.1),(stadium(2.5,3.8,-44),.75),
                (stadium(2.5,3.8,-44),PLATE-.75),(stadium(3.35,3.8,-44),PLATE+.1)])
    return (s-eye).simplify(.002)
def reel():
    # The outer flange prints against the plate. The second flange grows
    # at 45 degrees and has 2 short bridges for the clamping ties.
    profile=[(RIM-.75,0),(RIM,.75),(RIM,2.95),(RIM-.85,3.8),
             (CORE+1.,3.8),(CORE,4.8),(CORE,20.8),(FRONT,32.3),
             (FRONT,REEL_H-.8),(FRONT-.8,REEL_H)]
    # Convex extrusion by revolving a section at the ends and connecting
    # the end caps with a straight segment. A single central through-opening.
    half=ring_profile([(0,0)]+profile+[(0,REEL_H)],112)
    center=material_xz(profile+[(-x,z) for x,z in reversed(profile)],0,2*SPAN)
    s=(center+shift(half,y=SPAN)+shift(half,y=-SPAN)).simplify(.003)
    bore=course([(stadium(15.65),-.1),(stadium(14.75),.8),(stadium(14.75),REEL_H-.8),(stadium(15.65),REEL_H+.1)])
    s=s-bore
    # Slots in the side walls only. A 6.6 mm bridge spans each tunnel.
    # Chamfers on both mouths make threading a flexible tie easier.
    for y in [-TIE_Y,TIE_Y]:
        tunnel=course([(roundrect(7.6,3.8,.85),14.45),(roundrect(SLOT_W,2.8,.6),15.45),
                       (roundrect(SLOT_W,2.8,.6),30.1),(roundrect(8.4,5.6,1.35),31.65)])
        # (u,v,w) -> (w,u,v)
        tool=shift(tunnel.transform([[0,0,1,0],[1,0,0,0],[0,1,0,0]]),y=y,z=TUBE_Z)
        s=s-(tool+tool.mirror((1,0,0)))
    # Open dog-leg parking slots. Thread the cable sideways, no USB plugs
    # have to pass through the mount. The inner stop is round and loose.
    # rounded ends and small bevels for the cable jacket
    def toolpiece(a,b):
        def seg(p): return C.batch_hull([C.circle(p,64).translate(x) for x in (a,b)])
        return course([(seg(4.05),-.1),(seg(3.25),.7),(seg(3.25),3.1),(seg(4.05),3.9)])
    tool=toolpiece((38,6),(28.,-1.))+toolpiece((28.,-1.),(28.,-7.))
    return (s-(tool+tool.rotate((0,0,180)))).simplify(.002)
def test_band():
    # 6 mm slice with the exact guide spacing, thin web and shorter rails.
    return (upper() ^ box(-29,-3,PLATE-2.6,29,3,PLATE+7)).simplify(.002)
def assembly(t=ARM_T,pad=PAD):
    front=upper().rotate((180,0,0))
    back=shift(reel(),z=-PLATE-2*pad-t-REEL_H)
    return front,back
if __name__=='__main__':
    data=[save(upper(),'A_Saddle'),save(reel(),'B_Reel'),save(test_band(),'Gauge_Arm')]
    data.append(save(screw(),'Gauge_38_16'))
    (OUT/'src'/'meshes.json').write_text(json.dumps(data,indent=2))
