"""Run from repo root using Blender -b -P tools/hero1_shoulders.py."""
from pathlib import Path
from math import pi,sin,cos
import sys
import bpy
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

root=Path(__file__).resolve().parents[1]
revision=int(sys.argv[sys.argv.index('--wing')+1]) if '--wing' in sys.argv else 11
assert revision in range(11,25)
if revision>=17 and (root/'production/models/hero1/parts/shoulder_r/history'/f'v{revision}'/'version.json').exists():
    raise FileExistsError(f'Already recorded v{revision}')
out=root/f'production/.local/hero1/build/hero1_shoulders_v{revision}'
out.mkdir(parents=True,exist_ok=True)
from_source='--from-source' in sys.argv
sys.path.insert(0, str(root / "tools"))
from hero1_source import open_armor
scene = open_armor(root, 'shoulders', keep_studio=from_source)
ref,knee,shin,boot=[bpy.data.collections[k] for k in ('01 | GLB','02 | Left knee','04 | Greave.L','05 | Boot.L')]
thigh=bpy.data.collections['06 | Cuisse.L']
fauld=bpy.data.collections['07 | Fauld']
proxy=bpy.data.collections['08 | Fit preview.R']
chest=bpy.data.collections['09 | Cuirass']
group=bpy.data.collections.new('10 | Pauldrons')
scene.collection.children.link(group)
mats=[bpy.data.materials[k] for k in ('Smoked steel','Satin border','Recess','Edge glint')]

mats[0]=bpy.data.materials['Cuirass | brushed steel']
def mesh(name,verts,faces,colors,sharp=()):
    m=bpy.data.meshes.new(name)
    m.from_pydata((np.asarray(verts)*.001).tolist(),[],faces)
    assert not m.validate()
    m.update()
    ob=bpy.data.objects.new(name,m)
    group.objects.link(ob)
    for mat in mats:
        m.materials.append(mat)
    for f,i in zip(m.polygons,colors):
        f.material_index=i
        f.use_smooth=True
    edges={tuple(sorted(e)) for e in sharp}
    for e in m.edges:
        e.use_edge_sharp=tuple(sorted(e.vertices)) in edges
    return ob

def cubic(tab,t):
    x=tab[:,0]
    m=np.gradient(tab[:,1:],x,axis=0)
    i=np.clip(np.searchsorted(x,t)-1,0,len(x)-2)
    h=x[i+1]-x[i]
    f=(t-x[i])/h
    return (tab[i,1:]*(1+2*f)*(1-f)**2+tab[i+1,1:]*(3-2*f)*f*f+
            h*f*(1-f)*((1-f)*m[i]-f*m[i+1]))


def unit(a):
    return a/np.linalg.norm(a)
def tree(o,mat=Matrix.Identity(4)):
    m=o.data
    m.calc_loop_triangles()
    ids=[tuple(t.vertices) for t in m.loop_triangles]
    return BVHTree.FromPolygons([mat@v.co for v in m.vertices],ids,all_triangles=True),ids

plates=[]
def stud(name,p,n,r=1.34):
    x=unit(np.cross(n,[0,0,1]))
    y=np.cross(n,x)
    verts=[p+r*(z*n+d*(cos(a)*x+sin(a)*y)) for d,z in
        [(1,-.32),(1,.08),(.8,.4),(.4,.62),(.12,.68)] for a in np.arange(16)*pi/8]
    faces=[(i*16+j,i*16+(j+1)%16,(i+1)*16+(j+1)%16,(i+1)*16+j) for i in range(4) for j in range(16)]
    mesh(name,verts,faces+[tuple(range(64,80))],[2]*16+[1]*16+[3]*16+[1]*17)



# Horizontal rows run from the front lip over the crown to the back lip.
# Columns in each station go from the chest seam to the arm.
def loft(net,side,nu=56,nv=100):
    u=np.linspace(0,1,nu+1)
    v=np.linspace(-1,1,nv+1)
    table=np.array(net,float)
    rows=np.array([cubic(table,t).reshape(-1,3) for t in u])
    data=np.column_stack((np.linspace(-1,1,rows.shape[1]),rows.transpose(1,0,2).reshape(rows.shape[1],-1)))
    g=np.array([cubic(data,t).reshape(-1,3) for t in v])
    g[:,:,0]*=side
    return g

def norm(a):
    return a/np.linalg.norm(a,axis=-1,keepdims=True)

def armor(name,g,side,trim=7,thickness=2.35,spine=False):
    r,m=g.shape[:2]
    n=norm(np.cross(np.gradient(g,axis=1),np.gradient(g,axis=0))*side)
    def distances(axis):
        arc=np.cumsum(np.linalg.norm(np.gradient(g,axis=axis),axis=2),axis=axis)
        return arc-arc.take([0],axis=axis),arc.take([-1],axis=axis)-arc
    a,b=distances(0)
    c,d=distances(1)
    dist=np.minimum.reduce([a,b,c,d])
    if name=='Pauldron.R':
        for corner in (n[:10,-10:],n[::-1][:10,-10:]):
            corner[0,-1]=unit(corner[1,-1]+corner[0,-2])
            for _ in range(12):
                padded=np.pad(corner,((1,0),(0,1),(0,0)),mode='edge')
                corner[:-1,1:]=norm(padded[:-2,1:-1]+padded[2:,1:-1]+padded[1:-1,:-2]+padded[1:-1,2:])
        rim=np.vstack((g[0,32:-1],g[:,-1],g[-1,-2:31:-1]))
        patch=g[:,38:]
        for p,q in zip(rim,rim[1:]):
            edge=q-p
            t=np.clip((patch-p)@edge/(edge@edge),0,1)
            gap=np.linalg.norm(patch-p-t[:,:,None]*edge,axis=2)
            np.minimum(dist[:,38:],gap,out=dist[:,38:])
    h=np.interp(dist,[0,1.15,trim-1,trim,trim+.75,trim+1.6],[.1,1.4,1.4,.3,-.32,0])
    if spine: h+=np.maximum(0,1-abs(np.arange(r)[:,None]-r//2)/2)*.98
    outer=g+n*h[:,:,None]
    inner=g-n*thickness
    k=r*m
    verts=np.vstack([outer.reshape(-1,3),inner.reshape(-1,3)])
    verts=list(verts)
    field=dist.ravel()-trim
    field[np.abs(field)<.025]=.025
    intersections={}
    fs=[]
    ids=[]
    sharp=[]
    for i in range(r-1):
        for j in range(m-1):
            p=i*m+j
            f=(p,p+1,p+1+m,p+m)
            fs.append(tuple(x+k for x in reversed(f)))
            ids.append(2)
            # Split boundary quads at the physical trim width for a continuous edge.
            parts=[[],[]]
            for p0,p1 in zip(f,f[1:]+f[:1]):
                parts[int(field[p0]>0)].append(p0)
                if field[p0]*field[p1]<0:
                    key=tuple(sorted((p0,p1)))
                    if key not in intersections:
                        t=field[p0]/(field[p0]-field[p1])
                        intersections[key]=len(verts)
                        verts.append(verts[p0]*(1-t)+verts[p1]*t)
                    for part in parts: part.append(intersections[key])
            for col,part in enumerate(parts):
                if len(part)>2:
                    fs.append(tuple(part))
                    ids.append(1 if col==0 or (spine and i in [r//2-1,r//2]) else 0)
            if spine and i==r//2: sharp.append((p,p+1))
    loop=list(range(m))+list(range(2*m-1,k,m))+list(range(k-2,k-m-1,-1))+list(range(k-2*m,0,-m))
    for p,q in zip(loop,loop[1:]+loop[:1]):
        fs.append((q,p,p+k,q+k))
        ids.append(1)
        sharp.extend([(p,q),(p+k,q+k)])
    if side<0: fs=[tuple(reversed(f)) for f in fs]
    ob=mesh(name,verts,fs,ids,sharp)
    plates.append(ob)
    return outer,n

left=[
[0, 102,-73,923, 104,-39,958, 112,12,977, 105,61,957, 99,87,921],
[.17, 119,-74,909, 121,-44,948, 132,12,963, 122,65,948, 117,89,910],
[.44, 128,-74,902, 151,-53,937, 167,12,962, 150,71,938, 131,88,898],
[.62, 133,-73,897, 167,-50,932, 198,12,983, 169,70,925, 135,87,894],
[.80, 136,-72,892, 183,-49,910, 192,12,923, 182,71,914, 138,86,890],
[1, 139,-70,885, 189,-52,883, 220,12,868, 190,70,883, 141,85,885]]
right=[
[0, 76,-87,924, 95,-48,965, 104,6,982, 93,61,967, 77,94,922],
# Hold the shoulder dome up between the two leaves. The forward quarter
# carries the broad face of the main wing before it turns up to the tip.
[.19, 86,-89,919, 121,-58,967, 137,10,992, 119,74,973, 89,98,912],
[.40, 104,-89,922, 148,-51,974, 180,23,1010, 151,84,986, 107,102,918],
[.60, 132,-87,933, 188,-38,987, 244,70,1081, 180,82,992, 135,102,925],
# Keep the front hem advancing outward as it turns around the arm.
[.8, 177,-77,926, 206,-43,956, 235,36,1001, 206,80,961, 191,91,912],
[1, 198,-61,916, 214,-32,908, 232,22,898, 228,54,892, 227,72,888]]
L=loft(left,1)
R=loft(right,-1)
# Carry a crisp longitudinal ridge into the point of the smaller pauldron.
for j in range(L.shape[1]):
    u=j/(L.shape[1]-1)
    f=np.linspace(-1,1,len(L))
    L[:,j,2]-=5*sin(pi*u)**2*(abs(f)*(1-abs(f))**2)*4
# Fair the shoulder dome, preserving the hem and the central ridge.
for grid in (L,R):
    for _ in range(20):
        grid[1:-1,1:-1]+=.175*(grid[2:,1:-1]+grid[:-2,1:-1]+grid[1:-1,2:]+grid[1:-1,:-2]-4*grid[1:-1,1:-1])
# The large wing has a diagonal fold, most visible from above.
for i in range(1,51):
    f=i/50
    for j in range(1,56):
        amp=sin(pi*f)**1.3*max(0,1-abs(j/56-(.6+.06*sin(pi*f)))/.22)
        R[i,j]+=[-5*amp,-8*amp,6*amp]
# The smaller cap breaks to a point along the arm centreline.
for i in range(101):
    t=abs(i-50)/50
    for j in range(57):
        u=j/56
        L[i,j,0]+=min(1,u*1.8)*(5*np.exp(-t*15)-5*sin(pi*t)**1.3)
        L[i,j,2]-=7*abs(sin(pi*t))*np.exp(-((u-.77)/.13)**2)
        L[i,j,2]+=7*np.exp(-t*15)*sin(pi*u)**2
        R[i,j,1]-=8*np.exp(-((R[i,j,2]-960)/59)**2)*np.clip((-R[i,j,0]-135)/65,0,1)
# The GLB and V5 front both narrow to 216–217 mm from centre near Z=945.
z=R[:,:,2]
taper=14*np.exp(-((z-943)/40)**2)
R[:,:,0]+=taper*np.clip((-R[:,:,0]-165)/60,0,1)
# Keep most of the outward and aft bow below the tip (mm).
rise=np.clip((R[:,:,2]-984)/100,0,1)
bow=np.sin(pi*rise)**2*(1.28-rise)
R[:,:,0]-=4*bow
R[:,:,1]+=15*bow
# Sweep the high front face back so the inner leaf remains clear in profile.
front=np.clip((67-R[:,:,1])/60,0,1)
R[:,:,1]+=14*bow*front
u=np.linspace(0,1,R.shape[1])[None,:]
v=np.linspace(0,1,R.shape[0])[:,None]
peak=np.exp(-((v-.5)/.145)**2)
R[:,:,2]+=peak*(4*np.exp(-((u-.31)/.12)**2)-9*np.exp(-((u-.501)/.096)**2))
R[:,:,0]+=peak*2.6*np.exp(-((u-.59)/.094)**2)
R[:,:,1]-=6*bow*np.clip((v-.5)*9,0,1)
rear=np.clip((v-.77)/.23,0,1)**2
R[:,:,2]-=rear*5.2*np.exp(-abs(u-.196)*26)
R[:,:,2]+=rear*4*np.exp(-((u-.835)/.14)**2)

seat_right=R[:,0].copy()
# Both crests share the shoulder grid. Each station runs from the collar
# across the forward crest and the saddle into the swept main wing.
wing=np.array([
    [0,  72,-104,922, 83,-112,911, 100,-106,921, 114,-100,929, 128,-96,933],
    [10, 72,-99,952, 84,-104,952, 100,-102,948, 115,-98,944, 130,-92,942],
    [20, 78,-81,983, 89,-87,981, 103,-92,976, 116,-93,966, 131,-85,957],
    [30, 95,-54,1004, 104,-61,1002, 113,-70,997, 122,-75,988, 135,-69,979],
    [39, 120,-22,1020, 127,-30,1019, 133,-41,1014, 139,-48,1006, 146,-41,996],
    [46, 145,3,1030, 149,-1,1026, 152,-9,1020, 155,-17,1014, 158,-17,1008],
    [49, 154,10,1034, 156,10,1029, 158,10,1021, 160,10,1014, 163,10,1009],
    [53, 146,18,1028, 150,21,1024, 154,23,1018, 158,25,1013, 162,27,1008],
    [60, 118,34,1012, 124,38,1011, 132,43,1009, 143,47,1005, 154,52,1003],
    [70, 94,54,984, 103,61,985, 114,65,985, 126,70,986, 140,71,989],
    [80, 89,70,960, 96,74,960, 105,77,962, 116,82,964, 128,86,969]
],float)
for i in range(81):
    profile=cubic(wing,i).reshape(5,3)
    profile[:,0]*=-1
    controls=np.vstack((profile,R[i,[27,31]]))
    controls[5:,0]=np.minimum(controls[5:,0],profile[-1,0]-np.array([12,22]))
    controls[5:,2]=np.maximum(controls[5:,2],profile[-1,2]-1)
    section=np.column_stack(([0,5,10,15,20,27,31],controls))
    R[i,:32]=[cubic(section,j) for j in range(32)]
    if i<17:
        R[i,32:41]=np.linspace(R[i,31],R[i,41],11)[1:-1]
for _ in range(10):
    patch=R[:85,:40]
    patch[1:-1,1:-1]+=.16*(patch[2:,1:-1]+patch[:-2,1:-1]+patch[1:-1,2:]+patch[1:-1,:-2]-4*patch[1:-1,1:-1])

# The rear sweep runs through the upper tip, a narrow waist and the flared hem.
side=np.array([
    [0,0,0], [25,0,0], [32,1,-3], [39,5,-5], [44,6,-4],
    [48,4,2], [50,3,5.8], [52,2,3.5], [56,1,0], [62,4,0],
    [69,8,0], [76,5,0], [83,-1,0], [90,-6,0], [96,-5,0], [100,-4,0]
],float)
profile=np.array([cubic(side,i) for i in range(101)])
R[:,:,1]+=profile[:,0,None]*np.exp(-((u-.58)/.32)**4)
R[:,:,2]+=profile[:,1,None]*np.exp(-((u-.61)/.105)**2)
R[:,:,1]+=16*np.exp(-((v-.81)/.15)**2)*np.clip((u-.64)/.32,0,1)**2
R[:,:,1]-=14*np.exp(-((v-.48)/.165)**2-((u-.075)/.22)**2)
# Fair the entire outer hem as one curve, including both grid corners.
rim=np.array([
    [0,-152.5,-87.2,931.5], [12,-179,-80,926], [23,-195,-66,920],
    [44,-211,-39,914], [68,-228,4,904], [84,-237,34,896],
    [99,-245,65,886], [111,-250,90,877], [123,-236,101,884],
    [130,-212,101,901], [138,-171,98,920], [146,-133,98,925.3]
],float)
hem=np.array([cubic(rim,i) for i in range(147)])
for _ in range(14):
    hem[1:-1]+=.22*(hem[:-2]+hem[2:]-2*hem[1:-1])
R[0,33:-1],R[:,-1],R[-1,-2:32:-1]=hem[:23],hem[23:-23],hem[-23:]
for _ in range(44):
    patch=R[:,38:]
    patch[1:-1,1:-1]+=.19*(patch[2:,1:-1]+patch[:-2,1:-1]+patch[1:-1,2:]+patch[1:-1,:-2]-4*patch[1:-1,1:-1])
# An unbroken return from the wing tip to the back corner, just inside the rim.
back=np.clip((R[:,:,1]-28)/49,0,1)
back=back**2*(3-2*back)
waist=np.clip((R[:,:,2]-891)/66,0,1)
R[:,:,1]-=back*(1+10*np.clip((-R[:,:,0]-104)/36,0,1))*waist**2*(3-2*waist)*np.exp(-((R[:,:,2]-946)/39)**2)
R[:,:,2]+=3.5*np.exp(-((R[:,:,1]+55)/40)**2-((R[:,:,2]-915)/29)**2)*np.clip((u-.48)/.4,0,1)
z=R[:,:,2]
flare=np.clip((-R[:,:,0]-172)/55,0,1)
flare=flare**2*(3-2*flare)
R[:,:,0]-=flare*(11*np.exp(-((z-1029)/43)**2)+4*np.exp(-((z-905)/23)**2))
R[:,:,1]+=flare*7*np.exp(-((z-1020)/47)**2)
R[:,:,0]+=np.exp(-(u/.24)**2)*(12*np.exp(-((v-.732)/.143)**2)+5*np.exp(-((v-.87)/.09)**2))
if revision>=17:
    weight=.18*np.sin(pi*u)**2*np.sin(pi*v)**2*(1-np.exp(-((v-.5)/.11)**2))
    for iteration in range(40):
        R[1:-1,1:-1]+=weight[1:-1,1:-1,None]*(R[2:,1:-1]+R[:-2,1:-1]+R[1:-1,2:]+R[1:-1,:-2]-4*R[1:-1,1:-1])
lcap=armor('Pauldron.L',L,1,7,2.1,True)
rcap=armor('Pauldron.R',R,-1,7)

# Each side has its own front-to-back hem, roll and overlap.
arms=bpy.data.collections.new('11 | Upper arms')
scene.collection.children.link(arms)
def arm_part(ob):
    arms.objects.link(ob)
    group.objects.unlink(ob)

sections={
'L':[
[(127,-51,931),(150,-35,934),(166,12,932),(148,54,930),(127,69,923)],
[(148,-53,853),(185,-39,852),(217,12,837),(185,61,852),(148,75,853)],
[(145,-45,879),(165,-32,878),(180,12,882),(165,55,878),(145,64,879)],
[(164,-42,816),(198,-31,813),(219,12,804),(198,53,813),(164,62,816)]],
'R':[
[(115,-79,932),(169,-62,938),(197,10,936),(169,65,931),(94,86,930)],
[(133,-81,889),(192,-67,878),(225,9,855),(219,56,849),(122,91,891)],
[(135,-57,909),(162,-39,908),(181,8,902),(163,55,897),(137,69,892)],
[(159,-54,821),(204,-38,814),(225,13,809),(216,60,795),(163,75,816)]]}
lames={}
for label,sign in [('L',1),('R',-1)]:
    for layer in range(2):
        a,b=np.array(sections[label][2*layer:2*layer+2],float)
        mid=(a+b)*.5
        mid[:,0]+=[0,4,3,4,0]
        mid[:,1]+=[-1,-3,0,4,1]
        grid=loft([[0,*a.flatten()],[.52,*mid.flatten()],[1,*b.flatten()]],sign,48,88)
        if sign==1:
            t=abs(np.linspace(-1,1,89))[:,None]
            grid[:,:,2]+=5*(1-t)*(1-np.exp(-14*t))
            grid[:,:,0]+=2*np.exp(-20*t)
        lames[label,layer]=armor(f'{label}.Lame.{layer}',grid,sign,6.4,2)
        arm_part(plates[-1])

# Seat the raised rims on the existing shoulder deck without moving the chest.
bases=[tree(o)[0] for o in chest.objects if '.Shell' in o.name or '.Gorget.' in o.name]
def nearest(p):
    return min((tr.find_nearest(Vector(p*.001)) for tr in bases),key=lambda hit:hit[3])
for name,(outer,n),sign in [('L',lcap,1),('R',rcap,-1)]:
    edge=outer[:,0]-n[:,0]*4
    if sign<0:
        for _ in range(6):
            edge[1:-1]+=.2*(edge[:-2]+edge[2:]-2*edge[1:-1])
    pts=[]
    for p in (seat_right if sign<0 else edge):
        q,_,_,d=nearest(p)
        pts.append(p+(np.array(q)*1000-p)*max(0,1-2.6/(1000*d)))
    pts=np.array(pts)
    for _ in range(15):
        pts[1:-1]+=.24*(pts[:-2]+pts[2:]-2*pts[1:-1])
    # Ruled return with a recessed lip that traces the inside of the crest.
    if sign<0 and revision>=14:
        span=np.linspace(-1,1,101)
        reach=(.28+.51*np.exp(-(span/.41)**4))[:,None]
        panel=np.array([edge+f*reach*(pts-edge) for f in np.linspace(0,1,17)])
        faces=[(index,index+101,index+102,index+1) for row in range(16)
               for index in range(101*row,101*row+100)]
        plates.append(mesh('R.Inner.Wing',panel.reshape(-1,3),faces,
                           [1 if row in (0,1,14,15) else 2 if row==2 else 0 for row in range(16) for column in range(100)]))
        edge=edge+(reach+.005)*(pts-edge)
    verts=np.array([(1-f)*edge+f*pts+[sign*1.6*sin(pi*f),0,0] for f in np.linspace(0,1,10)])
    faces=[(i*101+j,i*101+j+1,i*101+j+102,i*101+j+101) for i in range(9) for j in range(100)]
    if sign<0: faces=[tuple(reversed(f)) for f in faces]
    plates.append(mesh(name+'.Mantle.Return',verts.reshape(-1,3),faces,[1 if i//100==0 else 0 if i//100<8 else 2 for i in range(len(faces))]))
    print('CHECK seat',name,max(nearest(p)[3]*1000 for p in pts))
    # Visible arming doublet behind the open arm lames.

    zstations=[(795,181,21,30),(831,163,22,34),(860,148,25,37),(895,140,40,48),(922,133,30,36),(938,130,18,24)]
    lining=[(sign*(x+w*sin(a)),9-h*cos(a),z+sin(a)*w*.44) for z,x,w,h in zstations for a in np.arange(72)*pi/36]
    faces=[(72*i+j,72*i+(j+1)%72,72*i+72+(j+1)%72,72*i+72+j) for i in range(5) for j in range(72)]
    if sign<0: faces=[tuple(reversed(f)) for f in faces]
    faces.append(tuple(reversed(range(72))))
    ob=mesh(name+'.Arm.Padding',lining,faces,[2]*len(faces))
    ob.data.materials[2]=bpy.data.materials['Cuisse | dark lining']
    arm_part(ob)
    # Slanted steel bands visible on the inside of the bicep.
    for layer in range(2):
        profile=[(0,0),(1,1.1),(3,1.1),(4,0),(25,-1),(26,0),(28,0),(29,-1),(29,-3),(0,-2)]
        verts=[]
        for t,bead in profile:
            d=layer*30+t
            x,z=148+.51*d,860-d
            w,h=29-.085*d+bead,41-.11*d+bead
            for a in np.arange(80)*pi/40:
                verts.append((sign*(x+w*sin(a)),9-h*cos(a),z+sin(a)*w*.56))
        faces=[(80*i+j,80*((i+1)%10)+j,80*((i+1)%10)+(j+1)%80,80*i+(j+1)%80) for i in range(10) for j in range(80)]
        if sign<0: faces=[tuple(reversed(f)) for f in faces]
        ob=mesh(name+'.Arm.Band',verts,faces,[m for m in (1,1,2,0,2,1,1,2,2,2) for j in range(80)])
        arm_part(ob)
        plates.append(ob)

def sample(cap,u,v):
    g,n=cap
    y,x=np.clip([v*(g.shape[0]-1),u*(g.shape[1]-1)],0,np.array(g.shape[:2])-.00001-1)
    i,j=int(y),int(x)
    def bilerp(arr):
        return sum(arr[i+a,j+b]*(1-abs(i+a-y))*(1-abs(j+b-x)) for a in (0,1) for b in (0,1))
    return bilerp(g),unit(bilerp(n))

def trace(name,cap,controls,w,h=.55,fade=True):
    if revision>=22 and name in ('R.Inner.Crest','R.Crown.Ray','R.ReturnRay','R.SweptFillet'):
        return
    controls=np.array(controls)
    data=[sample(cap,*cubic(controls,t)) for t in np.linspace(0,1,90)]
    if revision>=16 and cap is rcap:
        path=np.array([point for point,normal in data])
        for iteration in range(44):
            path[1:-1]+=.24*(path[:-2]+path[2:]-2*path[1:-1])
        surface=cap[0]
        for index,point in enumerate(path):
            row,column=np.unravel_index(np.argmin(np.linalg.norm(surface-point,axis=2)),surface.shape[:2])
            coords=np.array([column/56,row/100])
            for iteration in range(5):
                position,normal=sample(cap,*coords)
                delta=np.array([.0001,0])
                basis=np.array([sample(cap,*(coords+step))[0]-sample(cap,*(coords-step))[0]
                                for step in (delta,delta[::-1])])/.0002
                coords=np.clip(coords+np.linalg.lstsq(basis.T,point-position,rcond=None)[0],0,1)
            data[index]=sample(cap,*coords)
    verts=[]
    if revision>=20 and cap is rcap:
        strength=1.55 if name in ('R.Wing.Ridge','R.SweptFillet','R.Foreleaf.Ridge') else 1.23
        w*=strength
        h*=strength
    for i,((p,n),tan) in enumerate(zip(data,np.gradient(np.array([v[0] for v in data]),axis=0))):
        f=i/89
        k=.14+.86*sin(f*pi)**.6 if fade else 1
        across=unit(np.cross(tan,n))
        for x,z in [(-.55,-.24),(-.44,.48),(0,1),(.44,.48),(.55,-.24)]:
            verts.append(p+across*x*k*w+n*(z*h*k+.045))
    fs=[(i,i+1,i+6,i+5) for m in range(89) for i in range(m*5,m*5+4)]
    colors=[1,1,1,1] if revision>=20 and cap is rcap and w>3 else [2,1,1,2]
    mesh(name,verts,fs,colors*89)

# Front rays converge on a gilt half-disc. The two long lines follow the wing sweep.
for u,v in [(.485,.35),(.397,.385)]:
    trace('R.Sunray',rcap,[(0,.406,.048),(.48,.407+.36*(u-.397),.206),(1,u,v)],1.05,.36)
trace('R.Wing.Ridge',rcap,[(0,.423,.055),(.2,.501,.166),(.38,.545,.251),(.6,.59,.332),
      (.78,.621,.392),(.91,.621,.452),(1,.608,.503)],6.2,1.95,False)
trace('R.Wing.Ray',rcap,[(0,.43,.046),(.18,.597,.123),(.34,.699,.183),(.54,.758,.284),
      (.71,.779,.39),(.84,.746,.455),(.93,.703,.487),(1,.648,.508)],3.25,1.06,False)
trace('R.Sunray',rcap,[(0,.43,.043),(.24,.578,.156),(.56,.681,.291),(.83,.694,.398),(1,.662,.463)],1.1,.38)
trace('R.Sunray',rcap,[(0,.435,.04),(.105,.682,.092),(.19,.806,.18),(.29,.874,.33),
      (.4,.898,.47),(.5,.881,.605),(.61,.837,.731),(.69,.775,.814),
      (.8,.641,.89),(.91,.433,.938),(1,.205,.97)],2.05,.74,False)
trace('R.Sunray',rcap,[(0,.449,.037),(.29,.759,.067),(.5,.889,.189),(.75,.955,.44),(1,.974,.757)],1.28,.45)
for u,v in [(.06,.107),(.073,.178),(.094,.263),(.136,.343),(.201,.385)]:
    trace('R.Fan',rcap,[(0,.36,.048),(.46,(u+.318)*.5,.48*v),(1,u,v)],1.46,.5)
trace('R.Foreleaf.Ridge',rcap,[(0,.368,.049),(.27,.325,.17),(.52,.276,.285),(.79,.187,.41),(1,.042,.489)],5.25,1.52,False)
trace('R.SweptFillet',rcap,[(0,.203,.97),(.15,.252,.901),(.35,.368,.82),(.55,.497,.754),
      (.74,.568,.674),(.9,.617,.582),(1,.615,.507)],6.3,1.85,False)
trace('R.ReturnRay',rcap,[(0,.209,.969),(.24,.386,.89),(.46,.56,.831),(.66,.692,.747),
      (.82,.732,.657),(.94,.697,.564),(1,.65,.51)],3.1,1.05,False)
trace('R.ReturnRay',rcap,[(0,.213,.972),(.47,.574,.952),(.8,.811,.941),(1,.939,.906)],1.14,.42)
if revision==15:
    trace('R.Inner.Crest',rcap,[(0,.045,.505),(.25,.087,.59),(.54,.131,.72),
          (.8,.158,.85),(1,.192,.967)],4.8,1.4,False)
    trace('R.Crown.Ray',rcap,[(0,.207,.961),(.3,.241,.784),(.61,.348,.64),
          (.84,.5,.55),(1,.594,.502)],1.7,.56)
    trace('R.Crown.Flute',rcap,[(0,.408,.07),(.25,.456,.277),(.53,.452,.397),
          (.77,.524,.453),(1,.594,.492)],1.25,.42)
    trace('R.Rim.Flute',rcap,[(0,.435,.048),(.26,.748,.128),(.54,.832,.266),
          (.8,.858,.433),(1,.844,.582)],1.35,.46)
if revision>=16:
    trace('R.Inner.Crest',rcap,[(0,.047,.501),(.26,.055,.60),(.5,.101,.706),
          (.72,.163,.82),(1,.206,.966)],4.1,1.3,False)
    trace('R.Crown.Ray',rcap,[(0,.218,.94),(.28,.297,.763),(.61,.397,.618),
          (.84,.509,.548),(1,.594,.502)],1.25,.46)
    trace('R.Crown.Flute',rcap,[(0,.404,.08),(.28,.446,.254),(.53,.45,.361),
          (.77,.519,.438),(1,.594,.492)],1.1,.38)
    trace('R.Rim.Flute',rcap,[(0,.435,.048),(.26,.743,.128),(.54,.83,.266),
          (.8,.829,.41),(1,.76,.494)],1.25,.45)
trace('L.Crest',lcap,[(0,.01,.5),(.47,.38,.5),(.69,.62,.5),(1,.98,.5)],3.2,.8,False)
for v in (.24,.76):
    trace('L.Scroll',lcap,[(0,.03,v),(.48,.26,.5+(v-.5)*.83),(1,.61,.5+(v-.5)*.45)],1.05)
for v in (.035,.965):
    trace('L.Fold',lcap,[(0,.065,v),(.45,.36,.5+(v-.5)*.72),(.78,.55,.5+(v-.5)*.18),(1,.62,.5)],3.85,1.05)
for v in (.12,.26,.40,.6,.74,.88):
    p,n=sample(lcap,.925,v)
    stud('L.Pauldron.Pin',p,n,1.48)
for (label,layer),cap in lames.items():
    for v in ((.09,.26,.42,.58,.74,.91) if label=='L' else (.08,.21,.34,.47,.60,.73,.86,.94)):
        p,n=sample(cap,.875 if layer else .89,v)
        stud(label+'.Arm.Pin',p,n,1.48)
        arm_part(list(group.objects)[-1])
    if label=='L':
        trace('L.Arm.Keel',cap,[(0,.25,.5),(1,.89,.5)],1.8,.55,False)
        arm_part(list(group.objects)[-1])
    else:
        for v in (.12,.26,.4,.54,.68,.82):
            trace('R.Arm.Flute',cap,[(0,.21,v-.08),(.55,.65,v-.05),(1,.91,v)],1.08,.37)
            arm_part(list(group.objects)[-1])
# A domed semicircular clasp caps the junction of the two right plates.
centre=np.array([-133,-99,932])
verts=[]
for r,z in [(20,-10),(20,0),(19,1),(16,1),(15,0),(14,1),(10,3.4),(5,4.8),(.1,5.2)]:
    for a in np.linspace(0,pi,49):
        if revision>=21:
            verts.append(centre+[.937*r*cos(a)-.35*z,-.35*r*cos(a)-.937*z+.67*r*sin(a)-5,
                                 .91*r*sin(a)+.57*z+1.8])
        else:
            verts.append(centre+[.937*r*cos(a)-.35*z,-.35*r*cos(a)-.937*z+.24*r*sin(a),r*sin(a)])
faces=[(i*49+j,i*49+j+1,i*49+j+50,i*49+j+49) for i in range(8) for j in range(48)]
mesh('R.Sun.Dome',verts,[tuple(reversed(f)) for f in faces],[m for m in [1,3,1,2,3,1,1,1] for j in range(48)])

# Turn the flared rim back over the swept upper arm rather than extending the arm.
base=R-rcap[1]*2.37
edge=np.vstack([base[0,33:-1],base[:,-1],base[-1,-2:32:-1]])
count=len(edge)
top=tree(arms.objects['R.Lame.0'])[0]
foot=[]
for p in edge:
    q=top.find_nearest(Vector((p+[3,0,4])*.001))[0]
    foot.append(np.array(q)*1000)
foot=np.array(foot)
for _ in range(22):
    foot[1:-1]+=.23*(foot[2:]+foot[:-2]-2*foot[1:-1])
foot+=norm(edge-foot)*4.2
rows=np.array([edge*(1-t)+foot*t+[1.4*sin(pi*t),0,-1*sin(pi*t)] for t in np.linspace(0,1,20)])
fs=[(i,i+1,i+count+1,i+count) for j in range(19) for i in range(count*j,count*j+count-1)]
return_ob=mesh('R.Pauldron.Underturn',rows.reshape(-1,3),fs,[2 for i in range(len(fs))])
return_ob.data.materials[2]=bpy.data.materials['Cuisse | dark lining']
plates.append(return_ob)

if revision>=12:
    for piece in group.objects:
        if piece.name!='Pauldron.R' and not piece.name.startswith('R.'):
            continue
        points=np.array([vertex.co[:] for vertex in piece.data.vertices])*1000
        outward,depth,height=points.T.copy()
        outward=-outward
        influence=np.ones(len(points))
        if piece.name=='R.Mantle.Return':
            influence=np.repeat(np.linspace(1,0,10),101)
        if piece==return_ob:
            influence=np.repeat(np.linspace(1,0,20),count)
        if revision>=17:
            front_face=np.clip(-depth/55,0,1)
            front_face=front_face**2*(3-2*front_face)
            points[:,1]-=influence*front_face*21*np.exp(-((outward-182)/44)**2)
            points[:,0]-=influence*front_face*13*np.exp(-((outward-193)/45)**2-((height-950)/57)**2)
            points[:,1]+=influence*front_face*8*np.exp(-((outward-89)/26)**2)
            points[:,2]+=influence*11*np.exp(-((outward-86)/25)**2-((depth+105)/31)**2-((height-910)/27)**2)
            points[:,1]+=influence*np.exp(-((depth-90)/42)**2)*(
                10*np.exp(-((outward-137)/41)**2)-12*np.exp(-((outward-204)/34)**2)
                +10*np.exp(-((height-899)/35)**2-((outward-238)/32)**2))
            points[:,2]-=influence*7*np.exp(-((height-925)/30)**2-((outward-123)/40)**2-((depth-95)/33)**2)
            if revision>=18:
                outer_band=np.clip((outward-171)/61,0,1)
                outer_band=outer_band**2*(3-2*outer_band)
                aft=np.clip((depth-20)/55,0,1)
                aft=aft**2*(3-2*aft)
                points[:,1]+=influence*aft*(
                    outer_band*(18*np.exp(-((height-912)/37)**2)+6*np.exp(-((height-1007)/44)**2))
                    -10*np.exp(-((outward-133)/40)**2-((height-919)/49)**2))
                points[:,2]-=influence*7*np.exp(-((outward-246)/30)**2-((height-882)/34)**2)
                points[:,1]+=influence*front_face*9*np.exp(-((outward-196)/35)**2)
                points[:,0]+=influence*5*front_face*np.exp(-((outward-190)/42)**2)
            if revision>=21:
                arc=np.exp(-((depth+21)/49)**2-((outward-221)/41)**2)
                points[:,0]-=influence*arc*13
                points[:,1]+=influence*front_face*7*np.exp(-((outward-207)/30)**2)
                points[:,1]-=influence*aft*outer_band*12*np.exp(-((height-877)/28)**2)
                points[:,1]+=influence*aft*outer_band*7*np.exp(-((height-914)/27)**2)
                points[:,1]+=influence*9*np.exp(-((outward-238)/37)**2-((height-1031)/41)**2)
                points[:,2]-=influence*6*np.exp(-((outward-172)/27)**2-((height-1007)/27)**2)
            piece.data.vertices.foreach_set('co',(points*.001).astype('f').ravel())
            piece.data.update()
            continue
        rear_weight=np.clip((depth-30)/60,0,1)
        rear_weight=rear_weight**2*(3-2*rear_weight)
        points[:,1]+=influence*rear_weight*(9*np.exp(-((outward-124)/42)**2)
            -16*np.exp(-((outward-200)/34)**2)-10*np.exp(-((height-1027)/34)**2))
        points[:,2]-=influence*rear_weight*9*np.exp(-((outward-151)/52)**2-((height-925)/38)**2)
        if revision>=13:
            clearance=np.clip((outward-99)/92,0,1)
            waist_weight=np.exp(-((height-970)/32)**2)*clearance**2*(3-2*clearance)
            sweep=7*np.exp(-((outward-190)/34)**2)
            points[:,1]=depth+influence*rear_weight*(
                -waist_weight*(8+sweep)+6*np.exp(-((height-1020)/42)**2)
                -9*np.exp(-((outward-202)/35)**2)+11*np.exp(-((outward-249)/27)**2-((height-880)/24)**2))
            points[:,2]=height-influence*rear_weight*5*np.exp(-((height-924)/37)**2-((outward-121)/31)**2)
            points[:,1]+=influence*8*np.exp(-((outward-85)/36)**2-((depth+96)/40)**2)
            points[:,0]-=influence*9*np.exp(-((height-990)/40)**2-((outward-95)/35)**2-((depth-46)/45)**2)
        if revision>=14:
            points[:,0]+=influence*12*np.exp(-((height-985)/40)**2-((outward-95)/35)**2-((depth-46)/45)**2)
            points[:,1]+=influence*rear_weight*17*np.exp(-((outward-226)/37)**2-((height-914)/34)**2)
            points[:,1]+=influence*rear_weight*8*np.exp(-((outward-206)/50)**2-((height-985)/36)**2)
        if revision>=15:
            front_corner=np.exp(-((outward-86)/29)**2-((depth+105)/33)**2)
            points[:,2]+=influence*13*front_corner*np.exp(-((height-910)/23)**2)
            points[:,1]+=influence*6*front_corner
            points[:,1]-=influence*rear_weight*clearance*8*np.exp(-((height-881)/23)**2)
            points[:,2]-=influence*6*np.exp(-((height-995)/21)**2-((outward-163)/26)**2-((depth-71)/39)**2)
        if revision>=16:
            points[:,1]-=influence*13*np.exp(-((height-938)/39)**2-((outward-188)/39)**2-((depth+66)/42)**2)
            points[:,1]-=influence*9*np.exp(-((height-1025)/48)**2-((outward-226)/44)**2-((depth-81)/36)**2)
            points[:,0]-=influence*8*np.exp(-((height-978)/38)**2-((outward-90)/32)**2-((depth-54)/41)**2)
        piece.data.vertices.foreach_set('co',(points*.001).astype('f').ravel())
        piece.data.update()

if revision>=19:
    shell=group.objects['Pauldron.R'].data
    layers=np.array([vertex.co[:] for vertex in shell.vertices[:2*101*57]]).reshape(2,101,57,3)*1000
    middle=layers.mean(axis=0)
    outline=np.vstack((middle[0,:-1],middle[:-1,-1],middle[-1,:0:-1],middle[:0:-1,0]))
    for iteration in range(3):
        outline+=.18*(np.roll(outline,1,axis=0)+np.roll(outline,-1,axis=0)-2*outline)
    tangents=norm(np.roll(outline,-1,axis=0)-np.roll(outline,1,axis=0))
    frames=[Vector(tangents[0]).orthogonal().normalized()]
    for index,tangent in enumerate(tangents):
        rotation=Vector(tangent).rotation_difference(Vector(tangents[(index+1)%len(outline)]))
        frames.append(rotation@frames[-1])
    twist=np.arctan2(Vector(tangents[0]).dot(frames[-1].cross(frames[0])),frames[-1].dot(frames[0]))
    radial=np.array(frames[:-1])
    transverse=np.cross(tangents,radial)
    angles=np.arange(16)*pi/8+twist*np.arange(len(outline))[:,None]/len(outline)
    radius=np.interp(np.arange(len(outline)),[0,24,55,136,171,209,236,262,292,312],
                     [2.2,3.7,3.4,3.8,3.1,2.7,3.2,1.35,3.15,2.2])
    rings=outline[:,None,:]+radius[:,None,None]*(np.cos(angles)[:,:,None]*radial[:,None,:]+
                                               np.sin(angles)[:,:,None]*transverse[:,None,:])
    faces=[]
    for index in range(len(outline)):
        current=16*index
        following=16*((index+1)%len(outline))
        for segment in range(16):
            adjacent=(segment+1)%16
            faces.append((current+segment,current+adjacent,following+adjacent,following+segment))
    binding=mesh('R.Rolled.Binding',rings.reshape(-1,3),faces,[1]*len(faces))
    binding_tree,triangles=tree(binding)
    overlap=[(first,second) for first,second in binding_tree.overlap(binding_tree)
             if not set(triangles[first])&set(triangles[second])]
    assert not overlap,sorted(set(triangles[first][0]//16 for first,second in overlap))

if revision>=22:
    from hero1_rear import build_rear
    build_rear(mesh,plates,revision,tree,group,chest)

if revision>=20:
    finishes={}
    for slot,color,roughness in [(0,(.092,.071,.058,1),.47),(1,(.79,.377,.072,1),.29)]:
        finish=mats[slot].copy()
        finish.name='Right wing | '+mats[slot].name
        shader=next(node for node in finish.node_tree.nodes if node.type=='BSDF_PRINCIPLED')
        shader.inputs['Base Color'].default_value=color
        shader.inputs['Roughness'].default_value=roughness
        finish.diffuse_color=color
        finishes[slot]=finish
    for piece in group.objects:
        if piece.name=='Pauldron.R' or piece.name.startswith('R.'):
            for slot,finish in finishes.items():
                if piece.data.materials[slot]==mats[slot]:
                    piece.data.materials[slot]=finish

bpy.context.view_layer.update()
trees=[(o.name,tree(o)[0]) for o in chest.objects if '.Shell' in o.name or '.Gorget.' in o.name]
for o in plates:
    t,idx=tree(o,o.matrix_world)
    hits=[(i,j) for i,j in t.overlap(t) if not set(idx[i])&set(idx[j])]
    assert not hits,(o.name,len(hits),[idx[first][0] for first,second in hits[:12]])
    for name,other in trees:
        hits=t.overlap(other)
        if hits:
            pts=np.array([o.data.vertices[idx[i][0]].co for i,j in hits])*1000
            print('CONTACT',o.name,name,len(hits),pts.min(0).round(),pts.max(0).round())
            raise AssertionError((o.name,name,len(hits)))
    trees.append((o.name,t))

print('CHECK shells',len(plates))
for layer in range(2):
    l,r=[arms.objects[f'{s}.Lame.{layer}'] for s in 'LR']
    assert l.data!=r.data and l.data.users==r.data.users==1
    assert r.dimensions.y > l.dimensions.y + .015
    print('CHECK extents',layer,tuple(round(d*1000,1) for o in (l,r) for d in o.dimensions))
if from_source:
    bpy.ops.wm.save_as_mainfile(filepath=str(out/'Hero1-Shoulders.blend'),compress=True)
    sys.exit(0)
target=Vector((0,.005,.918))
cams={}
for name,d in [('Front',(0,-1,0)),('Left',(1,0,0)),('Right',(-1,0,0)),('Back',(0,1,0)),('Top',(0,0,1)),('Oblique',(-.63,-1,.26))]:
    cam=bpy.data.objects.get(name)
    if not cam or cam.type!='CAMERA':
        cam=bpy.data.objects.new('View.'+name,bpy.data.cameras.new(name))
        scene.collection.objects.link(cam)
    cams[name]=cam
    cam.location=target+Vector(d)
    cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler()
    if name=='Top': cam.rotation_euler=(0,0,0)
    cam.data.type='ORTHO'
    cam.data.ortho_scale=.56
for o in scene.objects:
    if o.type=='LIGHT':
        o.location+=target-Vector((0,-.006,.839))
        o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler()
if revision>=12:
    scene.camera=cams['Oblique']
    bpy.ops.wm.save_as_mainfile(filepath=str(out/'Hero1-Shoulders.blend'),compress=True)
    sys.exit(0)
def render(prefix,size):
    for view,cam in cams.items():
        lateral=view in ('Left','Right')
        scene.camera=cam
        scene.render.resolution_x=int(size*(.65 if lateral else 1))
        scene.render.resolution_y=int(size*.64)
        cam.data.ortho_scale=.365 if lateral else .56
        scene.render.filepath=str(out/(prefix+'-'+view+'.png'))
        if view=='Top':
            for c in (knee,shin,boot,thigh,fauld): c.hide_render=True
        bpy.ops.render.render(write_still=True)
        if view=='Top':
            for c in (knee,shin,boot,thigh,fauld): c.hide_render=False
if '--draft' in sys.argv:
    scene.cycles.samples=4
    render('Draft',630)
    sys.exit(0)
scene.camera=cams['Oblique']
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            reg=area.spaces.active.region_3d
            reg.view_location=target
            reg.view_distance=.64
            reg.view_rotation=scene.camera.rotation_euler.to_quaternion()
            reg.view_perspective='ORTHO'
scene.cycles.samples=22
scene.render.resolution_x=1560
scene.render.resolution_y=998
bpy.ops.wm.save_as_mainfile(filepath=str(out/'Hero1-Shoulders.blend'),compress=True)
render('Study',1560)
proxy.hide_render=False
proxy.hide_viewport=False
scene.render.resolution_x=1220
scene.render.resolution_y=1440
for view in ('Front','Oblique'):
    scene.camera=cams[view]
    scene.camera.location.z-=.121
    scene.camera.data.ortho_scale=.69
    scene.render.filepath=str(out/('Fit-'+view+'.png'))
    bpy.ops.render.render(write_still=True)
page="""<!doctype html><html lang="zh"><meta charset="utf-8"><title>Hero1 · 双肩甲</title>
<style>body{margin:auto;padding:18px;background:#191c21;color:white;font:16px system-ui;max-width:1380px}
section{display:grid;grid-template-columns:1fr 1fr;gap:2px;margin:18px auto}
figure{background:#fbf9f8;margin:0}figcaption{padding:11px 16px;background:#30353a;color:#ffedd6}
img,svg{display:block;width:100%}#Left,#Right{max-width:1060px}</style>
<h2>Hero1　/　双肩甲</h2><p>左右以角色自身为准。左右肩甲和上臂叠甲分别放样。原画中的头盔、前臂与手部未纳入本轮。整体预览中右大腿为镜像参考。</p>"""
art='../../reference/originals/Tripo-v5-final-HD/'
for v,label,file,w,h,box in [
    ('Front','正面','01-front',941,1672,'117 122 706 452'),
    ('Top','上视 · 面朝下','05-top',1774,887,'200 -93 1374 880'),
    ('Back','背面','04-back',933,1686,'114 115 706 452'),
    ('Left','角色左肩','02-left',933,1686,'225 104 460 453'),
    ('Right','角色右肩','03-right',933,1686,'248 112 460 453')]:
    page+=f'<section id="{v}"><figure><figcaption>V5 原画　/　{label}</figcaption><svg viewBox="{box}"><image href="{art}{file}.png" width="{w}" height="{h}"/></svg></figure>'
    page+=f'<figure><figcaption>Blender　/　{label}</figcaption><a href="Study-{v}.png"><img src="Study-{v}.png"></a></figure></section>'
page+='<section id="Whole">'
for v,title in [('Front','正面'),('Oblique','右前方')]:
    page+=f'<figure><figcaption>肩甲与胸甲　/　{title}</figcaption><a href="Fit-{v}.png"><img src="Fit-{v}.png"></a></figure>'
(out/'review.html').write_text(page+'</section>',encoding='utf8')
