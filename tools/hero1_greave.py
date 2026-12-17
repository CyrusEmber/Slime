"""Blender background, run from repo root with -P tools/hero1_greave.py."""
from pathlib import Path
import sys
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from math import pi, sin, cos
root=Path(__file__).resolve().parents[1]
out=root/'assets/models/production/hero1/work/hero1_greave'
out.mkdir(parents=True,exist_ok=True)
sys.path.insert(0, str(root / "tools"))
from hero1_source import open_armor, show_original
scene = open_armor(root, 'greave')
knee=bpy.data.objects['Knee.Cap.L'].users_collection[0]
ref=bpy.data.collections['01 | GLB']
target=Vector((.115,.001,.25))
scene.render.resolution_x=600
scene.render.resolution_y=1200
scene.cycles.samples=8
cams={}
for name,d in [('Front',(0,-1,0)),('Left',(1,0,0)),('Back',(0,1,0)),('Oblique',(1,-1,0))]:
    cam=cams[name]=bpy.data.objects[name]
    cam.location=target+Vector(d)
    cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.ortho_scale=.39
scene.camera=cams['Front']
def render(prefix,views=cams):
    for view in views:
        scene.camera=cams[view]
        scene.render.filepath=str(out/(prefix+'-'+view+'.png'))
        bpy.ops.render.render(write_still=True)
# Measurements in the 600 x 1200 front and lateral orthographic frames.
group=bpy.data.collections.new('04 | Greave.L')
scene.collection.children.link(group)
mats=[bpy.data.materials[k] for k in ('Smoked steel','Satin border','Recess','Edge glint')]
scale=.39/1200
def xyz(p):
    return np.array(target)+(np.array(p)-[300,300,600])*[scale,scale,-scale]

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

# Height, centre X, half-width, foremost point, calf return, front ridge X.
data=np.array([
[175,254,95,218,412,264],[230,258,101,217,437,268],
[285,263,103,217,461,273],[340,270,118,214,482,278],
[400,276,139,206,503,285],[470,282,153,212,515,294],
[520,286,152,219,513,301],[580,290,140,225,496,309],
[650,297,114,237,474,317],[730,307,92,249,452,325],
[810,319,79,254,440,332],[880,328,76,252,436,339],
[925,335,78,246,436,345],[1000,342,88,224,444,353],
[1070,348,102,190,458,360],[1190,354,126,144,485,369]],float)
def cubic(table,z):
    x=table[:,0]
    v=table[:,1:]
    slope=np.gradient(v,x,axis=0)
    i=np.clip(np.searchsorted(x,z)-1,0,len(x)-2)
    d=x[i+1]-x[i]
    t=(z-x[i])/d
    return (v[i]*(1+2*t)*(1-t)**2+v[i+1]*(3-2*t)*t*t+
            d*t*(1-t)*((1-t)*slope[i]-t*slope[i+1]))

def top(a):
    return 236+98*max(cos(a),0)**2+16*max(-cos(a),0)**2
def hem(a):
    return 1038+134*(.49*abs(sin(a))**1.45+.51*(1-abs(cos(a))**.83))+10*max(-cos(a),0)
def ankle(a):
    return 916+108*(.48*abs(sin(a))+.52*(1-abs(cos(a))))+24*max(-cos(a),0)

def surface(a,z):
    x,r,f,b,ridge=cubic(data,z)
    s,c=sin(a),cos(a)
    # Peaked tibia transitions into a round posterior shell.
    x-=max(s,0)*max(c,0)*np.exp(-((z-310)/79)**2)*23
    x+=r*s+(ridge-x)*max(0,c)**3-6*max(-c,0)**3
    y=(f+b)/2-(b-f)/2*c+abs(s)*max(0,c)**3*29
    # The centre is tucked under the V, with clearance at the two flanks.
    y-=12*np.exp(-((z-442)/67)**2)*max(c,0)**14
    return np.array([x,y,z])
def normal(a,z):
    return np.array([sin(a),-cos(a),0.])

N=160
angles=np.arange(N)*2*pi/N
def stations(a):
    u,v,w=top(a),ankle(a),hem(a)
    return [(u,0,1),(u+2,2,3),(u+13,2,1),(u+16,0,2),(u+18,0,0)]+[
        (z,0,0) for z in np.linspace(u+18,v-3,75)[1:]]+[
        (v-1,-1.6,2),(v+1,-1.6,2),(v+3,1.5,0)]+[
        (z,1.5,0) for z in np.linspace(v+3,w-37,14)[1:]]+[
        (w-34,1,2),(w-31,1,1),(w-27,5,3),(w-4,5,1),
        (w,2,1),(w,-5,2),(w-4,-6,2)]+[
        (z,-6,2) for z in np.linspace(w-4,u,58)[1:]]
sections=[stations(a) for a in angles]
M=len(sections[0])
verts=[surface(a,z)+normal(a,z)*d for a,rows in zip(angles,sections) for z,d,_ in rows]
faces=[]
colors=[]
sharp=[]
for i in range(N):
    k=i*M
    l=((i+1)%N)*M
    for j in range(M):
        h=(j+1)%M
        faces.append((k+j,k+h,l+h,l+j))
        colors.append(sections[i][h][2])
        if h==0 or sections[i][j][2]!=sections[i][h][2]:
            sharp.append((k+j,l+j))
        if i in (0,N//2,N//4,3*N//4) and (i==0 or j>=78):
            sharp.append((k+j,k+h))
shell=make('Greave.Shell.L',verts,faces,colors,sharp)
def triangles(ob):
    m=ob.data
    m.calc_loop_triangles()
    faces=[tuple(t.vertices) for t in m.loop_triangles]
    assert min(t.area for t in m.loop_triangles)>0
    return BVHTree.FromPolygons([v.co for v in m.vertices],faces,all_triangles=True),faces
tree,ids=triangles(shell)
print('CHECK shell',len(ids),shell.data.polygons[42].normal)
# Sweep bevel sections on the actual triangulated shell, in pixel units.
# Each ribbon can be hidden or edited separately.
def hit(a,z):
    n=normal(a,z)
    p=surface(a,z)
    pos,normal3,_,_=tree.ray_cast(Vector(xyz(p+n*13)),Vector(-n),scale*25)
    assert pos is not None,(a,z)
    return (np.array(pos)-np.array(target))/[scale,scale,-scale]+[300,300,600],np.array(normal3)*[1,1,-1]

def ribbon(name,path,width,height,kind='fillet',fade=False):
    if kind=="fillet":
        width*=1.28
        height*=1.18
    centers,norms=map(np.asarray,zip(*(hit(a,z) for a,z in path)))
    if kind=='band':
        section=[(-.5,-.6),(-.47,1),(-.39,height),(.36,height),(.46,1),(.5,-.6)]
        materials=[2,3,1,1,2]
    elif kind=='incision':
        section=[(-.5,-.28),(-.36,.46),(.24,.48),(.5,-.27)]
        materials=[2,2,1]
    else:
        section=[(-.5,-.3),(-.35,height*.63),(0,height),(.35,height*.63),(.5,-.3)]
        materials=[2,1,1,2]
    ps=[]
    faces=[]
    colors=[]
    w=len(section)
    for i,(p,n,v) in enumerate(zip(centers,norms,np.gradient(centers,axis=0))):
        side=np.cross(n,v)
        side/=np.linalg.norm(side)
        taper=.10+.90*min(1,i/10,(len(path)-1-i)/16) if fade else 1.
        if kind=='band':
            taper=min(1.,.14+(len(path)-1-i)/24)
        for u,h in section:
            ps.append(p+taper*(side*u*width+n*h))
        if i:
            for j,mat in enumerate(materials):
                k=i*w+j
                faces.append((k-w,k,k+1,k-w+1))
                colors.append(mat)
    return make(name,ps,faces,colors)

def trace(name,pts,width,height,kind='fillet',fade=True):
    ctrl=np.array(pts,float)
    path=[(np.deg2rad(cubic(ctrl,z)[0])*(-1 if name.endswith(".Inner") else 1),z) for z in np.linspace(ctrl[0,0],ctrl[-1,0],95)]
    ribbon(name,path,width,height,kind,fade)

trace('Shin | midrib',[(363,0),(1005,0)],10,2.4,fade=False)
trace('Calf | midrib',[(267,180),(1014,180)],9,2.1,fade=False)
# The rear collar ends in a shallow chevron. The diagonal cuff turns
# around the side and terminates on the calf's outer silhouette.
for sign in (-1,1):
    tag='.Outer' if sign==1 else '.Inner'
    ribbon('Collar'+tag,[(sign*a,272+71*(1-abs(sin(a)))) for a in np.linspace(pi/2,pi,94)],5,1.2,'incision')
    trace('Calf | diagonal'+tag,[(259,78),(310,91),(365,106),(428,120),(518,144)],23,3.6,'band',False)
    trace('Calf | edging'+tag,[(270,74),(325,88),(381,103),(449,117),(525,140)],3,1,'incision')
    # Branches from the shin ridge to the slanted trim.
    trace('Palm | stem'+tag,[(301,64),(391,41),(496,20),(612,9),(730,3)],5.6,1.35)
    trace('Palm | branch A'+tag,[(377,104),(428,73),(500,43),(574,24),(680,10),(744,5)],5,1.45)
    trace('Palm | branch B'+tag,[(432,118),(507,76),(571,51),(652,34),(763,31),(922,34),(1043,32)],5,1.25)
    trace('Palm | split'+tag,[(410,81),(456,50),(513,36),(574,24)],3.7,1.15)
    trace('Palm | heart'+tag,[(392,30),(438,24),(535,11),(636,4)],3.7,1.1)
    trace('Palm | spur'+tag,[(401,61),(438,46),(504,33),(569,24)],3.6,1.)
    trace('Palm | vein'+tag,[(318,47),(409,29),(511,12),(566,3)],2.7,.8,'incision')
    trace('Shin | edge'+tag,[(430,120),(547,91),(652,79),(784,75),(937,78),(1120,80)],5,1.6)
    trace('Shin | return'+tag,[(509,140),(560,120),(655,106),(746,84),(820,77)],4.2,1.1)
    trace('Shin | rear'+tag,[(526,142),(616,124),(747,113),(905,116),(1095,119)],3.7,1.0)
    trace('Shin | fork'+tag,[(550,91),(620,58),(685,38),(743,32)],3.6,1.15)
    trace('Shin | etch'+tag,[(465,11),(510,6),(541,0)],3,1,'incision',False)
total=0
trees={o.name:triangles(o)[0] for o in knee.objects}
for ob in group.objects:
    bvh,t=triangles(ob)
    total+=len(t)
    crosses=sum(1 for i,j in bvh.overlap(bvh) if not set(t[i])&set(t[j]))
    assert not crosses,ob.name
    for name,other in trees.items():
        n=len(bvh.overlap(other))
        assert not n,(ob.name,name)
print('CHECK evaluated triangles',total)
page = """<!doctype html><html lang="zh"><meta charset="utf-8">
<title>Hero1　左小腿甲</title><style>
body{margin:auto;padding:24px;background:#191d21;color:#eee;font:16px/1.6 system-ui;max-width:1140px}
header{letter-spacing:3px;color:#deb886}h1{font-size:26px;font-weight:500;margin:8px 0}p{color:#c3c9ce}
section{display:grid;grid-template-columns:repeat(3,1fr);gap:2px;margin:20px auto}
figure{margin:0;background:#fff}figcaption{background:#30353a;color:#ffedd6;padding:10px 16px}
svg,img{width:100%;display:block}a{color:#f7d9a9}#Oblique{grid-template-columns:repeat(2,1fr);max-width:760px}
</style><header>ASHEN PILGRIM　 /　 HERO 1　 /　 LEFT</header>
<h1>左小腿甲与膝甲</h1><p>V5 原画等比放大。原 GLB 与新版共用正交机位。原图中可见的靴甲、膝窝软衬和大腿甲未纳入本轮。点击渲染图可查看原尺寸。</p>"""
art='../../../../../../ref/art-direction/传奇/Ashen%20Pilgrim/Tripo-v5-final-HD/'
for view,title,file,w,h,box in [
    ('Front','正面','01-front',941,1672,'489 989 260 520'),
    ('Left','外侧','02-left',933,1686,'359 981 265 530'),
    ('Back','背面','04-back',933,1686,'190 990 264 528'),
    ('Oblique','左前方 45°','',0,0,'')]:
    page+=f'<section id="{view}">'
    if file:
        page+=f'<figure><figcaption>V5 原画　 /　{title}</figcaption><svg viewBox="{box}"><image href="{art}{file}.png" width="{w}" height="{h}"/></svg></figure>'
    for prefix,label in [('GLB','原 GLB'),('Study','新版')]:
        path=f'{prefix}-{view}.png'
        page+=f'<figure><figcaption>{label}　 /　{title}</figcaption><a href="{path}"><img src="{path}"></a></figure>'
    page+='</section>'
(out/'review.html').write_text(page,encoding='utf8')
for o in scene.objects:
    if o.type=='LIGHT':
        o.location.z-=.13
        o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler()
# Broad reflected fill across the rear quarter for the calf and edge relief.
bpy.ops.object.light_add(type='AREA',location=(.65,.56,.26))
fill=bpy.context.object
fill.rotation_euler=(target-fill.location).to_track_quat('-Z','Y').to_euler()
fill.data.size=.78
fill.data.energy=7
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            reg=area.spaces.active.region_3d
            reg.view_location=target
            reg.view_distance=.52
            reg.view_rotation=cams['Oblique'].rotation_euler.to_quaternion()
            reg.view_perspective='ORTHO'
scene.cycles.samples=20
bpy.ops.wm.save_as_mainfile(filepath=str(out/'Hero1-Greave-L.blend'),compress=True)
render('Study')
scene.cycles.samples=6
knee.hide_render=group.hide_render=True
show_original(root, ref)
render('GLB')
