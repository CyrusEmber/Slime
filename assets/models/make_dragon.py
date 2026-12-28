"""Local clay study. Run with Blender -b --factory-startup -P ... -- flight|rest."""
import sys
from math import cos, sin, tau
from pathlib import Path

import bpy
from mathutils import Vector as V

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE))
from mesh_budget import arc_segments

OUT = HERE.parents[1] / "production/.local/dragon"
SPAN = 110
REST = sys.argv[sys.argv.index("--") + 1] == "rest"
POSE = "rest" if REST else "flight"
scene = bpy.context.scene
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete()
OUT.mkdir(parents=True, exist_ok=True)


def clay(name, tone):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*tone, 1)
    mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (*tone, 1)
    return mat


hide = clay("Slate", (.32, .37, .41))
plate = clay("Scute", (.49, .54, .57))
horn = clay("Ivory", (.72, .69, .61))
sail = clay("Membrane", (.22, .24, .28))
dark = clay("Socket", (.035, .042, .055))
eye = clay("Eye", (1, .55, .12))


def mesh(name, verts, faces, mat):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    if data.validate():
        raise ValueError(name)
    data.materials.append(mat)
    obj = bpy.data.objects.new(name, data)
    scene.collection.objects.link(obj)
    return obj


def tube(name, rows, mat=hide):
    """Sweep elliptical sections along a spine. Transport the width axis at bends."""
    points = [V(r[:3]) for r in rows]
    radius = max(max(r[3:]) for r in rows)
    n = arc_segments(radius, tolerance=min(.09, radius * .14), multiple=4)
    verts, faces = [], []
    u = V((1, 0, 0))
    for i, (p, row) in enumerate(zip(points, rows)):
        t = (points[min(i + 1, len(rows)-1)] - points[max(0, i-1)]).normalized()
        if abs(t.dot(u)) > .98:
            u = t.orthogonal().normalized()
        v = t.cross(u).normalized()
        u = v.cross(t)
        for j in range(n):
            a = tau * j / n
            verts.append(p + u * (row[3]*cos(a)) + v * (row[-1]*sin(a)))
            if i:
                k, l = i*n+j, i*n+(j+1)%n
                faces.append((k-n, l-n, l, k))
    faces.extend([tuple(reversed(range(n))), tuple(range(len(verts)-n, len(verts)))])
    return mesh(name, verts, faces, mat)


def head():
    tube("Skull", [(0,-17,.5,.95,.48),(0,-16,.6,1.45,.85),(0,-14,1,2,1.6),
                   (0,-12,1,2.3,1.9),(0,-10,.6,1.5,1.4)])
    tube("Jaw", [(0,-16.9,-.25,.9,.24),(0,-15,-.65,1.35,.5),(0,-12,0,1.8,1)])
    for s in (-1, 1):
        tube("Nostril", [(s*.44,-17.04,.57,.06),(s*.61,-17.06,.7,.14),
                         (s*.77,-17,.76,.045)], dark)
        tube("Crown", [(s*1.3,-12.8,2,.97),(s*3.2,-12,3,.84),
                       (s*5.5,-11,3.2,.55),(s*7,-9.5,3.6,.33),(s*8,-8,4.8,.03)], horn)
        tube("Brow", [(s*.42,-16,1.35,.17),(s*1.62,-14.55,2,.56),
                      (s*2.3,-13,2.35,.5),(s*3,-11,2.9,.03)], plate)
        for mat, x, r in [(dark,1.55,.48),(eye,1.76,.26)]:
            tube("Gaze", [(s*(x-.43),-15.72,1.12,.04),(s*x,-15.05,1.4,r,r*.72),
                          (s*(x+.36),-14.45,1.58,.04)], mat)
        for j in range(3):
            tube("Cheek", [(s*1.6,-14+j,.6-j*.4,.64),
                           (s*2.5,-13+j,.7-j*.4,.5),(s*(3.6+j*.35),-11+j,1-j*.4,.03)], plate)
            tube("Fang", [(s*(1.14+j*.16),-16+j*.65,.24,.2),
                          (s*(1.2+j*.16),-16+j*.65,-.68+j*.14,.025)], horn)


def wing(s):
    root = V((3*s,-4,1))
    elbow = V((s*7,4,4) if REST else (s*14,1,4))
    wrist = V((s*6,-5,8) if REST else (s*29,-6,10))
    tube("Wing arm", [(*root,2.35),(*elbow,1.55),(*wrist,1.05)], plate)
    tube("Thumb", [(*wrist,.76),(*(wrist+V((s,-2,1))),.43),
                   (*(wrist+V((2*s,-2.6,.5))),.025)], horn)
    tips = [(9,18,1),(8,15,.2),(7,12,-.5),(6,10,-1),(4,9,-1)] if REST else [
        (SPAN/2,3,12),(47,11,5),(36,17,1),(24,19,-2),(12,16,-2)]
    ribs = []
    for j, (x,y,z) in enumerate(tips):
        end = V((x*s,y,z))
        mid = wrist.lerp(end,.54) + (V((s*1.3,0,1)) if REST else V((s*2,-1,2)))
        tube("Finger", [(*wrist,.83-j*.08),(*mid,.56-j*.05),(*end,.055)], plate)
        ribs.append([wrist,mid,end])
    ribs.extend([[wrist,elbow,V((s*2,8,0))],[wrist,root,V((s*1.4,6,0))]])
    for j, (a,b) in enumerate(zip(ribs,ribs[1:])):
        verts, faces = [wrist], []
        for k in range(1,9):
            t = k / 8
            for i in range(9):
                f = i / 8
                h = min(1,k//4)
                p = a[h].lerp(b[h],f).lerp(a[h+1].lerp(b[h+1],f),2*t-h)
                if j < 5:
                    p += (wrist-p) * (.17*sin(f*tau/2)*t**3)
                p.z += .65*sin(f*tau/2)*sin(t*tau/2)
                verts.append(p)
                if i:
                    q = len(verts)-1
                    face = (0,q-1,q) if k == 1 else (q-10,q-1,q,q-9)
                    faces.append(face if s > 0 else face[::-1])
        mesh("Sail", verts, faces, sail)


def leg(s, rear):
    y = 5 if rear else -4
    x = 3.2 if rear else 4.1
    reach = -3 if REST else (6 if rear else -3)
    ankle = V((x*s,y+reach,-3.1 if REST else -2.9))
    tube("Haunch" if rear else "Shoulder", [(s*(x-1),y,.3,2),
         (s*x,y,-1,1.64),(s*(x+.8),y+(-1 if rear else 2),-2,1.2),(*ankle,.76)])
    d = 1 if rear and not REST else -1
    for i in (-1,0,1):
        p = ankle + V((i*.58,d*(1.32-.2*abs(i)),0))
        tube("Toe", [(*ankle,.54),(*p,.39)])
        tube("Claw", [(*p,.34),(*(p+V((i*.16,d*.56,-.13))),.21),
                      (*(p+V((i*.2,d*.78,-.48))),.02)], horn)


spine = [(0,-12,1,1.7),(0,-9,.6,2.1),(0,-6,0,3.3),(0,-3,0,4.55,3.6),
         (0,1,0,3.65,3),(0,5,0,3,2.6),(0,8,0,2.2)]
tail = [(1,11,-1,1.75),(4,13,-2,1.4),(8,12,-2.5,1.1),(10,9,-2.8,.88),
        (10,5,-3,.68),(9,2,-3,.5),(8,0,-3,.35),(7,-1,-3,.05)] if REST else [
        (0,13,-.6,1.65),(1,19,-1,1.2),(2,25,0,.76),(1,29,1,.48),(0,31,1.6,.04)]
tube("Spine", spine+tail)
for a,b in zip(spine+tail,(spine+tail)[1:]):
    for f in (0,.5):
        x,y,z = V(a[:3]).lerp(V(b[:3]),f)
        r = a[-1]+(b[-1]-a[-1])*f
        z += r*.78
        tube("Spur", [(x,y,z,r*.27),(x,y+r*.24,z+r*.4,r*.19),
                      (x,y+r*.76,z+r*.76,.03)], horn)
head()
for i in range(5):
    y = -9 + i*1.45
    z = [-1.25,-2.15,-3,-3.55,-3.7][i]
    w = 1.55+i*.45
    tube("Gorget", [(-w,y,z+1.55,.34),(-w*.6,y,z+.6,.55),
                    (0,y-.48,z,.7),(w*.6,y,z+.6,.55),(w,y,z+1.55,.34)], plate)
for side in (-1,1):
    wing(side)
    for rear in (False,True):
        leg(side,rear)
    for i in range(4):
        tube("Mantle", [(side*2,-6+i*1.6,1,1.45),(side*4,-5+i*1.6,1.4,1.1),
                        (side*6,-3+i*1.6,2.8,.04)], plate)


def preview():
    scene.render.engine = "CYCLES"
    scene.view_settings.exposure = -1.45
    scene.cycles.samples = 5
    scene.cycles.use_denoising = True
    scene.world.node_tree.nodes.get("Background").inputs["Color"].default_value = (.18,.23,.32,1)
    for pos, power in [((-25,-30,48),48000),((16,35,30),62000),((20,-44,4),18000)]:
        bpy.ops.object.light_add(type="AREA", location=pos)
        light = bpy.context.object
        light.rotation_euler = (-V(pos)).to_track_quat("-Z","Y").to_euler()
        light.data.energy = power
        light.data.shape = "DISK"
        light.data.size = 24
    bpy.ops.object.camera_add()
    cam = scene.camera = bpy.context.object
    cam.data.type = "ORTHO"
    cam.data.clip_end = 500
    views = [("rest",(1,-1.6,.73),(1,1,1),39)] if REST else [
        ("front",(0,-1,-.045),(0,0,4),116),("flight",(.54,-1,.88),(0,3,4),108)]
    for name,direction,target,width in views:
        cam.location = V(target)+V(direction).normalized()*150
        cam.rotation_euler = (-V(direction)).to_track_quat("-Z","Y").to_euler()
        cam.data.ortho_scale = width
        cam.data.type = "PERSP" if name == "front" else "ORTHO"
        if name == "front":
            cam.location = (0,-36,-1)
            cam.rotation_euler = (V((0,0,2.2))-cam.location).to_track_quat("-Z","Y").to_euler()
            cam.data.lens = 11.7
        scene.render.resolution_x = 1400
        scene.render.resolution_y = 460 if name == "front" else 800
        scene.render.filepath = str(OUT / (name+".png"))
        bpy.ops.render.render(write_still=True)


preview()
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(OUT / (POSE+".blend")))
