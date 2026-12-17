"""Blender background, run from repo root with -P tools/hero1_boot.py."""
from pathlib import Path
import sys
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from math import pi, sin, cos
root=Path(__file__).resolve().parents[1]
out=root/'assets/models/production/hero1/work/hero1_boot'
out.mkdir(parents=True,exist_ok=True)
sys.path.insert(0, str(root / "tools"))
from hero1_source import open_armor, show_original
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
    return (origin+np.array(p)@basis)*.001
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
    return w,h,c
def arch(y):
    t=np.clip((y+56)/47,0,1)
    return 10+11*t*t*(3-2*t)+3.5*max(0,(-104-y)/38)**2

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
        pts.append([c+w*(1 if a<pi else -1),y,0])
    return np.array(pts)
for heel in (False,True):
    p=perimeter(heel)
    rings=[]
    specs=([(0,-1),(1,0),(2,.45),(13,1),(14,1),(15,0)] if heel else
           [(0,-1),(1.2,.4),(2,.75),(7.3,.75),(8.4,1),(9.4,.8),(10,-.45)])
    for z,d in specs:
        row=[]
        for j,(x,y,_) in enumerate(p):
            tangent=p[(j+1)%len(p)]-p[j-1]
            normal=np.cross(tangent,[0,0,1])
            normal/=np.linalg.norm(normal)
            floor=0 if heel else arch(y)-10
            row.append([x,y,z+floor]+normal*d)
        rings.append(row)
    patch('Heel.L' if heel else 'Sole.L',rings,[2,2,0,1,1] if heel else [2,2,0,1,3,1],
          True,range(len(rings)),True)

T=np.linspace(-pi/2,pi/2,73)
def upper(y,a):
    w,h,c=shape(y)
    t=cos(a)
    x=c+(w-0.65)*sin(a)*(1-.17*t*t*min(1,max(0,(h-43)/40)))
    z=arch(y)-.35+(h-arch(y)+.35)*t**.91
    return np.array([x,y,z])
def outdir(a):
    return np.array([sin(a),0,cos(a)])
plates={}
def panel(name,front,back,D,plain=False):
    # Bevel across the forward edge of each overlapping plate.
    sections=[(0,-.5),(.018,.45),(.043,1),(.073,1)]+[(t,1) for t in np.linspace(.11,.94,22)]+[(.985,.88),(1,-.65)]
    rows=[]
    for u,d in sections:
        if name=='Toe.L':
            u=(.001+u*.999)**1.48
            d=min(1,u*80)
        elif name=='Counter.L':
            u=1-(1-u)**1.45
            if u>.9:
                d=min(1,(1-u)*50)
        row=[]
        for a in T:
            y=(1-u)*front(a)+u*back(a)
            row.append(upper(y,a)+outdir(a)*(D*d if not plain else -.4))
        rows.append(row)
    bands=[2,3,1]+[0]*(len(rows)-5)+[0,2]
    if name=='Quarter.L':
        bands[:3]=[2,1,0]
    if name=='Toe.L':
        bands[:3]=[0,0,0]
        rows[:1]=[[upper(-141.979,a) for a in T]]
    if name=='Counter.L':
        rows[-1]=[upper(44.982,a) for a in T]
        bands[-2:]=[0,0]
    if name in ('Toe.L','Counter.L'):
        end=rows[0 if name=='Toe.L' else -1]
        f=tuple(range(len(end)))
        make(name+'.Closure',end,[f if name=='Toe.L' else f[::-1]],[0])
    plates[name]=np.array(rows)
    patch(name,rows,[2]*(len(rows)-1) if plain else bands,folds=[] if name=="Toe.L" else [1,3,len(rows)-2])
def line(s,bend=0):
    return lambda a:s+bend*(1-cos(a))
panel('Boot liner.L',line(-141.9),line(44.9),0,True)
panel('Toe.L',line(-141.85),line(-98,17),.52)
panel('Vamp.L',line(-98,17),line(-81,22),.94)
panel('Instep.01.L',line(-81,22),line(-63,30),3.1)
panel('Instep.02.L',line(-63,30),line(-41,31),3.4)
panel('Quarter.L',line(-41,31),line(24,-23),.9)
panel('Counter.L',line(24,-23),line(44.86),.76)

# The inner boot follows the inside of the greave aperture.
def collar(a,z,rx,ry,y):
    return np.array([rx*sin(a),y-ry*cos(a),z])
A=np.arange(128)*2*pi/128
shaft=[(33,29,33,5),(48,31,33,3),(62,31,34,2),(72,30,32,1),
       (85,27,32,0),(96,23,28,-1),(108,21,24,-2)]
patch('Boot.Shaft.L',[[collar(a,*r) for a in A] for r in shaft],[2]*6,True,caps=True)
# Wrap the counter across the back of the ankle, meeting the dark gusset.
angles=np.linspace(-1.42,1.42,97)
def cuff(a,t):
    z0=53-10*sin(a)**2
    z1=106-36*sin(a)**2
    z=z0*(1-t)+z1*t
    rx,ry,y=cubic(np.array(shaft),z)
    return collar(pi+a,z,rx+.55,ry+1.2,y)

patch('Boot.RearPlate.L',[[cuff(a,t) for a in angles] for t in np.linspace(0,1,25)], [0]*24)

# Tapered metallic bead on the exterior of each independent plate.
def bead(name,centers,across,width,height):
    tangent=np.gradient(centers,axis=0)
    norm=np.cross(across,tangent)
    norm/=np.linalg.norm(norm,axis=1)[:,None]
    side=np.cross(tangent,norm)
    side/=np.linalg.norm(side,axis=1)[:,None]
    rows=[centers+side*w*width+norm*d*height for w,d in
          [(-.5,-.3),(-.37,.55),(0,1),(.37,.55),(.5,-.3)]]
    patch(name,rows,[2,1,1,2],flip=True)

for name,grid in plates.items():
    if name in ('Boot liner.L','Quarter.L'): continue
    k=0 if name=='Toe.L' else 2
    stop=None if name=='Counter.L' else -1
    stripe=grid[k:stop]
    bead(name+'.Keel',stripe[:,36],stripe[:,37]-stripe[:,35],1.85,.48)
    if name.startswith('Instep'):
        for j in (18,54):
            bead(name+'.Scribe'+str(j),stripe[:,j],stripe[:,j+1]-stripe[:,j-1],.9,.22)
a=T
bead('Toe.Chevron.L',np.array([upper(-122+9*(1-cos(t)),t)+outdir(t)*.52 for t in a]),
     np.tile([0,-1,0],(len(a),1)),1,.35)
# High tongue beneath the front notch of the greave.
def tongue(a,t):
    base=upper(-41+31*(1-cos(a)),a)+outdir(a)*1.25
    top=collar(a,109,22,25,-2)
    mid=collar(a,86,29,33.2,0)
    base+=outdir(a)*1.25
    return (1-t)**2*base+2*t*(1-t)*mid+t*t*top
def overlay(name,fn,arc,back):
    plate=np.array([[fn(a,t) for a in arc] for t in np.linspace(0,1,28)])
    if not back: patch(name,plate,[0]*27)
    j=len(arc)//2
    bead(name+'.Line',plate[:,j],plate[:,j+1]-plate[:,j-1],1.85,.52)
    bead(name+'.Edge',plate[0],plate[0]-plate[1],1.6 if back else 2.15,.55 if back else .8)
overlay('Ankle.Back',cuff,angles,True)
overlay('Ankle.Front',tongue,np.linspace(-1.34,1.34,81),False)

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
            assert not hits,(o.name,name,len(hits))
    print('CHECK count',total)
verify()
for name in ['Sole.L','Heel.L']:
    low=min(v.co.z for v in bpy.data.objects[name].data.vertices)
    print('CHECK ground',name,low)
    assert abs(low)<1e-7

page = """<!doctype html><html lang="zh"><meta charset="utf-8">
<title>Hero1　左靴甲</title><style>
body{margin:auto;padding:24px;background:#191d21;color:#eee;font:16px/1.6 system-ui;max-width:1140px}
header{letter-spacing:3px;color:#deb886}h1{font-size:26px;font-weight:500;margin:8px 0}p{color:#c3c9ce}
section{display:grid;grid-template-columns:repeat(3,1fr);gap:2px;margin:20px auto}
figure{margin:0;background:#fff}figcaption{background:#30353a;color:#ffedd6;padding:10px 16px}
svg,img{width:100%;display:block}a{color:#f7d9a9}#Oblique{grid-template-columns:repeat(2,1fr);max-width:760px}
</style><header>ASHEN PILGRIM　 /　 HERO 1　 /　 LEFT</header>
<h1>左靴甲与脚踝</h1><p>V5 原画等比放大。原 GLB 与新版共用正交机位。左脚沿原模型的外展方向放置，鞋底与后跟使用同一地面高度。点击渲染图可查看原尺寸。</p>"""
art='../../../../../../ref/art-direction/传奇/Ashen%20Pilgrim/Tripo-v5-final-HD/'
for view,title,file,w,h,box in [
    ('Front','正面','01-front',941,1672,'522 1373 296 236.8'),
    ('Left','外侧','02-left',933,1686,'273 1362 329 263.2'),
    ('Back','背面','04-back',933,1686,'154 1390 288 230.4'),
    ('Oblique','左前方 45°','',0,0,'')]:
    page+=f'<section id="{view}">'
    if file:
        page+=f'<figure><figcaption>V5 原画　 /　{title}</figcaption><svg viewBox="{box}"><image href="{art}{file}.png" width="{w}" height="{h}"/></svg></figure>'
    for prefix,label in [('GLB','原 GLB'),('Study','新版')]:
        path=f'{prefix}-{view}.png'
        page+=f'<figure><figcaption>{label}　 /　{title}</figcaption><a href="{path}"><img src="{path}"></a></figure>'
    page+='</section>'
page+='<section id="Full">'+''.join(f'<figure><figcaption>{name}</figcaption><img src="Full-{key}.png"></figure>' for key,name in [('Front','正面'),('Oblique','左前方'),('Left','外侧')])+'</section>'
(out/'review.html').write_text(page,encoding='utf8')

for o in scene.objects:
    if o.type=='LIGHT':
        o.location.z-=.15
        o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler()
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            reg=area.spaces.active.region_3d
            reg.view_location=target
            reg.view_distance=.29
            reg.view_rotation=cams['Oblique'].rotation_euler.to_quaternion()
            reg.view_perspective='ORTHO'
scene.cycles.samples=18
bpy.ops.wm.save_as_mainfile(filepath=str(out/'Hero1-Boot-L.blend'),compress=True)
render('Study')
scene.cycles.samples=6
knee.hide_render=shin.hide_render=group.hide_render=True
show_original(root, ref)
render('GLB')
knee.hide_render=shin.hide_render=group.hide_render=False
ref.hide_viewport=ref.hide_render=True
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
