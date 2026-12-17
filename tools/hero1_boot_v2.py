"""Blender background, run from repo root with -P tools/hero1_boot_v2.py -- --refined for v5."""
from pathlib import Path
import sys
import shutil
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from math import pi, sin, cos
root=Path(__file__).resolve().parents[1]
refined='--refined' in sys.argv
detail='--detail' in sys.argv or refined
shallow='--shallow' in sys.argv or detail
version='v5' if refined else 'v4' if detail else 'v3' if shallow else 'v2'
out=root/'assets/models/production/hero1/work'/('hero1_boot_'+version)
out.mkdir(parents=True,exist_ok=True)
shutil.copyfile(root/'ref/art-direction/传奇/Ashen Pilgrim/Boot-Concept.png',out/'Concept.png')
sys.path.insert(0, str(root / "tools"))
from hero1_source import open_armor
scene = open_armor(root, 'boot')
knee=bpy.data.objects['Knee.Cap.L'].users_collection[0]
ref=bpy.data.collections['01 | GLB']
shin=bpy.data.collections['04 | Greave.L']
target=Vector((.146,-.034,.071))
scene.render.resolution_x=900
scene.render.resolution_y=720
scene.cycles.samples=8
cams={}
for name,d in [('Front',(0,-1,0)),('Left',(1,0,0)),('Back',(0,1,0)),('Oblique',(1,-1,0))]:
    cam=cams[name]=bpy.data.objects[name]
    cam.location=target+Vector(d)
    cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.ortho_scale=.24
scene.camera=cams['Front']
def render(prefix,views=cams):
    for view in views:
        scene.camera=cams[view]
        scene.render.filepath=str(out/(prefix+'-'+view+'.png'))
        bpy.ops.render.render(write_still=True)
group=bpy.data.collections.new('05 | Boot.L')
scene.collection.children.link(group)
mats=[bpy.data.materials[k] for k in ('Smoked steel','Satin border','Recess','Edge glint')]
ang=.239
right=np.array([cos(ang),sin(ang),0])
rear=np.array([-sin(ang),cos(ang),0])
origin=np.array([132,15,0])
basis=np.array([right,rear,[0,0,1]])
def xyz(p):
    p=np.array(p,dtype=float)
    # Extend only the very front, keeping the foot seat and the heel locked.
    lead=np.clip((-p[...,1]-98)/44,0,1)
    if detail:
        lead=lead**1.6
        p[...,1]-=lead**2*(11-.32*abs(p[...,0])-.21*np.maximum(0,p[...,2]-12))
        return (origin+p@basis)*.001
    p[...,1]-=lead**2*(11-0.88*abs(p[...,0])-0.48*np.maximum(0,p[...,2]-12))
    return (origin+p@basis)*.001
def make(name,verts,faces,indices,edges=()):
    m=bpy.data.meshes.new(name)
    m.from_pydata(xyz(verts).tolist(),[],faces)
    assert not m.validate()
    m.update()
    ob=bpy.data.objects.new(name,m)
    group.objects.link(ob)
    for mat in mats:
        m.materials.append(mat)
    for f,i in zip(m.polygons,indices):
        f.material_index=int(i)
        f.use_smooth=True
    cuts=set(tuple(sorted(e)) for e in edges)
    for e in m.edges:
        if tuple(sorted(e.vertices)) in cuts:
            e.use_edge_sharp=True
    return ob

def cubic(table,z):
    x=table[:,0]
    v=table[:,1:]
    slope=np.gradient(v,x,axis=0)
    i=np.clip(np.searchsorted(x,z)-1,0,len(x)-2)
    d=x[i+1]-x[i]
    t=(z-x[i])/d
    return (v[i]*(1+2*t)*(1-t)**2+v[i+1]*(3-2*t)*t*t+
            d*t*(1-t)*((1-t)*slope[i]-t*slope[i+1]))


# Last stations along local Y. Width, crown elevation and centre shift
# follow the source mesh, with a flatter seat under the heel.
last=np.array([
 [-142,0,12,0],[-139,12,22,0],[-134,19,28,1],[-126,25,32,2],
 [-112,31,36,3],[-98,35,40,4],[-83,37.6,47,4],[-70,37,53,4],
 [-56,35,65,4],[-42,32,76,3],[-31,30,83,2],[-20,30,94,1],
 [-10,31,98,0],[1,31,96,0],[15,30,86,0],[26,27,72,0],
 [36,21,54,0],[42,13,43,0],[45,0,22,0]],float)
def shape(y):
    w,h,c=cubic(last,y)
    if y < -134:
        w=19*np.sqrt(max(0,1-((y+123)/19)**2))/.815
        h=13.45+14.55*np.sqrt(max(0,1-((y+122)/20)**2))/.8
    if y>36:
        w=21*np.sqrt(max(0,1-((y-18)/27)**2))/.74536
        h=21+33*np.sqrt(max(0,1-((y-18)/27)**2))/.74536
    w*=1-.52*max(0,(-y-96)/46)**1.8
    return w,h,c
def arch(y):
    t=np.clip((y+56)/47,0,1)
    return 10+11*t*t*(3-2*t)+1.5*max(0,(-104-y)/38)**2

def patch(name,grid,bands=None,loop=False,folds=(),caps=False,flip=False):
    g=np.array(grid)
    n,m=g.shape[:2]
    faces=[]
    colors=[]
    sharp=[]
    for i in range(n-1):
        for j in range(m if loop else m-1):
            a=i*m+j
            b=i*m+(j+1)%m
            faces.append((a,b,b+m,a+m))
            colors.append(0 if bands is None else bands[i])
            if i in folds:
                sharp.append((a,b))
            if not loop and j==m//2:
                sharp.append((a,a+m))
    if caps:
        faces.extend([tuple(reversed(range(m))),tuple(range((n-1)*m,n*m))])
        colors.extend([2,2])
        for k in (0,(n-1)*m):
            sharp.extend((k+j,k+(j+1)%m) for j in range(m))
    if flip:
        faces=[tuple(reversed(f)) for f in faces]
    return make(name,g.reshape(-1,3),faces,colors,sharp)

# Continuous welt above a raised arch and separate block heel.
def perimeter(heel=False):
    pts=[]
    for a in np.arange(192)*pi/96:
        if heel:
            y=12-33*cos(a)
            w,_,c=shape(y)
            w*=np.sqrt(max(0,1-(max(0,-y-11)/10)**2))
        else:
            y=-48.5-93.5*cos(a)
            w,_,c=shape(y)
        if detail and not heel:
            w+=np.interp(y,[-142,-66,-53,-36,-22,-10,0,18,45],[0,0,1.7,4.5,3.9,2,1,0,0])
        pts.append([c+w*(1 if a<pi else -1),y,0])
    return np.array(pts)
for heel in (False,True):
    p=perimeter(heel)
    rings=[]
    specs=([(0,-1),(1,0),(2,.45),(13,1),(14,1),(15,0)] if heel else
           [(0,-1),(1.2,.4),(2,.75),(7.3,.75),(8.4,1),(9.4,.8),(10,-.45)])
    if detail and not heel:
        specs[1]=(3.85,.75)
        specs[2]=(4.65,.75)
    for z,d in specs:
        row=[]
        for j,(x,y,_) in enumerate(p):
            tangent=p[(j+1)%len(p)]-p[j-1]
            normal=np.cross(tangent,[0,0,1])
            normal/=np.linalg.norm(normal)
            floor=0 if heel else arch(y)-10
            row.append([x,y,z+floor]+normal*d)
        rings.append(row)
    sole_obj=patch('Heel.L' if heel else 'Sole.L',rings,([2,2,0,0,0] if detail else [2,2,0,1,1]) if heel else [2,2,0,1,3,1],
          True,range(len(rings)),True)
    if detail and not heel:
        for f in sole_obj.data.polygons[192:384]:
            if p[f.index%192,1]>-13: f.material_index=1


T=np.linspace(-pi/2,pi/2,97)
def upper(y,a):
    w,h,c=shape(y)
    t=cos(a)
    x=c+w*sin(a)*(1-.15*t*t*min(1,max(0,(h-43)/40)))
    z=arch(y)-.3+(h-arch(y)+.3)*t**.93
    z+=min(1,(142+y)/19)*max(0,1-abs(y+108)/70)*3*(1-abs(sin(a)))**3
    return np.array([x,y,z])
def radial(a):
    return np.array([sin(a),0,cos(a)])
def unit(v):
    return v/np.linalg.norm(v)

# Single toe field under both articulated chevrons.
ys=-142+170*np.linspace(.012,1,117)**1.7
def under(y,a):
    p=upper(y,a)
    t=np.clip((y+89-49*abs(sin(a))**1.65)/29,0,1)
    factor=t*t*(3-2*t)*np.clip((-y+9)/20,0,1)*cos(a)**.6
    p-=radial(a)*factor*(8.5+4.5*sin(2*a)**2)
    if detail:
        p[0]-=sin(a)**5*4*np.clip((y+68)/21,0,1)*np.clip((-y+7)/29,0,1)
        p[0]*=1-.19*np.clip((y+22)/19,0,1)
        p[2]-=np.clip((y+28)/21,0,1)*max(0,p[2]-47)
    return p
shell=np.array([[under(y,a) for a in T] for y in ys])
patch('Sabatons.Vamp.L',shell)
make('Toe.Return.L',shell[0],[tuple(range(len(T)))],[0])

# Tapered swept inlays follow the toe's doubly curved surface.
def inlay(name,path,width,depth,fade=False):
    pts=np.array([under(y,a) for y,a in path])
    normals=np.array([unit(np.cross(upper(y,a+.0001)-upper(y,a-.0001),
                           upper(y+.001,a)-upper(y-.001,a))) for y,a in path])
    side=np.array([unit(np.cross(t,n)) for t,n in zip(np.gradient(pts,axis=0),normals)])
    t=np.linspace(0,1,len(pts))[:,None]
    size=(.06+.94*np.sin(pi*t)**.47) if fade else (.65+.35*np.sin(pi*t))
    if detail and name.startswith('Vine'):
        size=(.10+.90*(1-t**3)**.7) if fade else (.8+.2*np.sin(pi*t))
    rows=[pts+size*(side*x*width+normals*z*depth) for x,z in
          [(-.5,-.3),(-.4,.65),(0,1),(.4,.65),(.5,-.3)]]
    patch(name,rows,[2,1,1,2],flip=True)
inlay('Toe.Midrib',[(y,0) for y in ys if y<-60],2.7,.8)
if refined:
    # Carry the crest over the return to the welt.
    tip=under(ys[0],0)
    foot=np.array([0,-142.,10.9])
    rows=[]
    for t in np.linspace(0,1,12):
        p=(1-t)*foot+t*tip
        rows.append([p+[x*(.52+.48*t),-d,0] for x,d in
                     [(-1.1,-.12),(-.78,.48),(0,.78),(.78,.48),(1.1,-.12)]])
    patch('Toe.Crest.Return',rows,[1]*11)
for sign in (-1,1) if not detail else ():
    for k,(ctrl,w) in enumerate([
        ([[-141.93,.9],[-131,1.09],[-111,1.01],[-91,1.02],[-78,.98],[-63,.75],[-48,.58]],1.7),
        ([[-106,1.56],[-95,1.05],[-79,.89],[-70,.67],[-66,.44]],1.13),
        ([[-87,1.57],[-75,1.26],[-64,1.17],[-49,1.33],[-36,1.56]],.88),
        ([[-104,1.43],[-92,.93],[-90,.75],[-88,.5]],.68),
        ([[-100,1.17],[-88,1.01],[-71,1.15],[-55,1.44]],.62)]):
        ctrl=np.array(ctrl)
        path=[(y,sign*cubic(ctrl,y)[0]) for y in np.linspace(ctrl[0,0],ctrl[-1,0],93)]
        inlay(f'Vine.{sign}.{k}',path,w,.4,k>0)

if detail:
    # Local length and angle on the vamp. The lower tendrils share a stem.
    vines=[
        ([[-141.985,1.18],[-141,.96],[-138,.84],[-132,.8],[-121,.837],[-111,.916],[-99,.999],[-91,.976],[-84,.91],[-78,.72],[-72,.45],[-68,.34]],2.05),
        ([[-121,1.56],[-114,1.28],[-104,1.06],[-95,1.0],[-84,.955],[-73,.93],[-59,.99],[-51,1.08]],1.05),
        ([[-101,1.56],[-91,1.365],[-80,1.23],[-69,1.17],[-60,1.21],[-50,1.35]],1.04),
        ([[-115,1.315],[-108,1.08],[-103,.91],[-98,.77],[-94,.605]],.63),
        ([[-100,1.035],[-91,1.08],[-81,1.18],[-72,1.27]],.7),
        ([[-93,.99],[-82,.92],[-76,.825],[-70,.70],[-66,.53]],.76),
        ([[-119,.85],[-114,.805],[-109,.775],[-104,.755]],.57),
        ([[-126,.01],[-118,.14],[-109,.19],[-100,.15],[-92,.07]],.78)]
    if refined:
        # Reference landmarks back-projected onto the curved toe, in (y, angle).
        vines=[
            ([[-141.994,1.565],[-141.58,1.345],[-141.06,1.26],[-140,1.169],[-138.26,1.09],[-136,1.026],[-132.68,.972],[-121.83,.928],[-111.46,.955],[-98.94,.99],[-89.97,.986],[-81.96,.906],[-75.75,.772],[-70.39,.604],[-66.82,.575]],2.32),
            ([[-123,1.568],[-114.53,1.243],[-104.42,1.072],[-94.2,1.009],[-84.79,.996],[-72.87,.933],[-59.48,1.007],[-47.77,1.129]],1.21),
            ([[-101.5,1.569],[-91.04,1.354],[-80.29,1.244],[-69.84,1.23],[-59.02,1.29],[-45,1.476]],1.13),
            ([[-114.53,1.243],[-107.73,.967],[-102.64,.839],[-99.06,.726],[-96.61,.601]],.72),
            ([[-103,.978],[-92.21,1.122],[-82.27,1.25],[-73.11,1.347]],.71),
            ([[-93.47,1.01],[-83.36,.981],[-76,.909],[-68.9,.822],[-63.86,.784]],.91),
            ([[-123,.104],[-117,.346],[-111,.47],[-106,.522],[-100.35,.565]],.32),
            ([[-127.29,.015],[-119.28,.209],[-108.64,.176],[-97.94,.087],[-89.67,.001]],.86),
            ([[-118,.18],[-114,.15],[-110,.07],[-108,.002]],.56),
            ([[-105.7,.904],[-101.3,.853],[-96,.81],[-90,.726],[-85,.595]],.57)]
    for sign in (-1,1):
        for k,(ctrl,w) in enumerate(vines):
            ctrl=np.array(ctrl)
            stations=np.linspace(0,1,111)
            if refined and k==0:
                stations=stations**1.55
            path=[(y,sign*cubic(ctrl,y)[0]) for y in ctrl[0,0]+stations*(ctrl[-1,0]-ctrl[0,0])]
            inlay(f'Vine.{sign}.{k}',path,w,.54 if k==0 else .29,k>0)

def stud(p,n,r):
    n=unit(n)
    u=unit(np.cross(n,[0,1,0]))
    v=np.cross(n,u)
    rows=[[p+r*(n*z+d*(cos(a)*u+sin(a)*v)) for a in np.arange(24)*pi/12]
          for d,z in [(1,-.24),(1,.1),(.86,.33),(.53,.51),(.15,.57)]]
    patch('Gilt stud',rows,[2,1,3,1],True,[1],True)

# Plate rows run from the turned front edge to the raised back rim.
def sweep(ctrl,t):
    a,b,c,d,e=np.asarray(ctrl,float)[:,1:]
    k=1-t
    return k**4*a+4*k**3*t*b+6*k*k*t*t*c+4*k*t**3*d+t**4*e

for level in (0,1):
    grid=[]
    U=[0,.016,.036,.105,.125,.14,*np.linspace(.17,.84,22),.87,.89,.965,.99,1]
    for i,u in enumerate(U):
        row=[]
        for a in T:
            v=abs(a)*2/pi
            c=cos(a)
            # Shape in shoe coordinates: centre of each lip is lower than
            # its two shoulders. End points tuck into the quarter.
            if level:
                F=[[0,3,-75,64],[.38,17,-65,76],[.76,34,-51,71],[.95,38,-34,41],[1,34,-23,26]]
                B=[[0,2,-52,79],[.38,14,-47,93],[.76,28,-41,82],[.95,35,-27,61],[1,32,-11,39]]
            else:
                F=[[0,4,-97,46.5],[.38,19,-86,60],[.76,39,-69,54],[.95,44,-53,32],[1,38,-46,13]]
                B=[[0,3,-60,68],[.38,19,-54,72],[.76,34,-44,59],[.95,39,-33,32],[1,34,-26,18]]
            p=(1-u)*sweep(F,v)+u*sweep(B,v)
            center=3+u*(-1) if level else 4-u
            if a<0: p[0]=2*center-p[0]-6.3*v**3
            bevel=np.interp(u,[0,.016,.036,.105,.125,.14,.87,.89,.965,.99,1],
                            [-2.5,-.22,.72,.72,-.16,0,0,.7,.7,.18,-1.6])
            if level:
                p[2]+=u**2*(5.5*np.exp(-((v-.28)/.145)**2)-2.5)
            p+=radial(a)*(bevel-.9*sin(pi*u))
            if not level:
                p[2]-=u**3*(1.3+1.4*sin(2*a)**2)
                p[0]-=sin(a)*u**2*1.2
            p[0]+=sin(a)*(2.5*u+(5.8 if level else 3.5)*v**4)*v**2
            if a>0: p[0]-=v**5*(1.8 if level else 1.1)
            if detail:
                p[0]-=np.sign(a)*(4.2 if level else 4.65)*max(0,(v-.66)/.34)**2
            if shallow:
                # Raise the valley while keeping the lateral crowns and overlap fixed.
                lift=(1-u)*(4.5 if level else 5)+u*(7 if level else .6)
                p[2]+=lift*max(0,1-v/.40)**1.45
            row.append(p)
        grid.append(row)
    g=np.array(grid)
    # Return the leading edge into the shadow of the supporting leather.
    offsets=np.array([radial(a) for a in T])
    ledge=g[0]
    inset=ledge-1.45*offsets+[0,.5,0]
    bed=ledge-6*offsets+[0,5,0]
    patch('Lining.Lip.'+str(level),[ledge,inset,bed],[2,2],flip=True)
    for j in (0,-1):
        edge=g[:,j,:]
        end=edge.copy()
        end[:,0]*=.75
        end[:,2]-=1
        patch('Lining.Anchor',[edge,end],[2],flip=j==0)
    if level:
        end=g[-1]
        lining=[]
        for t in np.linspace(0,1,20):
            collarline=np.array([[25*sin(a),-31*cos(a),104-35*abs(sin(a))] for a in T])
            row=end*(1-t)+collarline*t
            row[:,0]*=1-.27*np.abs(np.sin(T))**2*(1-t)**2
            row[:,1]+=(1.7+1.1*sin(20*t))*sin(pi*t)
            lining.append(row)
        patch('Boot.Tongue.L',lining,[2]*19)
    m=len(T)
    obj=patch('Sabatons.Instep.'+str(level),g,folds=[1,2,3,4,5,27,28,29,30])
    for f in obj.data.polygons:
        i,j=divmod(f.index,m-1)
        f.material_index=2 if i in (0,4,30) or (not level and i>=27) else 3 if i in (1,29) else 1 if i in (2,3,28,29) and (level or i<6) or j in (47,48,21,74) else 0
        if detail and j in (21,74) and 5<=i<27:
            f.material_index=0
    for j in [24,44,52,72]:
        stud(g[7,j],np.cross(g[7,j+1]-g[7,j-1],g[8,j]-g[6,j]),1.28)

# The inner boot follows the inside of the greave aperture.
def collar(a,z,rx,ry,y):
    return np.array([rx*sin(a),y-ry*cos(a),z])
A=np.arange(128)*2*pi/128
shaft=[(33,29,33,5),(48,31,33,3),(62,31,34,2),(72,30,32,1),
       (85,27,32,0),(96,23,28,-1),(108,21,24,-2)]
if detail:
    shaft=[(z,rx-4,ry-3,y) for z,rx,ry,y in shaft]
patch('Boot.Shaft.L',[[collar(a,*r) for a in A] for r in shaft],[2]*6,True,caps=True)

# The counter is a continuous U-shaped plate around the heel. Its ridge
# descends from the rear quarter to the arch of the foot.
rows=[]
Q=np.linspace(-1,1,129)
for i,(u,rise) in enumerate([(0,0),(.018,.5),(.04,.5),(.055,0),(.17,0),(.29,0),
                             (.39,0),(.45,.3),(.49,.6),(.5,1),(.515,.7),(.6,.25),
                             (.71,0),(.82,0),(.91,0),(.94,.45),(.98,.45),(1,-.5)]):
    row=[]
    for q in Q:
        t=abs(q)
        side=1 if q>=0 else -1
        y=45-85*t*t
        w,_,c=shape(y)
        foot=np.array([c+side*w,y,arch(y)-.25])
        a=2.36*q
        # Above the heel seat the collar narrows under the greave.
        top=np.array([30.5*sin(a),2+36*cos(a),61+34*abs(cos(a))**1.35-4*t**6])
        tangent=np.array([sin(a),cos(a),0])
        mid=np.array([side*(35.8*sin(1.76*t)-3*t**5),43-80*t*t,55-35*t**2.1])
        b=(2*u if u<=.5 else 2*u-1)
        p=(foot*(1-b)+b*mid if u<=.5 else (1-b)*mid+b*top)
        p+=tangent*(rise+.43*sin(pi*b))
        if side<0: p[0]+=2.7*t**3*sin(pi*u)
        row.append(p)
    rows.append(row)
if detail:
    # Cross sections from the sole seat through the diagonal facet to the cuff.
    # Each row stores three points on the quarter, followed by the rear height.
    profile=np.array([
        [0,39,-64,9.8,38.7,-36,13.7,32,0,21,21],
        [.12,42,-57,18,38,-32,20,33,0,25,26],
        [.32,42,-46,34,39,-25,30,34,2,35,38],
        [.5,39,-38,47,39,-20,40,35,4,46,48],
        [.68,35,-35,59,36,-19,52,34,6,55,59],
        [.84,31,-34,69,32,-20,65,32,5,62,70],
        [1,21,-36,78,26,-22,73,29,1,66,82]],float)
    rows=[]
    for u in np.linspace(0,1,41):
        x,y,z,h,k,l,m,n,o,r=cubic(profile,u)
        arc=np.array([[0,0,45+5*u-15*u*u,r],[.21,21,36-9*u*u,r-1],[.4,m,n,o],
                      [.68,h,k,l],[1,x,y,z]])
        row=[]
        for q in Q:
            t=abs(q)
            p=cubic(arc,t)
            p[0]+=1.6*sin(pi*u)*t**.5
            p[2]+=(arch(p[1])-.2-p[2])*max(0,1-u/.13)**2
            if u==0:
                w,_,c=shape(p[1])
                p[0]=min(p[0],w+c+np.interp(p[1],[-142,-66,-53,-36,-22,-10,0,18,45],[0,0,1.7,4.5,3.9,2,1,0,0]))
            if q<0: p[0]=-p[0]+2*t**5*(1-u)
            row.append(p)
        rows.append(row)
    base=np.array(rows)
    for j,q in enumerate(Q):
        t=abs(q)
        ridge=cubic(np.array([[0,.55],[.22,.69],[.35,.82],[.50,.755],[.68,.52],[.85,.245],[1,.03]]),t)[0]
        for i,b in enumerate(np.linspace(0,1,41)):
            u=2*b*ridge if b<.5 else ridge+(2*b-1)*(1-ridge)
            a=min(39,int(u*40))
            p=base[a,j]+(base[a+1,j]-base[a,j])*(u*40-a)
            p[0]+=np.sign(q)*min(1,t*3)*min(1,ridge*4)*2.2*(1-abs(b*2-1))
            rows[i][j]=p
        if t>=.32:
            px,py,pz=rows[20][j]
            dz=(10.4+(py+64)*.67-pz)*min(1,(t-.32)*8)
            for i in range(1,40):
                rows[i][j][2]+=dz*(1-abs(i-20)/20)
        for i in range(1,20):
            b=i/20
            chord=(1-b)*rows[0][j]+b*rows[20][j]
            rows[i][j]+=(chord-rows[i][j])*.72*np.clip((.51-t)*7,0,1)
if refined:
    # Construct two ruled faces sharing a single, deliberately sharp crest.
    crest=np.array([[-64,10],[-52,21],[-43,27.4],[-35,32.5],[-27,36.5],[-18,40.5],[-10,43.2],[-2,45.1],[8,47.4],[18,48.2],[30,47],[45,46]])
    for j,q in enumerate(Q):
        t=abs(q)
        a,b,c=[rows[i][j].copy() for i in (0,20,40)]
        b[2]=cubic(crest,b[1])[0]
        b[0]+=np.sign(q)*min(1,t*3)*min(1,(1-t)*6)*1.35
        for i in range(1,40):
            u=abs(i-20)/20
            p=(1-u)*b+u*(a if i<20 else c)
            p[0]+=np.sign(q)*min(1,t*3)*sin(pi*u)*(.95 if i<20 else 1)
            blend=1 if i<=20 else (1-u**2)**2*np.clip((1.015-t)*6,0,1)**min(1,u*6)
            rows[i][j]+=blend*(p-rows[i][j])
    # Fair the tangent along the crest without softening its cross section.
    for i in range(8,34):
        weight=max(0,1-abs(i-20)/13)
        line=np.array(rows[i])
        for _ in range(18):
            line[1:-1] += .35*(line[2:]+line[:-2]-2*line[1:-1])
        for j,q in enumerate(Q):
            rows[i][j]+=weight*np.clip((.85-abs(q))*6,0,1)*(line[j]-rows[i][j])
aft=np.array(rows)
counter=patch('Sabatons.Counter.L',aft,folds=[1,2,9,15,16],flip=True)
for f in counter.data.polygons:
    i,j=divmod(f.index,len(Q)-1)
    f.material_index=1 if i==1 or (i==15 and 1<=j<127)  else 2 if i==16 else 0
if detail:
    for f in counter.data.polygons:
        i,j=divmod(f.index,128)
        f.material_index=2 if i==39 else 0
    for e in counter.data.edges:
        i,j=divmod(min(e.vertices),129)
        e.use_edge_sharp=i in (20,39) and abs(e.vertices[1]-e.vertices[0])==1
for j in ((40,88) if refined else (31,97)):
    if detail:
        stud(aft[26,j],np.cross(aft[27,j]-aft[25,j],aft[26,j+1]-aft[26,j-1]),1.55)
        continue
    stud(aft[13,j],np.cross(aft[14,j]-aft[12,j],aft[13,j+1]-aft[13,j-1]),1.66)

def triangles(ob):
    m=ob.data
    m.calc_loop_triangles()
    faces=[tuple(t.vertices) for t in m.loop_triangles]
    assert min(t.area for t in m.loop_triangles)>0
    return BVHTree.FromPolygons([v.co for v in m.vertices],faces,all_triangles=True),faces
def verify():
    others={o.name:triangles(o)[0] for o in shin.objects}
    total=0
    for o in group.objects:
        b,t=triangles(o)
        total+=len(t)
        c=sum(1 for i,j in b.overlap(b) if not set(t[i])&set(t[j]))
        assert not c,(o.name,c)
        for name,tree in others.items():
            hits=b.overlap(tree)
            if hits:
                print('CHECK contact',o.name,name,sorted({divmod(i//2,128) for i,j in hits})[:60])
            assert not hits,(o.name,name,len(hits))
    print('CHECK count',total)
verify()
for name in ['Sole.L','Heel.L']:
    low=min(v.co.z for v in bpy.data.objects[name].data.vertices)
    print('CHECK ground',name,low)
    assert abs(low)<1e-7
for a,b in [('Sabatons.Instep.0','Sabatons.Instep.1'),('Sabatons.Instep.0','Sabatons.Vamp.L'),('Sabatons.Instep.1','Sabatons.Vamp.L'),('Sabatons.Instep.0','Sabatons.Counter.L'),('Sabatons.Instep.1','Sabatons.Counter.L')]:
    one,idx=triangles(group.objects[a])
    hits=one.overlap(triangles(group.objects[b])[0])
    if hits:
        print('CHECK overlap',a,b,[(int(k),min(v),max(v)) for k in range(41) if (v:=[j//2%128 for i,j in hits if j//256==k])])
    assert not hits,(a,b,len(hits))

# Restrict the satin finish to the new boot.
mats[0]=mats[0].copy()
mats[0].name='Boot | satin steel'
for ob in group.objects:
    ob.data.materials[0]=mats[0]
mat=mats[0].node_tree.nodes.get('Principled BSDF')
mat.inputs['Base Color'].default_value=(.156,.121,.106,1)
mat.inputs['Roughness'].default_value=.42
nodes=mats[0].node_tree.nodes
links=mats[0].node_tree.links
grain=nodes.new('ShaderNodeTexNoise')
grain.inputs['Scale'].default_value=185
grain.inputs['Detail'].default_value=2
grain.location=(-540,-280)
bump=nodes.new('ShaderNodeBump')
bump.location=(-250,-280)
bump.inputs['Strength'].default_value=.11
bump.inputs['Distance'].default_value=.000055
links.new(grain.outputs['Fac'],bump.inputs['Height'])
links.new(bump.outputs['Normal'],mat.inputs['Normal'])
for o in scene.objects:
    if o.type=='LIGHT':
        o.location.z-=.15
        o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler()
scene.render.resolution_x=850
scene.render.resolution_y=700
cam=cams['Oblique']
target.z-=.008
target.y+=.0035
cam.location=target+Vector((.82,-.57,.174))
if detail:
    cam.location=target+Vector((.87,-.50,.19))
cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler()
cam.data.ortho_scale=.232
scene.camera=cam

page="""<!doctype html><html lang="zh"><meta charset="utf-8"><title>Hero1 · 左靴甲</title>
<style>
body{margin:auto;max-width:1500px;padding:25px;background:#1b1d21;color:#eee;font:16px/1.6 system-ui}
header{color:#dbb681;letter-spacing:3px}h1{font-size:26px;font-weight:500;margin:6px 0}
p{color:#c3c9ce}section{display:grid;grid-template-columns:repeat(2,1fr);gap:2px;margin:20px auto}
figure{margin:0;background:#fbf9fa}figcaption{background:#30353a;color:#ffedd6;padding:10px 16px}
img{width:100%;display:block}#Full,#Views{grid-template-columns:repeat(3,1fr)}
</style><header>ASHEN PILGRIM　 /　 HERO 1　 /　 LEFT</header>
<h1>左靴甲 · 无翼版</h1><p>左图为确认的概念图，右图为 Blender 正交渲染。相机角度按概念图估计，点击图片可查原尺寸。</p>"""
def section(name,photos):
    global page
    page+=f'<section id="{name}">'
    for label,path in photos:
        page+=f'<figure><figcaption>{label}</figcaption><a href="{path}.png"><img src="{path}.png"></a></figure>'
    page+='</section>'
if detail:
    page=page.replace('左图为确认的概念图，右图为 Blender 正交渲染。','左图为原画，右图为新版 Blender 正交渲染。')
elif shallow:
    page=page.replace('左图为确认的概念图，右图为 Blender 正交渲染。','前两组为修改前后对比，第三组为概念图与新版模型。')
    for key,view in [('Delta','Front'),('Angle','Oblique')]:
        section(key,[('修改前','../hero1_boot_v2/Study-'+view),('收浅后','Study-'+view)])
section('Pair',[('参考概念图','Concept'),('左靴甲　 /　 Blender','Study-Oblique')])
section('Views',[('正面','Study-Front'),('外侧','Study-Left'),('背面','Study-Back')])
section('Full',[('正面','Full-Front'),('左前方','Full-Oblique'),('外侧','Full-Left')])
(out/'review.html').write_text(page,encoding='utf8')

for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            reg=area.spaces.active.region_3d
            reg.view_location=target
            reg.view_distance=.29
            reg.view_rotation=cams['Oblique'].rotation_euler.to_quaternion()
            reg.view_perspective='ORTHO'
scene.cycles.samples=28
scene.render.resolution_x=1360
scene.render.resolution_y=1120
if '--draft' in sys.argv:
    scene.cycles.samples=6
    render('Study',['Oblique','Left'])
    sys.exit(0)
bpy.ops.wm.save_as_mainfile(filepath=str(out/f'Hero1-Boot-L-{version}.blend'),compress=True)
render('Study')

cam.location=target+Vector((1,-1,.06))
cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler()
target.z+=.008
new_target=Vector((.125,-.026,.22))
for c in cams.values():
    c.location+=new_target-target
    c.data.ortho_scale=.48
for o in scene.objects:
    if o.type=='LIGHT':
        o.location.z+=.15
        o.rotation_euler=(new_target-o.location).to_track_quat('-Z','Y').to_euler()
scene.render.resolution_x=640
scene.render.resolution_y=1320
scene.cycles.samples=14
render('Full',['Front','Oblique','Left'])
