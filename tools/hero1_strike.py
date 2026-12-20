"""Editable Hero1 two-handed overhead cut. Distances in mm, angles in degrees."""
from math import radians as rad

import bpy
from mathutils import Matrix, Quaternion, Vector

# Frame, COG offset, pelvis yaw, chest yaw, forward lean, gaze, main cape swing.
BODY = [
    (1,   (0,0,-15),       0,  0, 0,  0,  0),
    (11,  (-5,4,-18),     -1, -2, 1, -1,  0),
    (19,  (-55,8,-44),    -5, -4, 4, -3,  4),
    (26,  (-78,-5,-39),   -6, -4, 1, -4,  7),
    (33,  (-38,-33,-41),   1, -6,-2, -4, 10),
    (38,  (-17,-46,-51),   4, -7,-3, -2, 11),
    (41,  (-16,-50,-58),   5, -8,-3,  0, 10),
    (45,  (15,-89,-36),    8,-10,-1,  2,  7),
    (47,  (36,-122,-40),   8, -6, 4,  5,  6),
    (50,  (54,-147,-71),   4,  4,13, 10,  5),
    (54,  (65,-160,-95),   0, 11,18, 13,  2),
    (57,  (64,-162,-98),  -2, 12,19, 14, -2),
    (63,  (48,-134,-88),  -1,  9,14,  9,  0),
    (72,  (-3,-74,-64),    2,  2, 7,  4,  6),
    (80,  (-70,-25,-50),   0, -2, 3,  0,  4),
    (87,  (-56,-5,-35),   -2, -1, 0, -1,  1),
    (94,  (2,2,-13),       0,  1, 0,  0,  0),
    (101, (0,0,-15),       0,  0, 0,  0,  0),
]

# Frame, centre of the hilt, arc, yaw, edge alignment.
SWORD = [
    (1,   (0,-212,758),      0,  0, 0),
    (11,  (-5,-213,757),     1, -1, 0),
    (19,  (-64,-211,733),    8, -5, 3),
    (26,  (-92,-222,878),  -10, -9, 5),
    (33,  (-60,-216,1022), -32, -5, 8),
    (38,  (-28,-196,1074), -45,  1,10),
    (43,  (-18,-207,1068), -48,  3,10),
    (46,  (5,-264,1038),   -36,  5,10),
    (48,  (27,-345,931),     0,  9,10),
    (50,  (39,-423,773),    58, 14,11),
    (52,  (42,-423,660),    94, 19,10),
    (54,  (39,-410,610),   101, 23, 8),
    (58,  (34,-405,615),    99, 24, 7),
    (64,  (8,-369,654),     91, 20, 6),
    (73,  (-26,-300,714),   60, 15, 5),
    (81,  (-65,-239,738),   24,  6, 3),
    (90,  (-23,-220,752),   -1,  1, 1),
    (96,  (2,-210,758),     -2,  0, 0),
    (101, (0,-212,758),      0,  0, 0),
]

# Foot targets remain stationary during the strike. Rotate about the sole.
STEP = [
    (1,   (0,0,0),       0, 0, 0),
    (17,  (0,0,0),       0, 0, 0),
    (22,  (0,0,0),      -9, 0, 0),
    (27,  (8,-68,45),    0, 0, 0),
    (32,  (16,-159,12),  0, 7, 0),
    (34,  (16,-168,0),   0, 6, 0),
    (38,  (16,-168,0),   0, 0, 0),
    (41,  (16,-168,0),   0, 0, 0),
    (45,  (16,-168,0),   0, 0,-5),
    (50,  (16,-168,0),   0, 0,-16),
    (55,  (16,-168,0),   0, 0,-19),
    (62,  (16,-168,0),   0, 0,-12),
    (71,  (16,-168,0),   0, 0, 0),
    (77,  (16,-168,0),  -7, 0, 0),
    (83,  (7,-72,33),    0, 0, 0),
    (88,  (0,0,0),       0, 4, 0),
    (91,  (0,0,0),       0, 0, 0),
    (101, (0,0,0),       0, 0, 0),
]


def author(rig):
    scene = bpy.context.scene
    scene.render.fps, scene.render.fps_base = 30, 1.
    scene.frame_start, scene.frame_end = 1, 100
    pose = rig.pose.bones
    action = bpy.data.actions.new('Hero1 | 踏步纵斩')
    action.use_fake_user = True
    rig.animation_data_create().action = action

    def key(name, prop, value, frame):
        target = pose[name]
        setattr(target, prop, value)
        target.keyframe_insert(prop, frame=frame, group=name)

    def translate(name, xyz, frame):
        axes = pose[name].bone.matrix_local.to_quaternion()
        key(name,'location', axes.inverted() @ (Vector(xyz)*.001), frame)

    def rotate(name, pitch, yaw, frame):
        key(name, 'rotation_euler', (rad(pitch),rad(yaw),0),frame)

    for frame, origin, hips, twist, lean, gaze, swing in BODY:
        translate('COG',origin,frame)
        rotate('Pelvis',0,hips,frame)
        for name, mix in [('Spine',.36),('Spine.01',.34),('Chest',.30)]:
            rotate(name,lean*mix,twist*mix,frame)
        rotate('Neck',-.35*lean,-.35*(hips+twist),frame)
        rotate('Head',gaze-.65*lean,-.65*(hips+twist),frame)
        # Delayed, progressively softer hem motion on the Blender-only preview.
        for lane, gain in [('L',.97),('R',1.08),('C',1.)]:
            for j, falloff in enumerate((1.,.66,.42,.32)):
                bone = 'Cape'+str(j)+'.'+lane
                axis = pose[bone].bone.matrix_local.to_quaternion().inverted() @ Vector((1,0,0))
                value = Quaternion(axis,rad(gain*falloff*swing)).to_euler()
                key(bone,'rotation_euler',value, min(101,frame+j*2) if frame>1 else 1)

    # The hilt rises after the shoulders. The right shoulder follows through
    # into the cut and advances independently during the elbow recovery.
    for frame,lift,reach,lead in [
        (1,0,0,0), (12,1,0,0), (19,-2,1,0), (27,5,2,0),
        (35,8,1,1), (42,9,1,1), (46,6,3,1), (49,2,6,2),
        (53,-3,7,2), (57,-4,6,2), (64,-2,5,2), (73,0,3,1),
        (82,2,3,0), (94,-1,0,0), (101,0,0,0),
    ]:
        for side, sign in [('L',1),('R',-1)]:
            name = 'Clavicle.'+side
            axes = pose[name].bone.matrix_local.to_3x3()
            forward = Matrix.Rotation(rad(-sign*reach + lead),3,'Z')
            raise_arm = Matrix.Rotation(rad(-sign*lift),3,'Y')
            local = axes.transposed() @ forward @ raise_arm @ axes
            key(name,'rotation_euler',local.to_euler(),frame)
    # The long right wing needs clearance as the shoulder comes through.
    clavicle = pose['Clavicle.R']
    for frame, angle in [(1,0),(40,0),(44,4),(47,16),(48,16),(50,11),
                         (54,7),(60,6),(69,1),(76,0),(101,0)]:
        clavicle['PlateRoll'] = rad(angle)
        clavicle.keyframe_insert('["PlateRoll"]',frame=frame,group=clavicle.name)
    rest = pose['Weapon'].bone.matrix_local
    prior = pose['Weapon'].rotation_euler.copy()
    for frame, centre, arc, yaw, roll in SWORD:
        rotation = Matrix.Rotation(rad(yaw),3,'Z') @ Matrix.Rotation(rad(arc),3,'X')
        local = rest.to_3x3().transposed() @ rotation @ rest.to_3x3() @ Matrix.Rotation(rad(roll),3,'Y')
        prior = local.to_euler('XYZ',prior)
        key('Weapon','rotation_euler',prior,frame)
        translate('Weapon',Vector(centre) - rest.translation*1000,frame)
    # Rotate about each palm centre, keeping the wrists behind the knuckles.
    for frame,left,right in [(1,0,0),(19,12,-6),(26,22,-10),(35,30,-12),(43,32,-11),
                             (46,43,-13),(48,49,-17),(51,44,-21),(54,40,-22),(62,37,-21),
                             (73,27,-12),(82,18,-7),(94,0,0),(101,0,0)]:
        rotate('Roll.L',0,left,frame)
        rotate('Roll.R',0,right,frame)
    for frame, xyz, push, land, back in STEP:
        translate('IK.Foot.L',xyz,frame)
        rotate('Ball.L',push,0,frame)
        rotate('Heel.L',land,0,frame)
        rotate('Ball.R',back,0,frame)
    for frame,name in [(1,'迎敌'),(19,'蓄势'),(34,'落脚'),(41,'蹬地'),(43,'举剑'),(50,'纵斩'),(57,'止势'),(77,'收步')]:
        scene.timeline_markers.new(name,frame=frame)
    scene.frame_set(1)
