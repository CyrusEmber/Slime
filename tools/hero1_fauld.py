"""Run from repo root using Blender -b -P tools/hero1_fauld.py."""
from pathlib import Path
from math import pi,sin,cos
import sys
import bpy
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

root=Path(__file__).resolve().parents[1]
out=root/'assets/models/production/hero1/work/hero1_fauld'
out.mkdir(parents=True,exist_ok=True)
sys.path.insert(0, str(root / "tools"))
from hero1_source import open_armor
scene = open_armor(root, 'fauld')
ref,knee,shin,boot=[bpy.data.collections[k] for k in ('01 | GLB','02 | Left knee','04 | Greave.L','05 | Boot.L')]
thigh=bpy.data.collections['06 | Cuisse.L']
group=bpy.data.collections.new('07 | Fauld')
scene.collection.children.link(group)
mats=[bpy.data.materials[k] for k in ('Smoked steel','Satin border','Recess','Edge glint')]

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


# The right thigh is an inspection proxy. Only the left leg is authored.
proxy=bpy.data.collections.new('08 | Fit preview.R')
scene.collection.children.link(proxy)
for o in thigh.objects:
    ob=o.copy()
    ob.name='Preview.'+o.name
    ob.scale.x=-1
    proxy.objects.link(ob)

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

def panel(name,fn,sign,trim,center=False,belt=False):
    # Parameter rows start at the visible hem. Follow the local surface normal
    # for both the rolled gilt border and the dark interior return.
    u=np.linspace(-1,1,129)
    v=np.linspace(0,1,49)
    g=np.array([[fn(a,b) for a in u] for b in v])
    n=np.cross(np.gradient(g,axis=1),np.gradient(g,axis=0))*sign
    n/=np.linalg.norm(n,axis=2)[:,:,None]
    def dist(axis):
        s=np.cumsum(np.linalg.norm(np.gradient(g,axis=axis),axis=2),axis=axis)
        return s-np.take(s,[0],axis=axis),np.take(s,[-1],axis=axis)-s
    bottom,top=dist(0)
    left,right=dist(1)
    edge=np.minimum(left,right)
    d=bottom.copy()
    if not center:
        d=np.minimum(d,edge)
    if belt or not center and 'High' in name:
        d=np.minimum(d,top)
    # Keep the hem on continuous edge loops, including the corner mitres.
    if center:
        d=np.arange(len(v))[:,None]*trim/(7 if belt else 5)+np.zeros_like(d)
        if belt: d=np.minimum(d,(48-np.arange(49))[:,None]*trim/8)
    if not center:
        d=np.minimum(np.arange(len(v))[:,None]*trim/5,
                     (1-abs(u))[None,:]*64*trim/5)
        if 'High' in name:
            d=np.minimum(d,(len(v)-1-np.arange(len(v)))[:,None]*trim/4)
    relief=np.interp(d,[0,.95,trim-1,trim,trim+.6,trim+1.45],[.05,1.28,1.28,.08,-.32,0])
    if not center:
        relief+=np.interp(d,[trim+1,trim+2,trim+3,trim+5],[0,.18,-.18,0])
    if center:
        ridge=np.abs(g[:,:,0])
        relief+=np.maximum(0,1-ridge/2.3)*.8
    else:
        ridge=np.full_like(d,100)
    joint=np.abs(np.abs(g[:,:,0])-43-2*v[:,None])
    if belt:
        joint=np.abs(abs(u)[None,:]*64-18)+np.zeros_like(d)
        relief-=np.maximum(0,1-joint/1.55)*1.05
    outer=g+relief[:,:,None]*n
    inner=g-2.25*n
    verts=np.vstack([outer.reshape(-1,3),inner.reshape(-1,3)])
    m=len(u)
    k=len(v)*m
    faces=[]
    colors=[]
    sharp=[]
    for i in range(len(v)-1):
        for j in range(m-1):
            a=i*m+j
            f=(a,a+1,a+m+1,a+m)
            faces.extend([f,tuple(x+k for x in reversed(f))])
            z=(d[i,j]+d[i+1,j+1])*.5
            if not center:
                z=min(i+.5,48-i-.5 if 'High' in name else 99,j+.5,128-j-.5)*trim/5
            color=3 if z<1.35 else 1 if z<trim else 2 if z<trim+.72 else 0
            if center and j in (63,64): color=1
            if belt and j in (45,82): color=2
            colors.extend([color,2])
            if center and j==64: sharp.append((a,a+m))
    loop=list(range(m))+list(range(2*m-1,k,m))+list(range(k-2,k-m-1,-1))+list(range(k-2*m,0,-m))
    for a,b in zip(loop,loop[1:]+loop[:1]):
        faces.append((b,a,a+k,b+k))
        colors.append(1 if d[a//m,a%m]<trim else 2)
        sharp.extend([(a,b),(a+k,b+k)])
    if sign<0: faces=[tuple(reversed(f)) for f in faces]
    plates.append(mesh(name,verts,faces,colors,sharp))
    for j in ([28,100] if center else [9,32,64,96,119]):
        i=int(np.argmin(abs(bottom[:,j]-trim-3.5)))
        stud(name+'.Pin',outer[i,j],n[i,j],1.52)
    if not center:
        # Tapered engraving sweeping inward from each corner of the gilt frame.
        for side in (-1,1):
            for k in (0,1):
                points=[]
                normals=[]
                for f in np.linspace(0,1,52):
                    a=64+side*(59-((27 if k else 12)*f+3*sin(pi*f)))
                    b=5+(16 if k else 30)*f
                    i,j=int(b),int(a)
                    def interp(array):
                        return sum(array[i+r,j+s]*(1-abs(b-i-r))*(1-abs(a-j-s))
                                   for r in (0,1) for s in (0,1))
                    points.append(interp(outer))
                    normals.append(interp(n))
                strip=[]
                for i,(p,t,h) in enumerate(zip(points,np.gradient(points,axis=0),normals)):
                    x=unit(np.cross(t,h))
                    w=.39*(1-.94*i/51)
                    strip.extend([p-x*w-h*.06,p+h*.14,p+x*w-h*.06])
                fs=[(j,j+1,j+4,j+3) for i in range(51) for j in (3*i,3*i+1)]
                mesh(name+'.Etch',strip,fs,[1]*len(fs))
        for j in [7,121]:
            for i in [20,38]:
                stud(name+'.EdgePin',outer[i,j],n[i,j],1.34)
    if belt:
        for j in [48,80]:
            stud(name+'.Clasp',outer[34,j],n[34,j],1.75)

# The shallow chevrons tuck under the next plate. Rear steel follows the pelvis.
for side in (-1,1):
    for layer in range(3):
        def front(a,b):
            f=abs(a)
            x=a*([94,86,62][layer]-9*b)
            z=[581,621,661][layer]+[47,48,44][layer]*b+(60-19*layer-6*b)*(1.22*f-.22*f**3)
            depth=89+layer*6.3-2*b-8*f-4*f**4
            if layer==0:
                z+=(1-b)*(61*f-(60-6*b)*(1.22*f-.22*f**3))
            if layer==1:
                z-=b*16*f**2
            if layer==2:
                t=a*1.565
                x=(103-10*b)*sin(t)
                depth=(101-4*b)*cos(t)*(1+.43*sin(t)**2)-8*abs(sin(t))*cos(t)**3
                z=661+44*b+(43-16*b)*(1-(1-abs(sin(t)))**1.32)
            return np.array([x,-10+side*depth,z])
        panel(('Front' if side<0 else 'Rear')+'.Chevron.'+str(layer),front,-side,[4.8,4.8,8][layer],True,layer==2)

# Dark tapered gussets under the chevrons bridge the waist to the thigh rims.
for sign in (-1,1):
    for lateral in (-1,1):
        grid=[]
        for b in np.linspace(0,1,15):
            row=[]
            for a in np.linspace(0,1,47):
                x=10+92*a
                z=596+20*a+44*b
                y=64+11*sin(a*pi*.72)
                row.append((lateral*x,-8+sign*y,z))
            grid.extend(row)
        faces=[(j,j+1,j+48,j+47) for i in range(14) for j in range(47*i,47*i+46)]
        if sign*lateral>0: faces=[tuple(reversed(f)) for f in faces]
        ob=mesh('Hip.Gusset',grid,faces,[2]*len(faces))
        ob.data.materials[2]=bpy.data.materials['Cuisse | dark lining']

for side in (1,-1):
    for high in (False,True):
        def hip(a,b):
            f=abs(a)
            t=a*((.94+.17*b) if not high else (1.11+.035*b))
            z=(528+57*f**1.22)*(1-b)+(628+27*f**1.65)*b
            if high:
                z=(614+32*f**1.24)*(1-b)+(724-32*f**1.65)*b
            width=159-.115*(z-535)-.00102*(z-535)**2
            if high: width+=10-9*b**2
            radius=98-2*b+(12 if high else 0)
            x=width*cos(t)
            y=radius*sin(t)*(1+.46*cos(t)**2)
            return np.array([side*x,y-10,z])
        panel(('Left' if side>0 else 'Right')+('.High' if high else '.Low'),hip,side,8.1)

def band(name,keys,segments=144):
    verts=[]
    for z,x,y,fall,mat in keys:
        for a in np.arange(segments)*2*pi/segments:
            verts.append([x*sin(a),-10-y*cos(a),z-fall*(1-abs(sin(a)))**1.35])
    faces=[]
    colors=[]
    sharp=[]
    for i,row in enumerate(keys):
        for j in range(segments):
            k=(j+1)%segments
            p=i*segments
            q=((i+1)%len(keys))*segments
            faces.append((p+j,p+k,q+k,q+j))
            colors.append(row[-1])
            if i==0 or keys[i-1][-1]!=row[-1]: sharp.append((p+j,p+k))
    return mesh(name,verts,faces,colors,sharp)

lining=band('Hip.Backing',[(652,110,67,69,2),(645,116,73,32,2),(688,104,78,20,2),
    (726,94,74,23,2),(744,87,73,35,2),(744,81,65,35,2),(652,94,53,69,2)])
belt=band('Waist.Return',[(697,81,58,32,2),(726,80,57,29,2),(738,79,56,29,2),
    (738,76,53,29,2),(697,78,55,32,2)])
bridge=band('Hip.Flex',[(565,7,11,0,2),(574,15,29,0,2),(586,25,50,0,2),
    (610,33,60,0,2),(610,27,55,0,2),(565,5,9,0,2)])
for item in (bridge,lining):
    item.data.materials[2]=bpy.data.materials['Cuisse | dark lining']

right=tree(thigh.objects['Cuisse.Shell.L'],Matrix.Diagonal((-1,1,1,1)))[0]
trees=[]
for o in plates+[belt]:
    t,idx=tree(o)
    hits=[(i,j) for i,j in t.overlap(t) if not set(idx[i])&set(idx[j])]
    assert not hits,(o.name,len(hits))
    for name,other in trees+[('Right',right),('Thigh',tree(thigh.objects['Cuisse.Shell.L'])[0])]:
        hits=t.overlap(other)
        if hits:
            points=np.array([o.data.vertices[idx[i][0]].co for i,j in hits])*1000
            print('CONTACT',o.name,name,len(hits),points.min(0).round(),points.max(0).round())
            raise AssertionError(o.name)
    trees.append((o.name,t))

pivot=Vector((.073,-.006,.61))
for angle in range(0,46,5):
    mat=Matrix.Translation(pivot)@Matrix.Rotation(-angle*pi/180,4,'X')@Matrix.Translation(-pivot)
    leg=tree(thigh.objects['Cuisse.Shell.L'],mat)[0]
    moved=[("Waist",trees[-1][1]),("Right",right)]
    for o in plates:
        hinge=Vector((.073,-.006,.651))
        fraction={'Left.Low':.44,'Left.High':.16,'Front.Chevron.0':.26,'Front.Chevron.1':.1}.get(o.name,0)
        trial=Matrix.Translation(hinge)@Matrix.Rotation(-max(0,angle-12)*fraction*pi/180,4,'X')@Matrix.Translation(-hinge)
        if o.name=='Left.Low':
            trial=Matrix.Translation(Vector((.006,-.002,0))*max(0,(angle-12)/33))@trial
        if o.name=='Left.High':
            trial=Matrix.Translation(Vector((.004,-.001,0))*max(0,(angle-12)/33))@trial
        t=tree(o,trial)[0]
        for other,b in moved+[('leg',leg)]:
            assert not t.overlap(b),(angle,o.name,other)
        moved.append((o.name,t))
    print('CHECK lift',angle)
target=Vector((0,-.01,.625))
cams={}
for name,d in [('Front',(0,-1,0)),('Left',(1,0,0)),('Back',(0,1,0)),('Oblique',(.65,-1,.1))]:
    cam=cams[name]=bpy.data.objects[name]
    cam.location=target+Vector(d)
    cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.ortho_scale=.366
for o in scene.objects:
    if o.type=='LIGHT':
        o.location+=target-Vector((.087,-.008,.495))
        o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler()
def render(prefix,views):
    for view in views:
        scene.camera=cams[view]
        scene.render.filepath=str(out/(prefix+'-'+view+'.png'))
        bpy.ops.render.render(write_still=True)
scene.render.resolution_x=540
scene.render.resolution_y=432
scene.cycles.samples=5
if '--draft' in sys.argv:
    render('Draft',cams)
    sys.exit(0)
scene.camera=cams['Oblique']
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            reg=area.spaces.active.region_3d
            reg.view_location=target
            reg.view_distance=.48
            reg.view_rotation=scene.camera.rotation_euler.to_quaternion()
            reg.view_perspective='ORTHO'
scene.render.resolution_x=1300
scene.render.resolution_y=1040
scene.cycles.samples=24
proxy.hide_viewport=True
proxy.hide_render=True
bpy.ops.wm.save_as_mainfile(filepath=str(out/'Hero1-Fauld.blend'),compress=True)
proxy.hide_viewport=False
proxy.hide_render=False
render('Study',cams)
for c in cams.values():
    c.location.z-=.036
    c.data.ortho_scale=.405
scene.render.resolution_x=990
scene.render.resolution_y=880
render('Fit',['Front','Oblique'])
page="""<!doctype html><html lang="zh"><meta charset="utf-8"><title>Hero1 裙甲</title>
<style>body{margin:auto;padding:20px;background:#191c21;color:white;font:16px system-ui;max-width:1200px}
section{display:grid;grid-template-columns:1fr 1fr;gap:2px;margin:18px auto}
figure{background:#fbf9f8;margin:0}figcaption{padding:11px 16px;background:#30353a;color:#ffedd6}
img,svg{display:block;width:100%}</style><h2>Hero1　/　裙甲</h2>
<p>左图为 V5 原画，右图为 Blender 正交渲染。右大腿仅作镜像预览。腰上部分及手臂未制作。</p>"""
art='../../../../../../ref/art-direction/传奇/Ashen%20Pilgrim/Tripo-v5-final-HD/'
for v,label,file,w,h,box in [('Front','正面','01-front',941,1672,'243 531 455 364'),
    ('Left','左侧','02-left',933,1686,'233 541 460 368'),('Back','背面','04-back',933,1686,'236 545 460 368')]:
    page+=f'<section id="{v}"><figure><figcaption>V5 原画　/　{label}</figcaption><svg viewBox="{box}"><image href="{art}{file}.png" width="{w}" height="{h}"/></svg></figure>'
    page+=f'<figure><figcaption>裙甲　/　{label}</figcaption><a href="Study-{v}.png"><img src="Study-{v}.png"></a></figure></section>'
page+='<section id="Whole">'
for v,title in [('Front','正面'),('Oblique','左前方')]:
    page+=f'<figure><figcaption>大腿甲衔接　/　{title}</figcaption><a href="Fit-{v}.png"><img src="Fit-{v}.png"></a></figure>'
(out/'review.html').write_text(page+'</section>',encoding='utf8')
