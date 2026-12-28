"""Run in Blender background on flight.blend or rest.blend from make_dragon.py.

Pass -- <new output directory> [movie]. Source meshes remain untouched on disk.
"""
import sys
from math import cos, sin, tau, radians
from pathlib import Path

import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--")+1:]
out = Path(args[0]).resolve()
out.mkdir(parents=True, exist_ok=True)
pose = Path(bpy.data.filepath).stem
if pose not in ("flight", "rest"):
    raise ValueError("Open the unrigged flight or rest study")
rest = pose == "rest"
target = out / (pose + ".blend")
if target.exists():
    raise FileExistsError(target)
scene = bpy.context.scene
meshes = [o for o in scene.objects if o.type == "MESH"]
frames = 144
scene.frame_start, scene.frame_end = 1, frames
scene.render.fps = 24
data = bpy.data.armatures.new("Dragon")
rig = bpy.data.objects.new("Dragon", data)
scene.collection.objects.link(rig)
bpy.ops.object.select_all(action="DESELECT")
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")


def pivot(name, xyz, parent="Body"):
    # Parallel axes make the left and right rotations directly comparable.
    bone = data.edit_bones.new(name)
    bone.head = xyz
    bone.tail = Vector(xyz) + Vector((0, 2, 0))
    if parent:
        bone.parent = data.edit_bones[parent]


pivot("Body", (0,0,0), None)
pivot("Chest", (0,0,-3))
pivot("Neck", (0,-5,0), "Chest")
pivot("Head", (0,-11,1), "Neck")
if not rest:
    pivot("Pelvis", (0,2,0))
for s, side in [(-1,".L"), (1,".R")]:
    pivot("Wing"+side, (3*s,-4,1), "Chest")
    pivot("Wrist"+side, (6*s,-5,8) if rest else (29*s,-6,10), "Wing"+side)
    pivot("Tips"+side, (42*s,0,11) if not rest else (8*s,6,5), "Wrist"+side)
tail = [(0,8,0),(4,13,-2),(10,9,-2.8),(10,5,-3),(9,2,-3)] if rest else [
    (0,8,0),(0,13,-.6),(1,19,-1),(2,25,0),(1,29,1)]
for i, xyz in enumerate(tail):
    pivot(f"Tail{i}", xyz, f"Tail{i-1}" if i else ("Body" if rest else "Pelvis"))
bpy.ops.object.mode_set(mode="OBJECT")
data.display_type = "STICK"


def blend(value, stops):
    for (a, low), (b, high) in zip(stops, stops[1:]):
        if value <= b:
            t = max(0, (value-a)/(b-a))
            return {low:1-t, high:t}
    return {stops[-1][1]:1}


def weights(kind, p):
    x,y,z = p
    if kind in {"Wing arm","Thumb","Finger","Sail"}:
        side = ".L" if x < 0 else ".R"
        if rest:
            return blend(z, [(1,"Chest"),(4,"Wing"+side),(8,"Wrist"+side)])
        return blend(abs(x), [(2,"Chest"),(6,"Wing"+side),(25,"Wing"+side),
                              (33,"Wrist"+side),(40,"Wrist"+side),(45,"Tips"+side)])
    if kind in {"Spine","Spur","Gorget"}:
        if not rest and y >= 0:
            return blend(y, [(0,"Body"),(5,"Pelvis")] +
                         [(point[1],f"Tail{i}") for i,point in enumerate(tail)])
        if rest and x > 5:
            return blend(-y, [(-13,"Tail1"),(-9,"Tail2"),(-5,"Tail3"),(-2,"Tail4")])
        return blend(y, [(-12,"Head"),(-9,"Neck"),(-5,"Chest"),(2,"Body"),
                         (6,"Body")] + [(p[1],f"Tail{i}") for i,p in enumerate(tail[:2] if rest else tail)])
    if kind in {"Haunch","Shoulder","Toe","Claw"}:
        return {("Body" if rest else ("Chest" if y < 0 else "Pelvis")):1}
    if kind == "Mantle":
        return {"Chest":1}
    return {"Head":1}


for obj in meshes:
    kind = obj.name.split(".")[0]
    if rest and kind == "Gaze":
        # Closed lids leave a narrow dark line.
        obj.data.materials[0] = bpy.data.materials["Socket"]
        for v in obj.data.vertices:
            v.co.z = 1.38 + (v.co.z-1.38)*.13
    for vertex in obj.data.vertices:
        for name, w in weights(kind, vertex.co).items():
            if w > 0:
                group = obj.vertex_groups.get(name) or obj.vertex_groups.new(name=name)
                group.add([vertex.index], w, "REPLACE")
    obj.modifiers.new("Dragon", "ARMATURE").object = rig


def key(name, angles, frame, lift=0, breath=0):
    bone = rig.pose.bones[name]
    bone.rotation_mode = "XYZ"
    bone.rotation_euler = tuple(map(radians, angles))
    bone.keyframe_insert("rotation_euler", frame=frame, group=name)
    if name == "Body":
        bone.location.z = lift
        bone.keyframe_insert("location", frame=frame, group=name)
    if name == "Chest":
        bone.scale = (1+breath*.6, 1, 1+breath)
        bone.keyframe_insert("scale", frame=frame, group=name)


# Quarter-second controls, in degrees relative to the parent. Sweep the hand
# aft and feather the trailing edge on recovery. Extend before pushing down.
# Shoulder, wrist, tip, sweep, twist. The second stroke opens into a glide.
STROKE = (
    (  1,  -4,  -3,  3,  0),
    (  9, -17, -10, 14, -5),
    ( 19, -19, -13, 21, -7),
    ( 18,  -2,  -9, 12, -2),
    (  6,  14,   3,  0,  5),
    (-11,  18,   9, -4,  7),
    (-21,   8,  10, -2,  4),
    (-17,  -8,   1,  6, -1),
    ( -6, -19,  -9, 16, -5),
    (  8, -22, -13, 22, -7),
    ( 16, -14, -11, 18, -5),
    ( 14,   1,  -6,  9,  0),
    (  4,  13,   4,  0,  4),
    ( -9,  14,   8, -3,  6),
    (-16,   6,   8, -1,  3),
    (-13,  -3,   2,  3,  0),
    ( -6,  -8,  -5,  7, -3),
    (  0,  -9,  -7,  8, -3),
    (  3,  -6,  -6,  6, -1),
    (  3,  -3,  -4,  3,  1),
    (  2,  -2,  -3,  1,  1),
    (  1,  -2,  -2,  0,  1),
    (  0,  -2,  -2,  0,  0),
    ( -1,  -2,  -2,  1,  0),
)


def stroke(t):
    # Periodic cubic B-spline. Match both velocity and acceleration at the seam.
    index = (t % 1) * len(STROKE)
    u = index % 1
    w = ((1-u)**3, 4-6*u*u+3*u**3, 1+3*u+3*u*u-3*u**3, u**3)
    rows = [STROKE[(int(index)+i) % len(STROKE)] for i in (-1,0,1,2)]
    return tuple(sum(a*b for a,b in zip(w, column))/6 for column in zip(*rows))


def flight_body(t, frame):
    # Follow the lift with a delayed heave. In this rig +X pitches the snout down.
    a = tau*t
    load = stroke(t-.045)[0] / 18
    follow = stroke(t-.092)[0] / 18
    heave = -2.15*load + .55*sin(a-.5)
    pitch = 3.4*stroke(t+.016)[0]/18 + 1.25*sin(a)
    roll = 6.5*sin(a-.3)
    key("Body", (pitch,roll,1.5*cos(a)), frame, heave)
    key("Chest", (2.9*load,1.3*sin(a),0), frame, breath=.013*load)
    key("Pelvis", (3.1*follow-pitch,0,-2.1*cos(a-.35)), frame)
    # Counter the shoulder motion so the gaze leads instead of bobbing in lockstep.
    key("Neck", (-pitch-12.4*load,-.45*roll,1.5*sin(a)), frame)
    key("Head", (7.6*load,-.55*roll,1.3*sin(a+.5)), frame)
    previous = 3.1*follow
    for i in range(len(tail)):
        # Use the difference between adjacent spine tangents, not cumulative pitch.
        delayed = stroke(t-.11-.031*i)[0]/18
        tangent = (6.5+i*1.6)*delayed + 4*cos(a-.52*i)
        key(f"Tail{i}", (tangent-previous,0,5*sin(a-.57*i)),frame)
        previous = tangent


for frame in range(1,frames+2,2):
    t = (frame-1)/frames
    a = tau*t
    wave = sin(a)
    if rest:
        key("Body", (0,0,0), frame)
        key("Chest", (0,0,0), frame, breath=.04*wave)
        key("Neck", (-1.4*wave,0,0), frame)
        key("Head", (wave,0,0), frame)
        for i in range(len(tail)):
            key(f"Tail{i}", (0,0,i*i*.6*sin(a-i*.57)),frame)
    else:
        flight_body(t, frame)
    upper, wrist, tips, sweep, twist = (wave,-.8*wave,0,0,0) if rest else stroke(t)
    for s, side in [(-1,".L"), (1,".R")]:
        key("Wing"+side, (0,-s*upper,0),frame)
        key("Wrist"+side, (twist,-s*wrist,s*sweep),frame)
        key("Tips"+side, (twist*.4,-s*tips,s*sweep*.32),frame)

action = rig.animation_data.action
action.name = "Sleep" if rest else "Flap and glide"
for layer in action.layers:
    for strip in layer.strips:
        for bag in strip.channelbags:
            for curve in bag.fcurves:
                curve.modifiers.new("CYCLES")
scene.frame_set(1)
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.color_type = "MATERIAL"
scene.display.shading.show_cavity = True
scene.display.shading.cavity_type = "WORLD"
scene.display.shading.show_specular_highlight = True
scene.display.render_aa = "5"
scene.view_settings.exposure = 0
scene.render.resolution_x, scene.render.resolution_y = 960,540
if not rest:
    view = Vector((.28,-1,.78))
    scene.camera.data.ortho_scale = 126
    scene.camera.location = Vector((0,2,6)) + view.normalized()*150
    scene.camera.rotation_euler = (-view).to_track_quat("-Z","Y").to_euler()
scene.render.image_settings.media_type = "VIDEO"
scene.render.image_settings.file_format = "FFMPEG"
scene.render.ffmpeg.format = "MPEG4"
scene.render.ffmpeg.codec = "H264"
scene.render.ffmpeg.constant_rate_factor = "HIGH"
scene.render.filepath = "//"+pose+".mp4"
for area in bpy.context.screen.areas:
    if area.type == "VIEW_3D":
        area.spaces.active.region_3d.view_perspective = "CAMERA"
        area.spaces.active.overlay.show_overlays = False
bpy.ops.wm.save_as_mainfile(filepath=str(target), relative_remap=False)
if "movie" in args:
    bpy.ops.render.render(animation=True)
