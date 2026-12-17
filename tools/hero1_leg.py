"""Run in Blender background from repo root. Outputs a standalone Hero1 left leg study."""
from pathlib import Path
import math
import csv
import bpy
import numpy as np
from mathutils import Vector

root = Path(__file__).resolve().parents[1]
out = root / 'assets/models/production/hero1/work/hero1_leg_04'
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
mesh.polygons.foreach_get('vertices', faces.ravel())
tri = v[faces]
tri = tri[(tri[:,:,0].max(1)>0) & (tri[:,:,2].min(1)<.65)]
low, high = tri[:,:,2].min(1), tri[:,:,2].max(1)
samples = {}
cuts = {}
for k in range(8, 63, 2):
    h = k / 100
    a = tri[(low<h) & (high>=h)]
    b = a[:, [1,2,0]]
    mask = (a[:,:,2]<h) != (b[:,:,2]<h)
    p, q = a[mask], b[mask]
    points = p + (q-p)*((h-p[:,2])/(q[:,2]-p[:,2]))[:,None]
    segments = points.reshape(-1, 2, 3)
    cuts[k] = segments[(segments[:,:,0].min(1)>.004) & (segments[:,:,0].max(1)<.179)]
    points = points[(points[:,0]>.004) & (points[:,0]<.179)]
    lo, hi = points.min(0), points.max(0)
    samples[k] = (*((lo[:2]+hi[:2])/2), *((hi[:2]-lo[:2])/2))
    print(k, np.round(np.array(samples[k])*1000,1))

with (out/'sections.csv').open('w', newline='') as f:
    writer = csv.writer(f)
    writer.writerow(['height','center_x','center_y','width','depth'])
    for k,(x,y,w,d) in samples.items():
        writer.writerow([k/100,x,y,2*w,2*d])


def collection(name):
    c = bpy.data.collections.new(name)
    scene.collection.children.link(c)
    return c


guide = collection('Guides | original sections')
armor = collection('Armor | Leg.L')
ref = collection('Reference | Hero1')
for o in list(scene.objects):
    ref.objects.link(o)
    for c in list(o.users_collection):
        if c != ref:
            c.objects.unlink(o)
ref.hide_render = guide.hide_render = True
ref.hide_viewport = guide.hide_viewport = True
for k, segments in cuts.items():
    m = bpy.data.meshes.new('Section')
    m.from_pydata(segments.reshape(-1,3).tolist(), [(2*i,2*i+1) for i in range(len(segments))], [])
    guide.objects.link(bpy.data.objects.new(f'Slice.L.{k}',m))

kx = samples[36][0]
ky = (samples[32][1]+samples[42][1])/2
for name, pos in [('Knee', (kx,ky,.37)), ('Ankle', (*samples[12][:2],.12))]:
    ob = bpy.data.objects.new(name+'.L.estimated', None)
    ob.location = pos
    ob.empty_display_size = .03
    guide.objects.link(ob)


def finish(name, base, metal, rough, grain):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*base, 1)
    m.metallic, m.roughness = metal, rough
    if not m.node_tree:
        m.use_nodes = True
    nodes, link = m.node_tree.nodes, m.node_tree.links.new
    shader = nodes.get('Principled BSDF')
    shader.inputs['Metallic'].default_value = metal
    shader.inputs['Roughness'].default_value = rough
    def node(kind, x, y):
        n = nodes.new('ShaderNode'+kind)
        n.location = (x, y)
        return n
    coords = node('TexCoord', -1150, 80)
    grain_scale = node('VectorMath', -930, -180)
    grain_scale.operation = 'MULTIPLY'
    grain_scale.inputs[1].default_value = (1, 1, 4)
    link(coords.outputs['Object'], grain_scale.inputs[0])
    fine = node('TexNoise', -710, -200)
    fine.inputs['Scale'].default_value = 610
    link(grain_scale.outputs[0], fine.inputs[0])
    bump = node('Bump', -330, -200)
    bump.inputs['Strength'].default_value = grain
    bump.inputs['Distance'].default_value = .00022
    link(fine.outputs['Fac'], bump.inputs['Height'])
    link(bump.outputs[0], shader.inputs['Normal'])
    cloud = node('TexNoise', -710, 130)
    cloud.inputs['Scale'].default_value = 39
    cloud.inputs['Detail'].default_value = 5
    link(coords.outputs['Object'], cloud.inputs[0])
    tint = node('ValToRGB', -430, 140)
    for e, value in zip(tint.color_ramp.elements, (.67, 1.30)):
        e.color = (*(v*value for v in base), 1)
    link(cloud.outputs['Fac'], tint.inputs[0])
    link(tint.outputs[0], shader.inputs['Base Color'])
    return m


steel = finish('Smoked silver', (.155,.132,.113), .87, .39, .26)
rim = finish('Worn gold', (.72,.366,.118), .89, .285, .13)
cloth = finish('Charcoal weave', (.03,.023,.02), 0, .79, .45)
gray = finish('Check | clay', (.38,.39,.4), 0, .56, 0)


def part(name, rows, closed=True, material=steel, smooth=True, thickness=.002, bevel=.00065):
    n = len(rows[0])
    faces = []
    for i in range(len(rows)-1):
        for j in range(n if closed else n-1):
            a, b = i*n+j, i*n+(j+1)%n
            faces.append((a,b,b+n,a+n))
    m = bpy.data.meshes.new(name)
    m.from_pydata([v for row in rows for v in row],[],faces)
    assert not m.validate()
    m.update()
    o = bpy.data.objects.new(name+'.L', m)
    armor.objects.link(o)
    m.materials.append(material)
    if smooth:
        for p in m.polygons:
            p.use_smooth = True
    if name.startswith('Wing.') and name.endswith('Inset'):
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(m)
        bm.verts.ensure_lookup_table()
        bm.faces.new([bm.verts[i] for i in range(n,2*n)])
        bm.to_mesh(m)
        bm.free()
    if thickness:
        mod = o.modifiers.new('Shell','SOLIDIFY')
        mod.thickness = thickness
        mod.use_even_offset = True
    if bevel:
        mod = o.modifiers.new('Soft edges','BEVEL')
        mod.width = bevel
        mod.segments = 3
        mod.angle_limit = .4
    return o


def edging(name, row, adjacent, center, closed=True, size=.006):
    p, q = np.array(row), np.array(adjacent)
    vec = q-p
    axis = p[:,:2]-center
    p[:,:2] += .0016*axis/np.linalg.norm(axis,axis=1)[:,None]
    inner = p+vec*size/np.linalg.norm(vec,axis=1)[:,None]
    part(name, [p,inner] if vec[:,2].mean()>0 else [inner,p],closed,rim,True,.0022)


def inlay(name, points, widths, normals):
    """Rounded, tapered strip with its edges let into the shell."""
    pts = np.asarray(points)
    normals = np.asarray(normals)
    across = np.cross(np.gradient(pts, axis=0), normals)
    across /= np.linalg.norm(across, axis=1)[:, None]
    rows = []
    for p, side, normal, width in zip(pts, across, normals, widths):
        rows.append([p + width*(a*side + b*normal) for a,b in
                     [(-1,-.095),(-.83,.17),(-.45,.36),(0,.42),(.45,.36),(.83,.17),(1,-.095)]])
    part(name,rows,False,rim,True,.00028,0)


def tracery(name, rows):
    # Evaluate the actual quadrilateral faces instead of projecting freehand curves.
    count = len(rows[0])
    def surface(f, angle):
        t = f*(len(rows)-1)
        i = min(int(t),len(rows)-2)
        a = (angle/math.tau % 1)*count
        j = int(a) % count
        mix = a-int(a)
        u,v = rows[i],rows[i+1]
        cross = u*(1-(t-i)) + v*(t-i)
        pos = cross[j]*(1-mix)+cross[(j+1)%count]*mix
        norm = np.cross(cross[(j+1)%count]-cross[j], v[j]-u[j])
        return pos, norm/np.linalg.norm(norm)
    if name=='Greave':
        # A raised overlapping cuff sweeps down from the wing to the calf.
        band = []
        for t in np.linspace(0,1,10):
            row = []
            for j in range(count):
                angle = math.tau*j/count
                c = math.cos(angle)
                low = .837+.032*c+.044*max(0,c)**2+.042*max(0,-c)*abs(math.sin(angle))
                f = low+(.993-low)*t
                point, normal = surface(f,angle)
                row.append(point+normal*(.0013+.0012*(1-t)))
            band.append(row)
        part('Greave.Collar',band,True,steel,True,.0018,.00042)
        edging('Greave.Collar.Edge',band[0],band[4],samples[30][:2],True,.0048)
    def stroke(label, start, end, angle, width, base=0):
        ts = np.linspace(0,1,95)
        points, normals = zip(*(surface(start+(end-start)*t,base+angle*t*t*(2.86-1.86*t)) for t in ts))
        widths = width*(1-.93*ts**1.6) if angle else np.full(len(ts),width)
        if not angle:
            normals = [np.array([0, -1 if base==0 else 1, 0])]*len(ts)
        inlay(name+'.'+label,points,widths,normals)
    stroke('Crest',.013,.881 if name=='Greave' else .985,0,.00172)
    stroke('Spine',.012,.99,0,.00113,math.pi)
    thigh = name=='Cuisse'
    pattern = [(.29,.96,.73),(.147,.91,1.23),(.06,.84,1.91),(.022,.75,2.63)] if thigh else [
        (.49,.954,.50),(.40,.925,1.04),(.33,.89,1.49),(.26,.85,2.06)]
    for sign, side in [(-1,'Medial'),(1,'Lateral')]:
        for idx,(start,end,angle) in enumerate(pattern):
            stroke(side+str(idx),start,end,sign*angle,.00104)
        if thigh:
            stroke('Rear'+side,.21,.93,-sign*.37,.00078,math.pi)
        else:
            stroke('Side'+side,.025,.93,sign*.28,.00072,sign*1.79)


def shell(name, specs):
    rows = []
    for k, sx, sy, dy, front, back in specs:
        x,y,w,d = samples[k]
        row = []
        for j in range(96):
            angle = math.tau*j/96
            s,c = math.sin(angle),math.cos(angle)
            ridge = max(0,1-abs(s)*4)*max(0,c)
            z = k/100 + (front if c>0 else back)*max(0,1-abs(s))**1.15
            if name=='Cuisse':
                z += .017*max(0,1-(k-40)/10)
            row.append((x+w*sx*s,y+dy-d*sy*(c+.085*ridge),z))
        rows.append(row)
    # Smooth measured centers along the shaft without rounding the V-shaped openings.
    rows = np.array(rows)
    for _ in range(3):
        rows[1:-1,:,:2] = .25*rows[:-2,:,:2]+.5*rows[1:-1,:,:2]+.25*rows[2:,:,:2]
    # Subdivide only along the shaft to keep the center crease and cutouts.
    for _ in range(2):
        dense = np.empty((2*len(rows)-1,len(rows[0]),3))
        dense[::2] = rows
        dense[1::2] = (rows[1:]+rows[:-1])/2
        dense[2:-2:2] = (rows[:-2]+6*rows[1:-1]+rows[2:])/8
        rows = dense
    part(name,rows)
    tracery(name,rows)
    for i,j,label in [(0,1,'Lower'),(-1,-2,'Upper')]:
        edging(name+'.'+label,rows[i],rows[j*4 if j>0 else -5],samples[specs[i][0]][:2])


shell('Greave',[
    (8,1,1.26,0,.041,.022),(10,1.1,1,.001,.031,.018),
    (12,1.13,1.05,0,.018,.012),(14,1.08,1.06,0,.006,0),
    (16,1.08,1.04,0,0,0),(18,1.06,1.04,0,0,0),
    (20,1.04,1.04,0,0,0),(22,1.02,1.04,0,0,0),
    (24,1,1,0,0,0),(26,.98,1,-.003,0,0),
    (28,.95,1,-.006,0,0),(30,.92,.86,.005,.006,0),
    (32,.85,.82,.003,.014,0),(34,.91,.75,.006,.012,.001)])
shell('Cuisse',[
    (40,.83,.94,.009,.030,.001),(42,1.04,.97,.005,.025,.001),
    (44,1.03,1,.002,.017,0),(46,.98,1.04,0,.014,0),
    (48,.97,1,0,.007,0),(50,.98,1,0,0,0),
    (52,1,1,0,0,0),(54,.95,1,0,0,0),
    (56,.99,1,0,0,0),(58,.99,.96,0,0,0)])
# Soft sleeve follows the inside of both cuffs.
sleeve = []
for h in np.linspace(.317,.459,66):
    x = np.interp(h,[.317,.37,.435],[samples[32][0],kx,samples[44][0]])
    y = np.interp(h,[.317,.37,.435],[.007,.003,-.011])
    row = []
    for angle in np.linspace(0,math.tau,64,endpoint=False):
        r = .0335 + .00094*math.sin(495*h+1.9*math.sin(angle)+.7*math.sin(140*h))
        row.append((x+r*math.sin(angle),y-r*math.cos(angle),h))
    sleeve.append(row)
part('Knee.Lining',sleeve,material=cloth)


def shield(name, profiles):
    # The steel itself turns inward along the centerline. Do not bridge this
    # recess with a decorative strip. Leave ungrooved seats at the gold rims.
    top = name=='Knee.Cap'
    flank = np.r_[.008,.019,.034,.046,np.sin(np.linspace(.065,math.pi/2,32))]
    ts = np.r_[-flank[::-1],0,flank]
    rows = []
    for z, depth, width, edge_y, edge_z, cut in profiles:
        row = []
        for t in ts:
            u = abs(t)
            sag = 1-math.sqrt(max(0,1-u*u))
            height = z+(edge_z-z)*(.74*u+.26*sag)
            x = kx-(height-.37)*.14+width*t
            y = -depth+(edge_y+depth)*(.18*u+.82*sag)
            y += cut*np.interp(u,[0,.008,.019,.034,.046],[1,.95,.62,.065,0])
            row.append((x,y,height))
        rows.append(row)
    rows = np.array(rows)
    mid = len(ts)//2
    floor = rows[:,mid,1]
    lip = rows[:,mid+4,1]
    assert (floor-lip).max()>.001, 'Missing recessed channel'
    part(name,rows,False,steel,True,.00072,0)
    for i,j,label in [(0,1,'Lower'),(-1,-2,'Upper')]:
        if label=='Upper' and not top:
            continue
        edging(name+'.'+label,rows[i],rows[j],(kx,ky),False,.0048)
    edge = rows[-1 if top else 0]
    falloff = 1-ts**2
    folded = edge.copy()
    folded[:,1] += .0005+(.0027*falloff**3 if top else .0013*falloff**9)
    folded[:,2] += -.0005 if top else .0006
    part(name+'.Return',[edge,folded] if top else [folded,edge],False,rim,True,.00066,.0002)
    return rows


shield('Knee.Underlap',[
    (.313,.043,.042,-.001,.363,0),
    (.32,.046,.042,-.001,.367,.0016),
    (.34,.051,.041,-.002,.376,.0017),
    (.349,.052,.041,-.003,.379,.0017)])
cap = shield('Knee.Cap',[
    (.332,.055,.043,-.004,.369,0),
    (.340,.057,.043,-.004,.373,.0017),
    (.369,.063,.044,-.005,.39,.0017),
    (.384,.067,.046,-.005,.402,.0017),
    (.386,.0675,.046,-.005,.404,.0017),
    (.388,.0668,.046,-.005,.405,.0017),
    (.413,.062,.047,-.005,.407,.0017),
    (.437,.063,.047,-.004,.410,.0017),
    (.445,.064,.047,-.004,.413,0)])
for sign, label in [(1,'Outer'),(-1,'Inner')]:
    border = list(cap[[0,2,4,8], -1 if sign>0 else 0])
    for y,z in [(.007,.414),(.020,.395),(.013,.37),(.001,.364)]:
        border.append([kx-(z-.37)*.14+sign*.043,y,z])
    border = np.asarray(border)
    if sign>0:
        border = border[::-1]
    # Keep the raised lip uniform around the tall asymmetric outline.
    center = np.array([kx+sign*.0478,.006,.391])
    border[:,0] = kx-(border[:,2]-.37)*.14+sign*.0466
    def wing_loop(scale, relief):
        loop = center+(border-center)*np.array([1,scale,1-(1-scale)*.58])
        loop[:,0] = kx-(loop[:,2]-.37)*.14+sign*(.0466+relief)
        return loop
    bevel = wing_loop(.957,.00075)
    ring = wing_loop(.765,.00092)
    inner = wing_loop(.71,.00021)
    part('Wing.'+label,[border,bevel,ring,inner],True,rim,False,.0014,.00024)
    part('Wing.'+label+'.Inset',[inner,wing_loop(.068,.0011)],True,steel,False,.0016,.00026)

scene.render.engine = 'CYCLES'
scene.cycles.samples = 8
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 2
scene.render.resolution_x,scene.render.resolution_y = 400,1000
scene.render.resolution_percentage = 100
scene.world = bpy.data.worlds.new('Studio')
scene.world.color = (.47,.44,.42)
target = Vector((.108,0,.33))
for pos,power in [((.48,-.62,.95),24),((-.45,.24,.76),14),((-.35,-.55,.21),6)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    l = bpy.context.object
    l.rotation_euler = (target-l.location).to_track_quat('-Z','Y').to_euler()
    l.data.energy = power
    l.data.size = .46
cams = {}
for name,direction in [('Front',(0,-1,0)),('Left',(1,0,0)),('Back',(0,1,0)),('Oblique',(1,-1,0))]:
    bpy.ops.object.camera_add(location=target+Vector(direction))
    c = cams[name] = bpy.context.object
    c.name = name
    c.rotation_euler = (target-c.location).to_track_quat('-Z','Y').to_euler()
    c.data.type = 'ORTHO'
    c.data.ortho_scale = .55
    c.data.clip_start = .01
bg = scene.world
if not bg.node_tree:
    bg.use_nodes = True
nodes = bg.node_tree.nodes
mix = nodes.new('ShaderNodeMixRGB')
mix.inputs[1].default_value = (.38,.355,.335,1)
mix.inputs[2].default_value = (1.8,1.8,1.8,1)
bg.node_tree.links.new(nodes.new('ShaderNodeLightPath').outputs[0],mix.inputs[0])
bg.node_tree.links.new(mix.outputs[0], nodes.get('Background').inputs[0])
scene.camera = cams['Front']
for obj in armor.objects:
    import bmesh
    bm = bmesh.new()
    bm.from_object(obj,bpy.context.evaluated_depsgraph_get())
    assert all(e.is_manifold for e in bm.edges), obj.name
    bm.free()
print('Closed evaluated meshes:',len(armor.objects))
bpy.ops.object.select_all(action='DESELECT')
bpy.context.preferences.filepaths.save_version = 1
# Temporary pose study. Test independently moving rigid groups, including their trims.
from mathutils import Matrix
from mathutils.bvhtree import BVHTree
from itertools import combinations
rigid = {}
liner = bpy.data.objects['Knee.Lining.L']
deps = bpy.context.evaluated_depsgraph_get()
for obj in armor.objects:
    if obj == liner:
        continue
    m = obj.evaluated_get(deps).data
    group = obj.name.split('.')[0]
    group = 'Cap' if group in ('Wing','Knee') else group
    rigid[obj] = (group,[v.co.copy() for v in m.vertices],[tuple(f.vertices) for f in m.polygons])
pivot = Vector((kx,.012,.384))


def transform(group, angle):
    fraction = {'Greave':1,'Cap':.5,'Cuisse':0}[group]
    rot = Matrix.Rotation(math.radians(angle*fraction),4,'X')
    slide = Vector((0,.021*(angle/90),0)) if group=='Cap' else Vector()
    return Matrix.Translation(pivot) @ rot @ Matrix.Translation(slide-pivot)


def contacts(angle):
    sets = {}
    for obj,(group,pts,faces) in rigid.items():
        mat = transform(group,angle)
        obj.matrix_world = mat
        sets[obj] = BVHTree.FromPolygons([mat@pt for pt in pts],faces)
    hits = []
    for a,b in combinations(sets,2):
        if rigid[a][0]!=rigid[b][0] and sets[a].overlap(sets[b]):
            hits.append((a.name,b.name))
    for a,b in combinations(sets,2):
        if not (a.name.startswith('Knee.') and b.name.startswith('Knee.')):
            continue
        if {a.name.split('.')[1],b.name.split('.')[1]} == {'Underlap','Cap'} and sets[a].overlap(sets[b]):
            hits.append((a.name,b.name))
    return hits


report = []
for deg in range(0,91,5):
    hits = contacts(deg)
    report.append((deg,len(hits),str(hits)))
    if hits or deg%45==0:
        print('CONTACTS',deg,hits,flush=True)
with (out/'clearance.csv').open('w', newline='') as f:
    writer = csv.writer(f)
    writer.writerow(['flex_degrees','intersecting_pairs','pairs'])
    writer.writerows(report)
assert not any(n for _,n,_ in report), 'Hard plate interference'
contacts(0)
bpy.context.view_layer.update()
# Keep the trial hinge separate from the measured center.
hinge = bpy.data.objects.new('Flex test pivot.L',None)
guide.objects.link(hinge)
hinge.location = pivot
hinge.empty_display_size = .016
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            space = area.spaces.active
            space.region_3d.view_location = target
            space.region_3d.view_distance = .73
            space.region_3d.view_rotation = cams['Oblique'].rotation_euler.to_quaternion()
            space.region_3d.view_perspective = 'ORTHO'
            space.shading.color_type = 'MATERIAL'
            space.overlay.show_overlays = False

for view in ('Left','Oblique','Front'):
    c = scene.camera = cams[view]
    initial = c.location.copy()
    c.location += Vector((.100,-.019,.38))-target
    scene.render.resolution_x = scene.render.resolution_y = 640
    c.data.ortho_scale = .183
    scene.render.filepath = str(out/('Knee-'+view+'.png'))
    bpy.ops.render.render(write_still=True)
    c.location = initial
    c.data.ortho_scale = .55
scene.render.resolution_x,scene.render.resolution_y = 400,1000
