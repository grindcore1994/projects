"""3/8-16 RH plug gauge with FDM clearance. Use for hand fitting only."""
from geometry import *
PITCH=25.4/16
HEAD=3.0
PLATE=9.5
LENGTH=15.875
def screw():
    rmax=4.60
    rmin=rmax-.91
    # right hand, 60 degree included angle with clipped crest and root.
    rings=112
    angle=np.arange(rings)/rings
    th=np.arange(HEAD-.21, HEAD+LENGTH-PLATE, PITCH/40)
    th=np.append(th,HEAD+LENGTH-PLATE)
    phase=np.abs(((th[:,None]-HEAD)/PITCH-angle[None,:]+.5)%1-.5)
    thread=np.clip(rmax-(phase-.061)*PITCH*math.sqrt(3),rmin,rmax)
    # Flat stop limits penetration to the projected length of the real bolt.
    rad=np.minimum(thread,3.54+(HEAD+LENGTH-PLATE-th[:,None])*1.15)
    shank=loft_radii(th,rad)
    rr=8.5+.55*np.cos(math.tau*12*np.arange(192)/192)
    head=loft_radii(np.array([0,.42,HEAD-.42,HEAD]),np.array([rr-.42,rr,rr,rr-.42]))
    return head+shank
if __name__=='__main__':
    save(screw(),'Gauge_38_16')
