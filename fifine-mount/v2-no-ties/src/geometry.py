"""Small geometry library. All dimensions in mm. Run with Python 3.11."""
from pathlib import Path
import math
import numpy as np
import manifold3d as md
import trimesh
M, C = md.Manifold, md.CrossSection
OUT = Path(__file__).resolve().parents[1]
def shift(s,x=0,y=0,z=0): return s.translate((x,y,z))
def box(x1,y1,z1,x2,y2,z2):
    return shift(M.cube((x2-x1,y2-y1,z2-z1)),x1,y1,z1)
def cyl(r,z0,z1,x=0,y=0,rt=-1,n=96):
    return shift(M.cylinder(z1-z0,r,rt,n),x,y,z0)
def ring_profile(points,segments=96):
    return M.revolve(C(np.array(points,dtype=float)),segments)
def loft_radii(zz,rs):
    # each row of rs gives a closed polar section at its own height
    m,n=rs.shape
    tt=np.arange(n)*math.tau/n
    pos=np.stack([rs*np.cos(tt),rs*np.sin(tt),np.broadcast_to(zz[:,None],rs.shape)],axis=-1).reshape(-1,3)
    vtx=np.vstack([pos,[0,0,zz[0]],[0,0,zz[-1]]])
    a=np.arange((m-1)*n); b=a-a%n+(a+1)%n; j=np.arange(n); k=(j+1)%n
    f=np.vstack([np.column_stack((a,b,b+n)), np.column_stack((a,b+n,a+n)),
                 np.column_stack((k,j,j*0+m*n)),np.column_stack((a[-n:]+n,b[-n:]+n,j*0+m*n+1))])
    return M(md.Mesh64(np.ascontiguousarray(vtx,np.float64),np.ascontiguousarray(f,np.uint64)))
def as_mesh(s):
    data=s.to_mesh()
    return trimesh.Trimesh(data.vert_properties[:,:3].copy(),data.tri_verts.copy(),process=False)
def save(s,name,folder='STL',bed=True):
    assert s.status()==md.Error.NoError and s.volume()>0 and len(s.decompose())==1,(name,s.status())
    mesh=as_mesh(s)
    if bed: mesh.apply_translation([0,0,-mesh.bounds[0,2]])
    path=OUT/folder/(name+'.stl')
    path.parent.mkdir(parents=True,exist_ok=True)
    mesh.export(path)
    check=trimesh.load_mesh(path,process=True)
    assert check.is_volume and check.is_winding_consistent and check.is_watertight and check.body_count==1
    assert abs(check.volume-s.volume())<0.03
    assert check.area_faces.min()>1e-10,(name,check.area_faces.min())
    result=dict(name=name,mm=check.extents.round(3).tolist(),cc=round(check.volume/1000,3),
                faces=len(check.faces),solid=bool(check.is_volume),genus=int(1-check.euler_number/2))
    print(result)
    return result
