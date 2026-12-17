"""Run from repo root using Blender -b -P tools/hero1_cuisse.py."""
from pathlib import Path
from math import pi,sin,cos
import sys
import bpy
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

root=Path(__file__).resolve().parents[1]
legacy='--v1' in sys.argv
out=root/'assets/models/production/hero1/work'/('hero1_cuisse' if legacy else 'hero1_cuisse_v2')
out.mkdir(parents=True,exist_ok=True)
sys.path.insert(0, str(root / "tools"))
from hero1_source import open_armor, show_original
scene = open_armor(root, 'cuisse')
ref,knee,shin,boot=[bpy.data.collections[k] for k in ('01 | GLB','02 | Left knee','04 | Greave.L','05 | Boot.L')]
group=bpy.data.collections.new('06 | Cuisse.L')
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

# World millimetres. Keep the source axis and smooth away the skirt bulge.
# z, x, y, half width, half depth, frontal arris offset
profile=np.array([[395,96,-11,41,45,6],[420,92,-12,42.5,48,7],
 [445,89,-12,45,50,9],[480,85,-11,52,56,9],
 [520,82,-11,60,62,8],[555,79,-10,63.5,65,6],
 [595,75,-7,62,64,4],[620,73,-6,60,62,3]],float)

if not legacy:
    profile=np.vstack((profile[:-1],[620,72,-6,61.5,63,3],[650,70,-4,60,62,3]))

def hem(a):
    s,c=sin(a),cos(a)
    drop=0 if legacy else 7*abs(s)**14*(1-.8*c)
    return 413-drop+35*max(0,c)**2*(1-.84*abs(s))+13*max(0,-c)**2+3.2*s*max(0,c)+5.4*max(0,sin(2*a))**2*max(0,c)

def upper(a):
    return (587 if legacy else 621)+16*sin(a)-5*cos(a)

def normal(a):
    return np.array([sin(a),-cos(a),0.])

def point(a,z,d=0):
    x,y,w,h,k=cubic(profile,z)
    s,c=sin(a),cos(a)
    x+=w*s+k*max(c,0)**3-4*max(-c,0)**3
    y+=-h*c+abs(s)*(9*max(0,c)**3-5*max(0,-c)**3)
    return np.array([x,y,z])+d*normal(a)

N=160
angles=np.arange(N)*2*pi/N
def section(a):
    lo,hi=hem(a),upper(a)
    b=6.7+.65*max(0,cos(a))**4
    return [(lo,-1.7,2),(lo,.15,1),(lo+.95,1.25,3),(lo+b-1,1.25,1),
      (lo+b,.42,3),(lo+b+.28,-.35,2),(lo+b+1,0,0)]+[
      (z,0,0) for z in np.linspace(lo+b+1,hi-6,51)[1:]]+[
      (hi-5,.7,1),(hi-1,.7,1),(hi,0,3),(hi,-2.1,2),(hi-1,-2.6,2)]+[
      (z,-2.6,2) for z in np.linspace(hi-1,lo+1,23)[1:]]
sections=[section(a) for a in angles]
M=len(sections[0])
verts=[point(a,z,d) for a,rows in zip(angles,sections) for z,d,_ in rows]
faces=[]
colors=[]
sharp=[]
for i in range(N):
    p,q=i*M,((i+1)%N)*M
    for j in range(M):
        k=(j+1)%M
        faces.append((p+j,q+j,q+k,p+k))
        colors.append(sections[i][k][2])
        if j<=6 or 56<=j<=61:
            sharp.append((p+j,q+j))
        if i in (0,N//2):
            sharp.append((p+j,p+k))
shell=mesh('Cuisse.Shell.L',verts,faces,colors,sharp)

def tree(o,mat=None):
    m=o.data
    m.calc_loop_triangles()
    ids=[tuple(t.vertices) for t in m.loop_triangles]
    vs=[v.co if mat is None else mat@v.co for v in m.vertices]
    return BVHTree.FromPolygons(vs,ids,all_triangles=True),ids

surface,idx=tree(shell)
assert not any(not set(idx[i])&set(idx[j]) for i,j in surface.overlap(surface))
def unit(p):
    return p/np.linalg.norm(p)
def ribbon(name,coords,width):
    points=[]
    normals=[]
    for a,z in coords:
        n=normal(a)
        p,v,_,_=surface.ray_cast(Vector(point(a,z,5)*.001),Vector(-n),.01)
        assert p is not None and v.dot(Vector(n))>.4,(name,a,z,v)
        points.append(np.array(p)*1000)
        normals.append(np.array(v) if abs(sin(a))>1e-5 else n)
    faces=[]
    colors=[]
    verts=[]
    for j,(p,n,t) in enumerate(zip(points,normals,np.gradient(points,axis=0))):
        x=unit(np.cross(t,n))
        w=width*(.84+.16*sin(pi*j/(len(points)-1)))
        for u,v in [(-.56,-.15),(-.44,.26),(0,.51),(.44,.26),(.56,-.15)]:
            verts.append(p+x*u*w+n*v)
        if j:
            for i in range(4):
                k=(j-1)*5+i
                faces.append((k,k+1,k+6,k+5))
                colors.append([2,1,1,2][i])
    return mesh(name,verts,faces,colors)

# Branches fan out from the knee chevron. The rear panel has a quiet spine.
for a,label in [(0,'Front'),(pi,'Rear')]:
    ribbon('Cuisse.'+label,[(a,z) for z in np.linspace(hem(a)+8.5,upper(a)-5,85)],3.15)
for side in (-1,1):
    for i,(start,end,bend,width) in enumerate([
        (.06,.60,.75,1.39),(.142,.89,.78,1.27),(.245,.96,.78,1.18),
        (1.13,1.04,.77,1.0),(1.22,1.19,.85,1.39),(1.31,1.55,.68,1.3),
        (1.41,2.09,.84,1.13),(2.56,2.17,.72,1.06),(2.64,2.38,.8,1.12),
        (2.72,2.61,.77,.98)]):
        if not legacy and 3<=i<=6:
            continue
        if not legacy:
            end=end*.865 if i<3 else pi-(pi-end)*.86
        path=[]
        for f in np.linspace(0,1,94):
            u=f-bend*sin(2*pi*f)/(2*pi)
            if 3<=i<=6:
                u=f*f*(3-2*f)
            a=start+(end-start)*u
            if 3<=i<=6:
                a-=(.12 if i<6 else .05)*sin(pi*f)
            if i>=7:
                a+=.14*sin(pi*f)*np.exp(-((f-.18)/.29)**2)
            a*=side
            z=(hem(start*side)+8.6)*(1-f)+(upper(end*side)-5)*f
            path.append((a,z))
        ribbon(f'Cuisse.Filigree.{side}.{i}',path,width*1.23)

# Recessed flexible backing bridging the two rigid shells.
rows=[]
for z in np.linspace(323,482,125):
    x,y,w,h,k=cubic(profile,max(395,z))
    t=np.clip((z-339)/74,0,1)
    s=t*t*(3-2*t)
    row=[]
    for a in angles:
        fold=(0.75*sin((z-340)*.7+1.4*sin(a))+.4*sin(z*1.25))*max(0,-cos(a))**.6
        r=fold*min(1,max(0,(440-z)/15))
        p=point(a,max(z,395),-6)
        p[2]=z
        p=(1-s)*np.array([104+32*sin(a),12-32*cos(a),z])+s*p
        row.append(p+normal(a)*r)
    rows.append(row)
faces=[(i*N+j,i*N+(j+1)%N,(i+1)*N+(j+1)%N,(i+1)*N+j)
       for i in range(len(rows)-1) for j in range(N)]
lining=mesh('Cuisse.Flex.L',np.array(rows).reshape(-1,3),faces,[2]*len(faces))
leather=mats[2].copy()
leather.name='Cuisse | dark lining'
leather.node_tree.nodes.get('Principled BSDF').inputs['Roughness'].default_value=.68
leather.node_tree.nodes.get('Principled BSDF').inputs['Metallic'].default_value=.08
lining.data.materials[2]=leather
for o in group.objects:
    b,ids=tree(o)
    if o!=lining:
        for other in knee.objects:
            hits=b.overlap(tree(other)[0])
            assert not hits,(o.name,other.name,len(hits),[tuple(round(x*1000) for x in o.data.vertices[ids[i][0]].co) for i,j in hits[:3]])
    if o!=shell:
        assert not any(not set(ids[i])&set(ids[j]) for i,j in b.overlap(b)),o.name
print('CHECK static',len(group.objects))
pivot=Vector((.102,.012,.384))
for angle in range(0,91,15):
    mat=Matrix.Translation(pivot)@Matrix.Rotation(angle*pi/180,4,'X')@Matrix.Translation(-pivot)
    hits=surface.overlap(tree(bpy.data.objects['Greave.Shell.L'],mat)[0])
    print('CHECK flex',angle,len(hits))
    assert not hits,(angle,len(hits))
    slide=Vector((0,.021*angle/90,0))
    cap=Matrix.Translation(pivot)@Matrix.Rotation(angle*pi/360,4,'X')@Matrix.Translation(slide-pivot)
    for o in knee.objects:
        assert not surface.overlap(tree(o,cap)[0]),(angle,o.name)

target=Vector((.087,-.008,.495))
cams={}
for name,d in [('Front',(0,-1,0)),('Left',(1,0,0)),('Back',(0,1,0)),('Oblique',(1,-1,0))]:
    cam=cams[name]=bpy.data.objects[name]
    cam.location=target+Vector(d)
    cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.ortho_scale=.30
for o in scene.objects:
    if o.type=='LIGHT':
        o.location+=target-Vector((.146,-.0305,.063))
        o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler()
def render(prefix,views):
    for view in views:
        scene.camera=cams[view]
        scene.render.filepath=str(out/(prefix+'-'+view+'.png'))
        bpy.ops.render.render(write_still=True)
scene.render.resolution_x=640
scene.render.resolution_y=960
scene.cycles.samples=16
scene.camera=cams['Oblique']
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            reg=area.spaces.active.region_3d
            reg.view_location=target
            reg.view_distance=.40
            reg.view_rotation=scene.camera.rotation_euler.to_quaternion()
            reg.view_perspective='ORTHO'
if '--draft' in sys.argv:
    scene.cycles.samples=5
    scene.render.resolution_x=350
    scene.render.resolution_y=525
    render('Draft',cams)
    sys.exit(0)

bpy.ops.wm.save_as_mainfile(filepath=str(out/'Hero1-Cuisse-L.blend'),compress=True)
render('Study',cams)
scene.cycles.samples=6
for collection in [group,boot,knee,shin]:
    collection.hide_render=True
show_original(root, ref)
render('GLB',['Front','Left','Back'])
ref.hide_render=True
for collection in [group,boot,knee,shin]:
    collection.hide_render=False
new=Vector((.107,-.012,.319))
for cam in cams.values():
    cam.location+=new-target
    cam.data.ortho_scale=.69
for o in scene.objects:
    if o.type=='LIGHT':
        o.location+=new-target
        o.rotation_euler=(new-o.location).to_track_quat('-Z','Y').to_euler()
scene.cycles.samples=16
scene.render.resolution_x=620
scene.render.resolution_y=1500
render('Leg',['Front','Oblique','Left'])

page="""<!doctype html><html lang="zh"><meta charset="utf-8"><title>Hero1 左大腿</title>
<style>body{margin:auto;padding:20px;background:#191c21;color:white;font:16px system-ui;max-width:1080px}
section{display:grid;grid-template-columns:repeat(3,1fr);gap:2px;margin:18px auto}
figure{background:#fbf9f8;margin:0}figcaption{padding:11px 16px;background:#30353a;color:#ffedd6}
img,svg{display:block;width:100%}</style><h2>Hero1　/　左大腿甲</h2>
<p>原画按膝位近似配准。原 GLB 与重建版使用同一正交机位。裙甲、手部仅见于参考。</p>"""
art='../../../../../../ref/art-direction/传奇/Ashen%20Pilgrim/Tripo-v5-final-HD/'
if not legacy and (out.parent/'hero1_cuisse/Study-Left.png').is_file():
    page+='<section id="Delta"><figure><figcaption>V5 原画　/　左侧</figcaption><svg viewBox="320 681 292 438"><image href="'+art+'02-left.png" width="933" height="1686"/></svg></figure><figure><figcaption>修改前</figcaption><img src="../hero1_cuisse/Study-Left.png"></figure><figure><figcaption>修改后</figcaption><img src="Study-Left.png"></figure></section>'
for v,label,file,w,h,box in [('Front','正面','01-front',941,1672,'429 696 284 426'),
    ('Left','左侧','02-left',933,1686,'320 681 292 438'),('Back','背面','04-back',933,1686,'210 702 288 432')]:
    page+=f'<section id="{v}"><figure><figcaption>V5 原画　/　{label}</figcaption><svg viewBox="{box}"><image href="{art}{file}.png" width="{w}" height="{h}"/></svg></figure>'
    for key,title in [('GLB','原 GLB'),('Study','左大腿甲')]:
        path=f'{key}-{v}.png'
        page+=f'<figure><figcaption>{title}　/　{label}</figcaption><a href="{path}"><img src="{path}"></a></figure>'
    page+='</section>'
page+='<section id="Whole">'
for v,title in [('Front','正面'),('Oblique','左前方'),('Left','外侧')]:
    page+=f'<figure><figcaption>左腿　/　{title}</figcaption><a href="Leg-{v}.png"><img src="Leg-{v}.png"></a></figure>'
(out/'review.html').write_text(page+'</section>',encoding='utf8')
