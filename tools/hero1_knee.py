"""Run in Blender background from repo root. Outputs a standalone Hero1 left knee surface study."""
from pathlib import Path
import math
import csv
import bpy
import numpy as np
from mathutils import Vector

root = Path(__file__).resolve().parents[1]
import sys
loft = '--loft' in sys.argv
out = root / ('assets/models/production/hero1/work/hero1_knee_loft' if loft else 'assets/models/production/hero1/work/hero1_knee_fit')
out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
source = root / 'assets/models/Ledenary/Hero1/16ba05a3-90a0-44dc-97d7-5a598770106e_0.glb'
bpy.ops.import_scene.gltf(filepath=str(source))
old = max((o for o in scene.objects if o.type == 'MESH'), key=lambda o: len(o.data.vertices))
mesh = old.data
v = np.empty((len(mesh.vertices), 3), np.float32)
mesh.vertices.foreach_get('co', v.ravel())
mat = np.asarray(old.matrix_world)
v = v @ mat[:3, :3].T + mat[:3, 3]
print(v.min(0), v.max(0))
faces = np.empty((len(mesh.polygons), 3), np.int32)

mesh.polygons.foreach_get('vertices',faces.ravel())
from mathutils.bvhtree import BVHTree
mask = ((v[:,0]>.025)&(v[:,0]<.175)&(v[:,1]<.044)&(v[:,2]>.285)&(v[:,2]<.46))
sub = faces[mask[faces].all(1)]
ids, rev = np.unique(sub,return_inverse=True)
tree = BVHTree.FromPolygons(v[ids].tolist(),rev.reshape(-1,3).tolist(),all_triangles=True)

# Source landmarks traced in the fixed front orthographic frame. One pixel is
# .18/800 scene units. The upper trim, wings and underplate are separate parts.
scale = .18/800
def point(x,y):
    return Vector((.1+(x-400)*scale,-.115,.38+(400-y)*scale))
def cast(x,y):
    hit, normal, index, distance = tree.ray_cast(point(x,y),(0,1,0),.109)
    if hit is None:
        raise ValueError((x,y))
    return np.array(hit)
def project(p):
    return np.array([400+(p[0]-.1)/scale,400+(.38-p[2])/scale])
# Each row is a measured path from the central fold to the rim.
paths = [
  [[(399,165),(367,196),(326,239),(285,281),(249,317),(216,345)],
   [(399,165),(439,201),(482,235),(520,264),(558,291),(588,311)]],
  [[(420,424),(383,416),(333,404),(283,386),(242,366),(216,348)],
   [(420,424),(460,408),(500,390),(537,367),(567,338),(588,314)]],
  [[(436,609),(399,585),(358,555),(319,528),(287,505),(268,487)],
   [(436,609),(459,585),(489,546),(512,511),(531,472),(548,446)]]]
def track(i,s):
    p = np.array(paths[i][int(s>0)])
    return np.array([np.interp(abs(s)*5,np.arange(6),c) for c in p.T])

# Preserve the independently measured ridge direction on each half.
def layout(u,t):
    i = 0 if t<=0 else 1
    frac = t-i+1
    p = track(i,u)*(1-frac)+track(i+1,u)*frac
    if t>0:
        # The lower seam arcs inwards near both wing roots.
        if u>0:
            # Locate the steep, nearly edge-on wall in the side projection too.
            # A small horizontal front-view error here skips the wing junction.
            z = 314+t*132
            px = np.interp(z,[314,320,330,340,350,360,370,380,390,400,410,420,430,440,446],
                            [588,589,586,582,578,574,570,567,564,561,558,555,552,549,548])
            p[0] += (px-(588-40*t))*u**4
        else:
            p[0] += 2.1*math.sin(t*math.pi)*abs(u)**4
    return p

us = np.r_[.009,.023,.042,.054,.072,np.arange(1,10)/10,.95,.98,1.]
us = np.r_[-us[::-1],0,us]
ts = np.array([-1,-.93,-.82,-.69,-.56,-.43,-.30,-.18,-.09,-.035,0,.04,.12,.23,.34,.45,.56,.67,.78,.88,.96,1])
grid = np.array([[cast(*layout(u,t)) for u in us] for t in ts])
# The outside return is nearly parallel to the front ray. Read the side projection
# directly at the measured seam instead of snapping to the nearer side wing.
for i,t in enumerate(ts):
    if t < 0:
        continue
    y = 314+132*t
    side = np.interp(y,[314,330,364,405,446],[415,419,422,427,433])
    start = grid[i,-1].copy()
    start[1] = -.026+(side-400)*scale
    # Preserve the front seam X. The second view constrains depth only.
    grid[i,-1]=start

center=len(us)//2
# Fair across the broken ridges on the generated mesh. Keep the landmarks pinned.
for i,t in enumerate(ts):
    for j,u in enumerate(us):
        x,y=layout(u,t)
        defect = (329<x<391 and 222<y<389) or (359<x<466 and 473<y<565)
        if defect and abs(u)>.075:
            ys=[cast(x,y+dy)[1] for dy in [-14,-9,9,14]]
            grid[i,j,1]=np.median(ys)
# Replace the source's central highlight with a physical, recessed steel channel.
for i,t in enumerate(ts):
    row=grid[i]
    taper=min(1,.45+(1-abs(t))*4)

    for j in range(center-2,center+3):
        w=(us[j]+.042)/.084
        lip_y = [np.interp(row[j,2],c[::-1,2],c[::-1,1]) for c in (grid[:,center-3],grid[:,center+3])]
        row[j,1]=(1-w)*lip_y[0]+w*lip_y[1]+taper*[.00064,.00116,.00123,.00116,.00064][j-center+2]

ridge = 10
if loft:
    sys.path.insert(0, str(root / 'tools'))
    from hero1_loft import build
    grid, ridge, network = build(grid, us, ts, scale)
    center = grid.shape[1] // 2
    ts = range(len(grid))
n=grid.shape[1]
quads=[(i*n+j,i*n+j+1,(i-1)*n+j+1,(i-1)*n+j)
       for i in range(1,len(ts)) for j in range(n-1)]
def collection(name):
    group=bpy.data.collections.new(name)
    scene.collection.children.link(group)
    return group
reference=collection('01 | GLB')
surface=collection('02 | Left knee')
guides=collection('03 | Inspection')
for obj in list(scene.objects):
    for col in list(obj.users_collection):
        col.objects.unlink(obj)
    reference.objects.link(obj)
m=bpy.data.meshes.new('Knee shell | fitted quads')
m.from_pydata(grid.reshape(-1,3).tolist(),[],quads)
assert not m.validate()
m.update()
cap=bpy.data.objects.new('Knee.Cap.L',m)
surface.objects.link(cap)
assert min(-p.normal.y for p in m.polygons)>0, 'Folded face in projection'
for p in m.polygons:
    p.use_smooth=True
for e in m.edges:
    a,b=e.vertices
    if (a%n==b%n and abs(a%n-center)==3) or (a//n==b//n==ridge):
        e.use_edge_sharp=True
for label,columns in [('Groove floor',[center]),('Lips',[center-3,center+3]),('Boundary',[0,n-1])]:
    cap.vertex_groups.new(name=label).add([i*n+j for i in range(len(ts)) for j in columns],1,'REPLACE')
def material(name,color,glow=False):
    mat=bpy.data.materials.new(name)
    mat.diffuse_color=(*color,1)
    if not mat.node_tree:
        mat.use_nodes=True
    shader=mat.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value=mat.diffuse_color
    shader.inputs['Roughness'].default_value=.47
    if glow:
        shader.inputs['Emission Color'].default_value=mat.diffuse_color
        shader.inputs['Emission Strength'].default_value=1.2
    return mat
clay=material('Neutral steel',(.32,.35,.38))
m.materials.append(clay)
def curves(name,lines,width,color):
    data=bpy.data.curves.new(name,'CURVE')
    data.dimensions='3D'
    data.bevel_depth=width
    data.bevel_resolution=1
    for line in lines:
        spline=data.splines.new('POLY')
        spline.points.add(len(line)-1)
        for p,pos in zip(spline.points,line):
            p.co=(*pos,1)
    obj=bpy.data.objects.new(name,data)
    guides.objects.link(obj)
    data.materials.append(material(name,color,True))
    return obj
curves('Boundary',[grid[0],grid[-1],grid[:,0],grid[:,-1]],.00035,(.0,.85,1))
curves('Ridge',[grid[ridge]],.00024,(.02,.8,1))
curves('Channel',[grid[:,center-3],grid[:,center+3]],.00019,(.015,.5,.85))
if loft:
    for name, lines in network.items():
        curves(name,lines,.00010,(.02,.55,.72))
else:
    curves('Quads',[grid[i] for i in [3,6,8,12,14,16,18,20]]+
           [grid[:,j] for j in range(2,n-1,2) if abs(j-center)>4],.000092,(.02,.46,.62))


# Area-distributed samples on triangulated faces and an independent dense
# sample of the corresponding visible GLB patch in the same projection.
m.calc_loop_triangles()
indices=np.array([tuple(f.vertices) for f in m.loop_triangles])
verts=grid.reshape(-1,3)
fitted=BVHTree.FromPolygons(verts.tolist(),indices.tolist(),all_triangles=True)
rng=np.random.default_rng(42)
tri=verts[indices]
areas=np.linalg.norm(np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0]),axis=1)
samples=rng.choice(len(areas),20000,p=areas/areas.sum())
sample_pts=(tri[samples]*rng.dirichlet([1,1,1],len(samples))[:,:,None]).sum(1)
def errors(points,other):
    d=np.array([other.find_nearest(p)[3] for p in points])
    return [*np.percentile(d,[50,95,100]),*points[d.argmax()]]
back=[]
for x in np.arange(215,590,1.75):
    for y in np.arange(165,609,1.75):
        if fitted.ray_cast(point(x,y),(0,1,0),.109)[0] is not None:
            back.append(cast(x,y))
with (out/'deviation.csv').open('w',newline='') as f:
    w=csv.writer(f)
    w.writerow(['direction','samples','median','p95','max','x_max','y_max','z_max'])
    for name,pts,other in [('surface_to_glb',sample_pts,tree),('glb_to_surface',np.array(back),fitted)]:
        stats=errors(pts,other)
        print(name,len(pts),np.round(stats,7))
        w.writerow([name,len(pts),*stats])
print('bounds',np.ptp(verts,axis=0),'nose',verts[verts[:,1].argmin()])
# True horizontal sections through the evaluated triangle faces.
profiles=[]
for z in [.409,.3745,.352]:
    path=[]
    for j in range(center-6,center+7):
        col=grid[:,j]
        x=np.interp(z,col[::-1,2],col[::-1,0])
        y=np.interp(z,col[::-1,2],col[::-1,1])
        path.append([x,y])
    profile=np.array(path)
    left,floor,right=profile[[3,6,9]]
    depth=floor[1]-np.interp(floor[0],[left[0],right[0]],[left[1],right[1]])
    print('section',z,'width',right[0]-left[0],'depth',depth)
    assert depth>.0006
    profiles.append((z,profile,depth))
np.savetxt(out/'section.csv',np.array([[z,x,y] for z,p,_ in profiles for x,y in p]),delimiter=',',header='z,x,y',comments='')

# Compare the projected longitudinal feature with the central source ridge.
levels=np.array([200,245,315,380,424,460,500,570])
ref_x=[]
cap_x=[]
for h in levels:
    expected=np.interp(h,[165,424,609],[399,420,436])
    ref_x.append(min(np.arange(expected-6,expected+6,.25),key=lambda x:cast(x,h)[1]))
    axis=np.array([project(p) for p in grid[:,center]])
    cap_x.append(np.interp(h,axis[:,1],axis[:,0]))
def tilt(x):
    return math.degrees(math.atan(np.polyfit(levels,x,1)[0]))
print('angles',tilt(ref_x),tilt(cap_x),ref_x,cap_x)
with (out/'axis.csv').open('w',newline='') as f:
    w=csv.writer(f)
    w.writerow(['image_y','glb_feature_x','slot_center_x'])
    w.writerows(zip(levels,ref_x,cap_x))
assert abs(tilt(ref_x)-tilt(cap_x))<1
assert all(len(f.vertices)==4 for f in m.polygons)
assert not any(a!=b for a,b in fitted.overlap(fitted) if not set(indices[a]).intersection(indices[b]))
assert np.allclose(cap.matrix_world,np.eye(4))
assert np.allclose(old.matrix_world,mat)
assert not any('Crest' in ob.name for ob in surface.objects)

scene.render.engine='CYCLES'
scene.cycles.samples=6
scene.cycles.use_denoising=True
scene.cycles.max_bounces=2
scene.render.resolution_x=scene.render.resolution_y=800
scene.render.resolution_percentage=100
scene.world=bpy.data.worlds.new('Studio')
scene.world.color=(.42,)*3
target=Vector((.100,-.026,.38))
for pos,power in [((.48,-.62,.95),18),((-.45,.24,.76),12),((-.35,-.55,.21),6)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    l=bpy.context.object
    l.rotation_euler=(target-l.location).to_track_quat('-Z','Y').to_euler()
    l.data.energy=power
    l.data.size=.46
cams={}
for name,d in [('Front',(0,-1,0)),('Left',(1,0,0)),('Oblique',(1,-1,0))]:
    bpy.ops.object.camera_add(location=target+Vector(d))
    c=cams[name]=bpy.context.object
    c.name=name
    c.rotation_euler=(target-c.location).to_track_quat('-Z','Y').to_euler()
    c.data.type='ORTHO'
    c.data.ortho_scale=.18
    c.data.clip_start=.01
def render(label):
    for name,c in cams.items():
        scene.camera=c
        scene.render.filepath=str(out/(label+'-'+name+'.png'))
        bpy.ops.render.render(write_still=True)

scene.camera=cams['Front']
bpy.ops.object.select_all(action='DESELECT')
bpy.context.view_layer.objects.active=cap
guides.hide_render=guides.hide_viewport=True
reference.hide_render=reference.hide_viewport=True
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            space=area.spaces.active
            space.region_3d.view_location=Vector((.10,-.05,.38))
            space.region_3d.view_distance=.23
            space.region_3d.view_rotation=cams['Front'].rotation_euler.to_quaternion()
            space.region_3d.view_perspective='ORTHO'
            space.overlay.show_overlays=False
            space.shading.color_type='MATERIAL'
            space.shading.show_cavity=True
            space.shading.cavity_type='WORLD'
bpy.ops.wm.save_as_mainfile(filepath=str(out/'Hero1-Knee-L.blend'),compress=True)
scene.cycles.samples=14
lights=[o for o in scene.objects if o.type=='LIGHT']
prev=[(o.data.energy,o.data.size) for o in lights]
for light in lights:
    light.data.energy=18 if light.location.x<0 and light.location.y<0 else 1
    light.data.size=.23
scene.world.color=(.12,)*3
render('Clay')
c=scene.camera=cams['Front']
c.data.ortho_scale=.045
c.location.x=.104
scene.render.filepath=str(out/'Channel.png')
bpy.ops.render.render(write_still=True)
c.location.x=.10
c.data.ortho_scale=.18
scene.world.color=(.42,)*3
for light,(energy,size) in zip(lights,prev):
    light.data.energy=energy
    light.data.size=size
scene.cycles.samples=6
reference.hide_render=reference.hide_viewport=False
surface.hide_render=True
render("Source")
surface.hide_render=False
guides.hide_render=guides.hide_viewport=False

scene.render.film_transparent=True
base_layer=scene.view_layers[0]
base_layer.name='Original'
fit_layer=scene.view_layers.new('Overlay')
base_layer.layer_collection.children[surface.name].exclude=True
base_layer.layer_collection.children[guides.name].exclude=True
fit_layer.layer_collection.children[reference.name].exclude=True
group=bpy.data.node_groups.new('World aligned comparison','CompositorNodeTree')
scene.compositing_node_group=group
group.interface.new_socket(name='Image',in_out='OUTPUT',socket_type='NodeSocketColor')
def node(kind,x,y):
    ob=group.nodes.new(kind)
    ob.location=(x,y)
    return ob
src=node('CompositorNodeRLayers',-500,400)
src.layer=base_layer.name
fit=node('CompositorNodeRLayers',-500,0)
fit.layer=fit_layer.name
mix=node('CompositorNodeAlphaOver',-160,240)
mix.inputs['Factor'].default_value=.56
group.links.new(src.outputs[0],mix.inputs['Background'])
group.links.new(fit.outputs[0],mix.inputs['Foreground'])
back=node('CompositorNodeAlphaOver',90,240)
back.inputs['Background'].default_value=(.04,.046,.055,1)
group.links.new(mix.outputs[0],back.inputs['Foreground'])
group.links.new(back.outputs[0],node('NodeGroupOutput',315,240).inputs[0])
m.materials[0]=material('Overlay tint',(.01,.28,.40))
render('Overlay')

# Review page uses the rendered projections without rescaling one model independently.
page = ["""<!doctype html><html lang="zh"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Hero1 · 左膝主甲复核</title><style>
body{background:#13181e;color:#efece4;font:16px/1.65 system-ui;margin:auto;padding:3vw;max-width:1280px}header{color:#79dfea;letter-spacing:.13em}
h1,h2{line-height:1.3;margin:20px 0 10px}p{color:#c2cbd4}section{display:grid;grid-template-columns:repeat(3,1fr);gap:10px}
figure{margin:0}img,svg{display:block;width:100%;border-radius:5px}figcaption{padding:6px 0}
b,a{color:#7de0ec}article{background:#212c35;padding:16px}svg{background:#141c24}small{color:#b2c1ce}
@media(max-width:700px){section{grid-template-columns:1fr}body{padding:16px}}
</style><header>HERO1　/　LEFT KNEE　01</header><h1>左膝主甲 · 原位叠加</h1>
<p>蓝色为新主甲，细线标示部分边环。金色、侧翼、下层护片和旧网格裂痕来自原 GLB。点击图片查看原尺寸。每组共用正交相机，画幅宽度为 0.18 个 Blender 单位。</p>"""]
if loft:
    art = '../../../../../../ref/art-direction/传奇/Ashen%20Pilgrim/Tripo-v5-final-HD/'
    page.append('<h2>V5 原画与主甲</h2><p>原画仅作造型参考，局部放大展示。下方原 GLB 和灰模使用相同的世界坐标。</p>')
    for file,view,box,w,h in [('01-front','Front','478 952 240 240',941,1672),
                              ('02-left','Left','334 953 240 240',933,1686)]:
        page.append(f"""<section><figure><figcaption>V5 · {view}</figcaption>
        <svg viewBox="{box}" style="overflow:hidden"><image href="{art}{file}.png" width="{w}" height="{h}"/></svg></figure>
        <figure><figcaption>主甲 · 曲面重建</figcaption><img src="Clay-{view}.png"></figure>
        <figure><figcaption>主甲 · 上一版贴面</figcaption><img src="../hero1_knee_fit/Clay-{view}.png"></figure></section>""")
for key,title in [('Front','正面'),('Left','角色左侧'),('Oblique','左前方 45°')]:
    page.append(f'<h2>{title}</h2><section>')
    for prefix,label in [('Source','原 GLB'),('Overlay','原位叠加 · 56%'),('Clay','独立灰模 · 掠射光')]:
        path=f'{prefix}-{key}.png'
        page.append(f'<figure><figcaption>{label}</figcaption><a href="{path}"><img alt="{title} {label}" src="{path}"></a></figure>')
    page.append('</section>')
page.append('<h2>凹槽横剖面</h2><p>图中上方朝前，虚线连接槽唇，实线为横截面沿网格纵边的采样。蓝色竖线表示沿 Y 方向的下沉深度。横纵等比例。</p><section>')
for z,p,d in profiles:
    xy=(p-p[6])*32000+[160,101]
    pts=' '.join(f'{x:.2f},{y:.2f}' for x,y in xy)
    l,r=xy[3],xy[9]
    page.append(f"""<article><b>Z = {z:g}</b>
    <svg viewBox="0 0 320 190"><path d="M{l[0]},{l[1]} L{r[0]},{r[1]}" stroke="#e9b95f" stroke-dasharray="5 4"/>
    <polyline points="{pts}" fill="none" stroke="#e6ebee" stroke-width="2.5"/>
    <path d="M160,101 v{-d*32000}" stroke="#57e1fa" stroke-width="3"/></svg>
    口宽 {p[9,0]-p[3,0]:.5f}　深 {d:.5f}</article>""")
page.append(f"""</section><p><a href="Channel.png">槽口近照</a>　<a href="section.csv">剖面数据</a>　<a href="axis.csv">朝向测点</a>　<a href="deviation.csv">双向误差</a></p>
<h2>量测口径</h2><p>世界坐标包围尺寸 X / Y / Z 为 {' / '.join(f'{val:.5f}' for val in np.ptp(verts,axis=0))}。八个高度拟合的正面纵线偏角为原件 {tilt(ref_x):.2f}°、新件 {tilt(cap_x):.2f}°。原件沿中线邻域取最前点，新件取槽底中心。</p>
<p>新件按面积采样，原件按主甲正面可见范围均匀采样。统计包括主动下沉的槽底及跨过裂口的修补面，侧翼与包边不在本轮范围。尺寸单位均为 Blender 场景单位。</p></html>""")
(out/'review.html').write_text(''.join(page),encoding='utf-8')
