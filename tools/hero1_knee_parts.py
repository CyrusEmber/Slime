"""Run with blender -b --factory-startup --python-exit-code 1 -P tools/hero1_knee_parts.py.
Uses the approved cap from Hero1-Armor.blend. Coordinates are (front x, side x, screen y).
"""
from pathlib import Path
import sys
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

root = Path(__file__).resolve().parents[1]
out = root/'assets/models/production/hero1/work/hero1_knee_parts'
out.mkdir(parents=True,exist_ok=True)
sys.path.insert(0, str(root / "tools"))
from hero1_source import open_armor
scene = open_armor(root, 'knee')
cap = bpy.data.objects['Knee.Cap.L']
coll = cap.users_collection[0]
origin = np.array([.1,-.026,.38])
step = np.array([1.,1.,-1.])*.18/800
g = (np.array([v.co[:] for v in cap.data.vertices]).reshape(37,55,3)-origin)/step+400

def finish(name, color, metal, rough):
    mat = cap.data.materials[0].copy()
    mat.name = name
    mat.diffuse_color = (*color,1)
    bs = mat.node_tree.nodes.get('Principled BSDF')
    for key,value in [('Base Color',mat.diffuse_color),('Metallic',metal),('Roughness',rough)]:
        bs.inputs[key].default_value = value
    return mat

steel = finish('Smoked steel',(.226,.183,.145),.71,.385)
gold = finish('Satin border',(.61,.32,.13),.78,.35)
shade = finish('Recess',(.066,.045,.033),.48,.43)
lip = finish('Edge glint',(.94,.61,.286),.75,.26)
cap.data.materials[0] = steel
pieces = [cap]

def bez(ctrl, t):
    a,b,c,d = np.array(ctrl)
    t = t[:,None]
    return (1-t)**3*a + 3*t*(1-t)**2*b + 3*t*t*(1-t)*c + t**3*d

# Shared mitres, from the inside of the leg to the outside.
top = np.array([[155,410,309],[591,515,276]])
mid = np.array([[181,498,416],[597,590,376]])
bottom = np.array([[198,458,527],[594,536,496]])
tip = [444,324,741]
# All sections run clockwise when seen from the front. A small raised bevel
# defines the join, followed by a recessed field and the rolled outer trim.
def profile(a,b,normal,upper=False):
    a,b = np.array(a),np.array(b)
    n = np.array(normal)
    n = n/np.linalg.norm(n)
    keys = [(0,0),(.014,-3),(.032,-5),(.054,-4),(.10,-3),
            (.565,-3),(.581,-4.5),(.60,-4),(.62,1),(.65,3),
            (.94,3),(.98,1),(1,-2)]
    if upper:
        keys = [(0,0),(.025,-3),(.048,-3),(.067,-2),(.09,1),
                (.28,2),(.36,2.3),(.44,2.5),(.54,2.7),(.64,3),
                (.94,3),(.98,1),(1,-2)]
    if not upper:
        # The longer side rays need less fractional trim to keep the band narrow.
        shift = .12*max(0,min(1,(np.linalg.norm(b-a)-115)/55))
        keys = [(t+shift if .5<t<.8 else t,h) for t,h in keys]
    row = [a+(b-a)*t+n*h for t,h in keys]
    row.append(row[-1]-n*12+[0,4,0])
    return np.array(row)

def panel(name, rows, folds=(), upper=False):
    p = np.array(rows)
    count,width = p.shape[:2]
    faces = [(i*width+j,i*width+j+1,(i+1)*width+j+1,(i+1)*width+j)
             for i in range(count-1) for j in range(width-1)]
    m = bpy.data.meshes.new(name)
    m.from_pydata((origin+(p.reshape(-1,3)-400)*step).tolist(),[],faces)
    assert not m.validate()
    m.update()
    obj = bpy.data.objects.new(name,m)
    coll.objects.link(obj)
    pieces.append(obj)
    for mat in [steel,gold,shade,lip]:
        m.materials.append(mat)
    bands = [2,2,1,3,1,1,1,1,1,1,3,1,1] if upper else [2,2,1,0,0,2,2,1,3,1,3,1,1]
    for f in m.polygons:
        f.material_index = bands[f.index%(width-1)]
        f.use_smooth = True
        if "Lappet" in name and f.index//13 in (24,25,26,27,28,29) and f.index%13==4:
            f.material_index = 1
        if "Wing" in name and (f.index//13 < 18 if "Lateral" in name else f.index//13 >= 18):
            f.material_index = 1 if f.index%13>2 else 2
    for e in m.edges:
        a,b = e.vertices
        if (a%width==b%width and a%width in (1,2,4,5,6,8,9,10,12)) or (
                a//width==b//width and a//width in folds):
            e.use_edge_sharp = True
    return p

# Two halves meet at a crisp V. Use arc length along the actual cap edge,
# so the close-spaced vertices of the groove do not kink the border.
def arc(line):
    d = np.r_[0,np.cumsum(np.linalg.norm(np.diff(line,axis=0),axis=1))]
    return d/d[-1]

lower, crown, wings = [],[],[]
for s in range(2):
    sign = 2*s-1
    ids = 27+sign*np.arange(28)
    line = g[-1,ids]
    t = arc(line)
    lower_ctrl = ([tip,[331,351,637],[268,414,555],bottom[s]] if not s else
                  [tip,[516,380,618],[561,460,533],bottom[s]])
    rows = [profile(a,b,[sign*u,-1+u,-.22]) for a,b,u in zip(line,bez(lower_ctrl,t),t)]
    lower.append(rows)
    line = g[0,ids]
    t = arc(line)
    crown_ctrl = ([[383,217,114],[299,281,211],[243,346,287],top[s]] if not s else
                  [[383,217,114],[466,297,190],[544,417,245],top[s]])
    rows = [profile(a,b,[sign*u,-1+u,.2],True) for a,b,u in zip(line,bez(crown_ctrl,t),t)]
    crown.append(rows)
    # Fold towards the rear point. The five-sided inset dies into the upper mitre.
    line = g[18:,0 if not s else -1]
    t = arc(line)
    wing = []
    peak = t[8] if s else t[9]
    for a,u in zip(line[:-1],t[:-1]):
        v = u/peak if u<=peak else (u-peak)/(1-peak)
        start,end = (top[s],mid[s]) if u<=peak else (mid[s],bottom[s])
        b = start*(1-v)+end*v
        b = b.astype(float)
        b[0] -= sign*(5 if u<=peak else 21)*(1-abs(2*v-1))
        if u <= peak:
            b += (1-u/peak)*np.array([0,6,9])
        row = profile(a,b,[sign,0,.20-.42*u])
        strength = min(u/peak,(1-u)/(1-peak))
        row[4:7,0] += sign*strength*np.array([3,11,11])
        row[4:7,2] -= 5*strength
        if u == 0:
            for i in range(18):
                f = i/18
                bridge = (1-f)*crown[s][-1]+f*row
                bridge[0] = g[i,0 if not s else -1]
                wing.append(bridge)
        wing.append(row)
    wing.append(lower[s][-1])
    wings.append(wing)

panel('Knee.Wing.Medial.L',wings[0][::-1],[9,18])
panel('Knee.Wing.Lateral.L',wings[1],[18,26])
panel('Knee.Lappet.L',lower[1][::-1]+lower[0][1:],[27])
panel('Knee.Rim.L',crown[0][::-1]+crown[1][1:],[27],True)
scene.world.color=(.48,.46,.45)
for obj in scene.objects:
    if obj.type=='LIGHT':
        obj.data.energy *= 1.23
        obj.data.size *= .7
bpy.ops.object.light_add(type='AREA',location=(.47,-.56,.34))
key=bpy.context.object
key.rotation_euler=(Vector(origin)-key.location).to_track_quat('-Z','Y').to_euler()
key.data.shape='RECTANGLE'
key.data.size=.08
key.data.size_y=.45
key.data.energy=1.4
scene.render.film_transparent=True
scene.cycles.samples=28
scene.render.image_settings.color_mode='RGBA'
scene.view_settings.look='AgX - Medium High Contrast'
scene.render.use_file_extension=True
bpy.ops.object.camera_add(location=(.1,.974,.38))
back=bpy.context.object
back.name='Back'
back.rotation_euler=(Vector(origin)-back.location).to_track_quat('-Z','Y').to_euler()
back.data.type='ORTHO'
back.data.ortho_scale=.18
scene.camera=bpy.data.objects['Front']
bpy.ops.object.select_all(action='DESELECT')
bpy.context.view_layer.objects.active=cap

trees=[]
for ob in pieces:
    m=ob.data
    m.calc_loop_triangles()
    tris=[tuple(t.vertices) for t in m.loop_triangles]
    tree=BVHTree.FromPolygons([v.co for v in m.vertices],tris,all_triangles=True)
    intersections=[(a,b) for a,b in tree.overlap(tree) if not set(tris[a])&set(tris[b])]
    print('CHECK',ob.name,len(tris),min(t.area for t in m.loop_triangles),len(intersections),intersections[:4],flush=True)
    assert not intersections and min(t.area for t in m.loop_triangles)>0
    trees.append(tree)

# Check the complete assembly after welding coincident interface vertices
# in memory. The actual objects remain separate in the blend.
vertices, lookup, triangles = [], {}, []
for ob in pieces:
    ids = []
    for v in ob.data.vertices:
        key = tuple(np.rint(np.array(v.co)*1e7).astype(int))
        if key not in lookup:
            lookup[key] = len(vertices)
            vertices.append(v.co[:])
        ids.append(lookup[key])
    triangles.extend(tuple(ids[j] for j in tri.vertices) for tri in ob.data.loop_triangles)
tree = BVHTree.FromPolygons(vertices,triangles,all_triangles=True)
crossings = [(i,j) for i,j in tree.overlap(tree) if not set(triangles[i])&set(triangles[j])]
from collections import Counter
edges = Counter(tuple(sorted((a,b))) for tri in triangles for a,b in zip(tri,tri[1:]+tri[:1]))
print('CHECK assembly',len(triangles),Counter(edges.values()),len(crossings),crossings[:4],flush=True)
assert not crossings
assert max(edges.values()) == 2
assert list(edges.values()).count(1) == 180

bpy.ops.wm.save_as_mainfile(filepath=str(out/'Hero1-Knee-Parts-L.blend'),compress=True)

def render(label,views):
    for view in views:
        scene.camera=bpy.data.objects[view]
        scene.render.filepath=str(out/f'{label}-{view}.png')
        bpy.ops.render.render(write_still=True)

render('Study',['Left','Front','Oblique','Back'])
