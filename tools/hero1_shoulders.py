"""Run from repo root using Blender -b -P tools/hero1_shoulders.py."""
from pathlib import Path
from math import pi,sin,cos
import sys
import bpy
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

root=Path(__file__).resolve().parents[1]
out=root/'build/hero1_shoulders_v2'
out.mkdir(exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=str(out.parent/'hero1_cuirass_v3/Hero1-Cuirass-v3.blend'))
scene=bpy.context.scene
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
    h=np.interp(dist,[0,1.15,trim-1,trim,trim+.75,trim+1.6],[.1,1.4,1.4,.3,-.32,0])
    if spine: h+=np.maximum(0,1-abs(np.arange(r)[:,None]-r//2)/2)*.98
    if name=='R.Foreleaf':
        fade=np.clip((np.arange(m)[::-1]/10),0,1)[None,:]
        h*=fade
        thickness=thickness*(.18+.82*fade[:,:,None])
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
[.19, 86,-89,919, 121,-58,967, 137,10,985, 119,74,969, 85,96,916],
[.40, 104,-89,922, 153,-59,968, 184,24,1006, 152,81,972, 104,98,922],
[.60, 132,-87,933, 187,-51,975, 253,67,1088, 185,90,974, 129,99,933],
[.8, 190,-73,923, 215,-38,940, 232,37,985, 208,90,955, 183,99,921],
[1, 193,-67,913, 228,-33,900, 244,23,893, 246,70,881, 225,105,874]]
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
        R[i,j,0]+=15*np.exp(-((R[i,j,2]-982)/55)**2)*np.clip((-R[i,j,0]-165)/60,0,1)
        R[i,j,1]-=8*np.exp(-((R[i,j,2]-960)/59)**2)*np.clip((-R[i,j,0]-135)/65,0,1)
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
[(115,-79,932),(169,-62,938),(197,10,936),(169,73,931),(122,90,921)],
[(133,-81,889),(198,-67,878),(236,9,855),(234,74,837),(143,99,869)],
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

# The forward leaf sits above the inner side of the large swept crown.
wing=[
 [0, 72,-94,922, 83,-96,913, 101,-97,925, 117,-97,931, 134,-96,934],
 [.22, 78,-88,949, 91,-92,949, 104,-94,946, 119,-95,942, 133,-94,939],
 [.50, 94,-64,993, 107,-73,988, 117,-80,980, 128,-84,970, 135,-86,954],
 [.77, 121,-23,1023, 129,-32,1018, 135,-41,1011, 139,-49,1000, 140,-57,987],
 [.94, 147,15,1035, 148,11,1034, 149,8,1031, 150,4,1028, 151,0,1024],
 [1, 158,31,1041, 158.5,29,1040, 159,27,1039, 159.5,25,1038, 160,23,1037]]
W=loft(wing,-1,64,36)
wcap=armor('R.Foreleaf',W,1,6.4,1.6)

# Seat the raised rims on the existing shoulder deck without moving the chest.
bases=[tree(o)[0] for o in chest.objects if '.Shell' in o.name or '.Gorget.' in o.name]
def nearest(p):
    return min((tr.find_nearest(Vector(p*.001)) for tr in bases),key=lambda hit:hit[3])
for name,(outer,n),sign in [('L',lcap,1),('R',rcap,-1)]:
    edge=outer[:,0]-n[:,0]*4
    pts=[]
    for p in edge:
        q,_,_,d=nearest(p)
        pts.append(p+(np.array(q)*1000-p)*max(0,1-2.6/(1000*d)))
    pts=np.array(pts)
    for _ in range(15):
        pts[1:-1]+=.24*(pts[:-2]+pts[2:]-2*pts[1:-1])
    # Ruled return with a recessed lip that traces the inside of the crest.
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
    controls=np.array(controls)
    data=[sample(cap,*cubic(controls,t)) for t in np.linspace(0,1,90)]
    verts=[]
    for i,((p,n),tan) in enumerate(zip(data,np.gradient(np.array([v[0] for v in data]),axis=0))):
        f=i/89
        k=.14+.86*sin(f*pi)**.6 if fade else 1
        across=unit(np.cross(tan,n))
        for x,z in [(-.55,-.24),(-.44,.48),(0,1),(.44,.48),(.55,-.24)]:
            verts.append(p+across*x*k*w+n*(z*h*k+.045))
    fs=[(i,i+1,i+6,i+5) for m in range(89) for i in range(m*5,m*5+4)]
    mesh(name,verts,fs,[2,1,1,2]*89)

# Front rays converge on a gilt half-disc. The two long lines follow the wing sweep.
for i,(a,b,c,d,e,f) in enumerate([
    (.69,.027,.80,.055,.91,.14),(.74,.068,.88,.18,.96,.31),
    (.73,.10,.832,.27,.94,.66),(.69,.145,.775,.31,.83,.63),
    (.65,.15,.732,.31,.70,.53),(.56,.175,.52,.29,.42,.42),
    (.52,.20,.51,.32,.47,.46),(.46,.17,.40,.29,.29,.46)]):
    trace('R.Sunray',rcap,[(0,.59,.025),(.34,a,b),(.7,c,d),(1,e,f)],
          3.3 if i==5 else 3.1 if i==2 else 1.7,1.2 if i==5 else .58)
trace('R.Wing.Ridge',rcap,[(0,.60,.045),(.35,.622,.22),(.71,.643,.393),(1,.607,.51)],5.4,1.6,False)
trace('R.Wing.Ray',rcap,[(0,.64,.03),(.35,.718,.23),(.71,.765,.42),(1,.66,.554)],2.7,.77)
for u,v in [(.14,.24),(.28,.18),(.43,.21),(.60,.32),(.88,.57)]:
    trace('R.Fan',wcap,[(0,.04,.94),(.52,.43*u,.46+.45*u),(1,u,v)],2.12)
trace('R.SweptFillet',rcap,[(0,.17,.945),(.32,.29,.78),(.73,.50,.64),(1,.61,.51)],2.5,.7)
for i in range(4):
    trace('R.ReturnRay',rcap,[(0,.24+.12*i,.985),(.45,.40+.10*i,.82),(1,.60,.50)],3.9 if i==1 else 1.25,.8)
trace('L.Crest',lcap,[(0,.01,.5),(.47,.38,.5),(.69,.62,.5),(1,.98,.5)],3.2,.8,False)
for v in (.24,.76):
    trace('L.Scroll',lcap,[(0,.03,v),(.48,.26,.5+(v-.5)*.83),(1,.61,.5+(v-.5)*.45)],1.05)
for v in (.035,.965):
    trace('L.Fold',lcap,[(0,.065,v),(.45,.36,.5+(v-.5)*.72),(.78,.55,.5+(v-.5)*.18),(1,.62,.5)],3.85,1.05)
for label,cap in [('L',lcap),('R',rcap)]:
    for v in (.12,.26,.40,.6,.74,.88):
        p,n=sample(cap,.925,v)
        stud(label+'.Pauldron.Pin',p,n,1.48)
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
        verts.append(centre+[.937*r*cos(a)-.35*z,-.35*r*cos(a)-.937*z+.24*r*sin(a),r*sin(a)])
faces=[(i*49+j,i*49+j+1,i*49+j+50,i*49+j+49) for i in range(8) for j in range(48)]
mesh('R.Sun.Dome',verts,[tuple(reversed(f)) for f in faces],[m for m in [1,3,1,2,3,1,1,1] for j in range(48)])

# A folded web supports the raised leaf on the main shell.
main=tree(plates[1])[0]
for k in (-1,0):
    edge=W[k]-wcap[1][k]*.85
    foot=[]
    for p in edge:
        q=main.find_nearest(Vector(p*.001))[0]
        foot.append(np.array(q)*1000)
    foot=np.array(foot)
    for j in range(48,65):
        q=(j-48)/16
        foot[j]+=q*q*(edge[j]-foot[j])*.98
    for _ in range(8): foot[1:-1]+=.22*(foot[2:]+foot[:-2]-2*foot[1:-1])
    rows=np.array([edge*(1-t)+foot*t for t in np.linspace(0,1,10)])
    faces=[(j,j+1,j+66,j+65) for a in range(9) for j in range(a*65,a*65+64)]
    if k==0: faces=[tuple(reversed(f)) for f in faces]
    mesh('R.Foreleaf.Web',rows.reshape(-1,3),faces,[1 if i<64 else 0 for i in range(len(faces))])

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

bpy.context.view_layer.update()
trees=[(o.name,tree(o)[0]) for o in chest.objects if '.Shell' in o.name or '.Gorget.' in o.name]
for o in plates:
    t,idx=tree(o,o.matrix_world)
    hits=[(i,j) for i,j in t.overlap(t) if not set(idx[i])&set(idx[j])]
    assert not hits,(o.name,len(hits))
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
art='../../ref/art-direction/传奇/Ashen%20Pilgrim/Tripo-v5-final-HD/'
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
