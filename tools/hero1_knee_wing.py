"""Run with blender -b --factory-startup --python-exit-code 1 -P tools/hero1_knee_wing.py.
Uses the approved cap from Hero1-Armor.blend. Coordinates are (front x, side x, screen y).
"""
from pathlib import Path
import sys
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

root = Path(__file__).resolve().parents[1]
out = root/'assets/models/production/hero1/work/hero1_knee_lower'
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

def arc(line):
    d = np.r_[0,np.cumsum(np.linalg.norm(np.diff(line,axis=0),axis=1))]
    return d/d[-1]

def mesh(name, points, faces, mats, sharp=()):
    m = bpy.data.meshes.new(name)
    m.from_pydata((origin+(np.array(points)-400)*step).tolist(),[],faces)
    assert not m.validate()
    m.update()
    obj = bpy.data.objects.new(name,m)
    coll.objects.link(obj)
    pieces.append(obj)
    for mat in [steel,gold,shade,lip]:
        m.materials.append(mat)
    for f,idx in zip(m.polygons,mats):
        f.material_index = idx
        f.use_smooth = True
    marks = {tuple(sorted(edge)) for edge in sharp}
    for e in m.edges:
        e.use_edge_sharp = tuple(sorted(e.vertices)) in marks

def strip(name, rows, bands, folds=(), reverse=False, close=False):
    p = np.asarray(rows)
    h,w = p.shape[:2]
    faces,mats,sharp = [],[],[]
    for i in range(h if close else h-1):
        a,b = i*w,((i+1)%h)*w
        for j in range(w-1):
            f = (a+j,a+j+1,b+j+1,b+j)
            faces.append(f[::-1] if reverse else f)
            mats.append(bands[j])
            sharp.append((a+j,b+j))
            if i in folds:
                sharp.append((a+j,a+j+1))
    mesh(name,p.reshape(-1,3),faces,mats,sharp)

def unit(v):
    return v/np.linalg.norm(v)

def field(a,b,n):
    return [a+(b-a)*f+unit(n)*d for f,d in
            [(0,0),(.025,-3),(.055,-4),(.09,-3),(.94,-2),(.97,-3),(1,0)]]

# Ring segments are traced clockwise, using actual cap vertices at the joins.
lower, wings, arcs = [],[],[]
for s in (0,1):
    sign = 2*s-1
    A,B,C = np.array([[190,409,373],[190,461,416],[220,427,508]] if not s else
                     [[590,452,323],[598,512,385],[580,481,468]],float)
    pts = g[:,0 if not s else -1]
    # Curved seam beneath the shield. The shallow cap corner has 18 short edges.
    t = np.r_[np.linspace(0,.12,19),np.linspace(.12,1,19)[1:]]
    bow = bez([A,[203,411,417],[225,416,462],C] if not s else
              [A,[581,428,361],[576,449,439],C],t)
    wing = np.array([field(a,b,np.array([sign,0,0.])) for a,b in zip(pts,bow)])
    wing[0] = np.linspace(pts[0],A,7)
    wing[-2,1:-1,0] -= sign*1.4
    wings.append(wing)
    strip('Knee.Socket.'+str(s),wing,[2,2,0,0,2,1],folds=[35],reverse=not s)
    line = g[-1,27+sign*np.arange(28)]
    ctrl = [[442,326,692],[357,348,617],[271,389,548],C] if not s else [
            [442,326,692],[498,380,596],[550,454,503],C]
    t = arc(line)
    rows = np.array([field(a,b,np.array([sign*u,u-1,0])) for a,b,u in zip(line,bez(ctrl,t),t)])
    lower.append(rows)
    # A dished perimeter, followed by two planes meeting at a short raised spur.
    # The rim of the insert matches the socket arc vertex for vertex.
    D = .5*(B+C)
    E = .5*(A+B)
    D[2] -= .3
    E[2] += .3
    loop = np.vstack((A,E,B,D,bow[:0:-1]))
    arcs.append(loop[:5])
    center = B*.66 + bow[25]*.34
    center[0] += sign*1.8
    center[2] = B[2]+3
    axis = np.array([sign,0,0])
    rings = [loop,loop*.975+center*.025-axis*2.3,
             loop*.924+center*.076-axis*2.3,loop*.894+center*.106+axis*.5]
    h = len(loop)
    vertices = np.vstack((*rings,center))
    faces,mats,sharp = [],[],[]
    for i in range(h):
        j = (i+1)%h
        for k,mat in enumerate([2,2,0]):
            a,b = k*h+i,k*h+j
            faces.append((a,b,b+h,a+h))
            mats.append(mat)
            sharp.append((a,b))
        if i in (1,2):
            # Narrow bevel along the spur, tapering to a point inside the face.
            base = rings[-1][2]
            q = base*.93 + rings[-1][1 if i==1 else 3]*.07
            q[0] -= sign*1.6
            v = len(vertices)
            vertices = np.vstack((vertices,q))
            faces.extend([(3*h+i,v,4*h),(v,3*h+j,4*h)])
            mats.extend([0,1] if i==1 else [1,0])
            sharp.append((v,4*h))
            f = len(faces)-3
            a,b,c,d = faces[f]
            faces[f] = (a,b,c,v,d)
        else:
            faces.append((3*h+i,3*h+j,4*h))
            mats.append(0)
        sharp.append((3*h+i,3*h+j))
        if i in (2,):
            sharp.append((3*h+i,4*h))
    if s:
        faces = [f[::-1] for f in faces]
    mesh('Knee.Shield.'+str(s),vertices,faces,mats,sharp)

strip('Knee.Lappet.L',np.vstack((lower[1][::-1],lower[0][1:])),[2,2,0,0,2,1],[27])

# Build a continuous border. Orthogonal distances are measured in the local
# tangent plane. At a mitre both neighbouring edge normals constrain the offset.
paths = [g[0],wings[1][0],arcs[1][:3],arcs[1][2:],
         lower[1][::-1,-1],lower[0][:,-1],arcs[0][4:1:-1],arcs[0][2::-1],wings[0][0,::-1]]
for i,p in enumerate(paths):
    assert np.allclose(paths[i-1][-1],p[0])
ring = np.vstack([p[:-1] for p in paths])
N = len(ring)
normals = []
for k,p in enumerate(paths):
    for t in arc(p)[:-1]:
        angle = {0:-1+2*t,1:1,2:1,3:1,4:1-t,5:-t,6:-1,7:-1,8:-1}[k]*np.pi/2
        tilt = (.50 if k == 0 else -.17 if k in (4,5) else 0)*np.cos(angle)
        normals.append(unit(np.array([np.sin(angle),-np.cos(angle),tilt])))
guide = ring.copy()
guide[27,2] -= 4
for start,end in [(17,27),(27,37),(54,60),(N-6,N)]:
    q = np.arange(start,end+1)%N
    u = arc(ring[q])[:,None]
    guide[q] = (1-u)*guide[q[0]]+u*guide[q[-1]]
# Fair the tangent field where the closely spaced socket edges meet the crown.
for start,end in [(49,60),(N-6,N+5)]:
    q = np.arange(start,end+1)%N
    u = arc(guide[q])
    a,b = guide[q[0]],guide[q[-1]]
    d = np.linalg.norm(b-a)/3
    guide[q] = bez([a,a+d*unit(a-guide[q[0]-1]),b-d*unit(guide[q[-1]+1]-b),b],u)
W = 36.
rows = []
perps = []
def flank(side,j):
    line = lower[side]
    along = unit(line[j,-1]-line[j,0])
    tangent = line[min(27,j+1),-1]-line[max(0,j-1),-1]
    return unit(np.cross(along,tangent))*(1 if side==0 else -1)

for i,n in enumerate(normals):
    # Continue each flank in its own plane, retaining separate normals at the V.
    j = abs(i-91)
    if 0 < j < 18:
        f = np.clip((18-j)/12,0.,1.)
        n = unit(n*(1-f)+flank(int(i<91),j)*f)
    before = unit(np.cross(guide[i]-guide[i-1],n))
    after = unit(np.cross(guide[(i+1)%N]-guide[i],n))
    bis = (before+after)/(1+before@after)
    if i == 91:
        before = unit(np.cross(guide[i]-guide[i-1],flank(1,0)))
        after = unit(np.cross(guide[i+1]-guide[i],flank(0,0)))
        bis = (before+after)/(1+before@after)
        n = unit(np.cross(before,after))
        if n[1]>0:
            n = -n
        # The two width equations leave one degree of freedom. Align the
        # side projection with the centre line of the lower plate.
        axis = lower[1][0,-1]-lower[1][0,0]
        slope = axis[1]/axis[2]
        bis += n*(slope*bis[2]-bis[1])/(n[1]-slope*n[2])
    perps.append([before,after])
    rows.append([ring[i]+bis*d+n*r for d,r in
                 [(0,0),(1,-1),(2,1),(4,3),(W-3,3),(W,0),(W,-10)]])
folds = np.cumsum([len(p)-1 for p in paths])%N
strip('Knee.Rim.L',rows,[2,1,3,1,3,1],[i for i in folds if i not in (0,54)]+[27],close=True)
actual = (np.array([v.co[:] for v in pieces[-1].data.vertices]).reshape(N,-1,3)-origin)/step+400
widths = np.einsum('ijk,ik->ij',perps,actual[:,5]-actual[:,0])*step[0]
np.savetxt(out/'width.csv',widths,delimiter=',',header='incoming,outgoing')
print('CHECK width',N,widths.min(),widths.max())
assert np.max(abs(widths-W*step[0]))<1e-7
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
assert list(edges.values()).count(1) == N

bpy.ops.wm.save_as_mainfile(filepath=str(out/'Hero1-Knee-Parts-L.blend'),compress=True)

def render(label,views):
    for view in views:
        scene.camera=bpy.data.objects[view]
        scene.render.filepath=str(out/f'{label}-{view}.png')
        bpy.ops.render.render(write_still=True)

render('Study',['Left','Front','Oblique','Back'])
camera = scene.camera = bpy.data.objects['Left']
camera.location.y -= 62*step[0]
camera.location.z += 258*step[2]
camera.data.ortho_scale = 260*step[0]
render('Bottom',['Left'])
