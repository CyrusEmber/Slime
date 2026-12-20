"""Build Hero1's editable rig from the two pinned, local Blender assets.

blender -b --factory-startup --disable-autoexec --python-exit-code 1 \
    -P tools/hero1_rig.py -- <new-output.blend>
"""
import hashlib
import json
import math
from pathlib import Path
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector
from mathutils.kdtree import KDTree

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from hero1_strike import author

HOME = ROOT / 'production/models/hero1'
PROFILE = json.loads((HOME / 'parts/rig/part.json').read_text(encoding='utf-8'))
SIDES = {'L': 1, 'R': -1}
# Segment starts and tips from hero1_hands.py, in character-space millimetres.
FINGERS = {
    'Index': [(295,-36,578),(300,-38,554),(296,-39,536),(286,-40,521)],
    'Middle': [(298,-18,573),(302,-18,548),(297,-18,529),(286,-18,513)],
    'Ring': [(297,0,574),(300,2,550),(294,3,532),(280,4,519)],
    'Little': [(294,17,579),(296,20,559),(289,23,544),(275,24,534)],
    'Thumb': [(285,-21,611),(272,-37,596),(265,-46,581),(259,-49,563)],
}
# Cumulative rotations keep the finger centrelines outside the leather wrap.
CURL = {'Index': (.36,.28,.47), 'Middle': (.48,.305,.545), 'Ring': (.40,.255,.37),
        'Little': (.149,.18,.12), 'Thumb': (.306,.10,.10)}
PALM = Vector((.265, -.010, .565))
WRIST = Vector((.274, .002, .634))
SWORD_CENTER = Vector((.0, -.212, .758))
# Vespers is +Z from tip to pommel. Its two palm centres are 80 mm apart.
AXIS = Vector((.24, .43, -.87)).normalized()
EDGE = AXIS.cross(Vector((0, 1, 0))).normalized()
SWORD = Matrix((EDGE, AXIS.cross(EDGE), AXIS)).transposed()
# Present the cutting edge to the descending arc, keeping the grip axis fixed.
BLADE = SWORD @ Matrix.Rotation(math.radians(-75), 3, 'Z')
UP = Vector((0, 0, 1))


def source(part):
    version = PROFILE['dependencies'][part]
    for folder in [HOME / ('assembly' if part == 'assembly' else 'parts/vespers') / 'latest',
                   ROOT / 'production/.local/hero1' / part / version]:
        path = folder / 'model.blend'
        if path.exists() and hashlib.sha256(path.read_bytes()).hexdigest() == PROFILE['inputs'][part+'_sha256']:
            return path
    raise ValueError(f'Missing pinned {part} {version}')


def mirror(v, sign):
    return Vector((sign * v[0], v[1], v[2]))


def skeleton(rig):
    data = rig.data
    groups = {k: data.collections.new(k) for k in ('Body', 'IK', 'Weapon', 'Digits', 'Cloth', 'Deform', 'Mechanism')}
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    bones = data.edit_bones

    def bone(name, a, b, parent=None, group='Body', deform=True, roll=None):
        obj = bones.new(name)
        obj.head, obj.tail = a, b
        if parent:
            obj.parent = bones[parent]
            obj.use_connect = group != 'IK' and (obj.parent.tail - obj.head).length < 1e-6
        obj.use_deform = deform
        if roll is not None:
            obj.align_roll(roll)
        groups[group].assign(obj)
        return obj

    bone('Root', (0,0,0), (0,-.16,0))
    bone('COG', (0,0,.61), (0,0,.666), 'Root', deform=False)
    bone('Pelvis', (0,0,.61), (0,0,.657), 'COG')
    bone('Spine', (0,0,.657), (0,0,.722), 'Pelvis')
    bone('Spine.01', (0,0,.722), (0,0,.802), 'Spine')
    bone('Chest', (0,0,.802), (0,0,.941), 'Spine.01')
    bone('Neck', (0,0,.941), (0,0,.995), 'Chest')
    bone('Head', (0,0,.995), (0,0,1.125), 'Neck')
    nape = [(0,.060,1.090),(0,.075,1.050),(0,.086,1.018),(0,.088,1.005)]
    for i in range(3):
        bone(f'Nape{i}', nape[i], nape[i+1], f'Nape{i-1}' if i else 'Head', 'Cloth')
    for lane, x in [('L', 1), ('C', 0), ('R', -1)]:
        def seam(i):
            t = i / 4
            return (x * (.116+.121*t), .126 + .13*t*t - x*x*(.012+.09*t*t), .952-.928*t)
        for i in range(4):
            bone(f'Cape{i}.{lane}', seam(i), seam(i+1), f'Cape{i-1}.{lane}' if i else 'Chest', 'Cloth')
    bone('Weapon', SWORD_CENTER, SWORD_CENTER - .20*AXIS, 'Root', 'Weapon', roll=BLADE.col[1])
    for side, s in SIDES.items():
        def limb(name, a, b, parent, group='Deform', deform=True, roll=None):
            if parent not in ('Pelvis', 'Chest', 'Root', 'Weapon'):
                parent += '.'+side
            return bone(name+'.'+side, mirror(a,s), mirror(b,s), parent, group, deform, roll)

        shoulder, elbow = Vector((.162,.004,.91)), Vector((.218,.020,.737))
        hip, knee, ankle = Vector((.090,0,.61)), Vector((.100,-.018,.372)), Vector((.130,.021,.078))
        toe = Vector((.15,-.055,0))
        forward = Vector((.018,-.08,0))
        limb('Clavicle', (.027,0,.915), shoulder, 'Chest', 'Body')
        limb('UpperArm', shoulder, elbow, 'Clavicle')
        limb('SleeveRest', elbow, elbow+UP*.03, 'Clavicle', 'Mechanism', False)
        limb('Slide', shoulder, shoulder+UP*.04, 'Clavicle', 'Mechanism', False).use_connect = False
        limb('Sleeve', shoulder, elbow, 'Clavicle').use_connect = False
        limb('Pauldron', shoulder, shoulder+UP*.04, 'Sleeve')
        limb('Forearm', elbow, WRIST, 'UpperArm')
        hand = limb('Hand', WRIST, (.295,-.010,.575), 'Forearm', roll=Vector((0,1,0)))
        limb('WristRest', WRIST, (.295,-.010,.575), 'Forearm', 'Mechanism', False, Vector((0,1,0)))
        limb('Bracer', WRIST, elbow, 'Forearm').use_connect = False
        limb('Thigh', hip, knee, 'Pelvis')
        limb('Shin', knee, ankle, 'Thigh')
        limb('Foot', ankle, toe, 'Shin', roll=UP)
        limb('AnkleRest', ankle, toe, 'Shin', 'Mechanism', False, UP)
        pivot = knee.lerp(ankle,.39)
        limb('Greave', pivot, pivot+UP*.06, 'Shin')
        limb('Toe', toe, toe+forward, 'Foot', 'Body', roll=UP)
        limb('Kneecap', knee, knee+(ankle-knee)*.25, 'Thigh')
        limb('Tasset', hip, hip+(knee-hip)*.35, 'Pelvis')
        limb('Socket', PALM, PALM+Vector((0,-.055,0)), 'Hand', 'Weapon')
        for finger, points in FINGERS.items():
            for i in range(3):
                limb(f'{finger}.{i+1}', Vector(points[i])*.001, Vector(points[i+1])*.001,
                     f'{finger}.{i}' if i else 'Hand', 'Digits', roll=Vector((0,1,0)))
        for chain, a, b, c in [('Hand', shoulder, elbow, WRIST), ('Foot', hip, knee, ankle)]:
            ref = bones[chain+'.'+side]
            bone('IK.'+chain+'.'+side, ref.head, ref.tail, 'Root', 'IK', False, ref.z_axis)
            direction = (c-a).normalized()
            pole = b + (b-a - direction * (b-a).dot(direction)).normalized() * (.28 if chain=='Foot' else .22)
            if chain == 'Hand':
                limb('ElbowBase', pole, pole+UP*.045, 'Root', 'Mechanism', False)
                limb('ElbowGuard', (.50,-.012,.62), (.50,-.012,.665), 'Chest', 'Mechanism', False)
            else:
                heel, ball = Vector((.122,.058,0)), toe
                limb('Heel', heel, heel+forward, 'IK.Foot', 'IK', False, UP)
                limb('Ball', ball, ball+forward, 'Heel', 'IK', False, UP)
                limb('AnkleTarget', ankle, toe, 'Ball', 'Mechanism', False, UP)
            limb('Pole.'+chain, pole, pole+UP*.045, 'ElbowBase' if chain == 'Hand' else 'Root', 'IK', False)
        # Match the island's right hand near the guard and left at the pommel.
        grip = SWORD_CENTER + AXIS*(s*.040)
        around = .86*s + math.radians(12 if s==1 else -6)
        palm = SWORD @ Matrix.Rotation(around, 3, 'Z') @ Matrix.Rotation(math.pi/2, 3, 'X')
        wrist = grip + palm @ mirror(WRIST-PALM, s)
        bone('Roll.'+side, grip, grip+AXIS*.025, 'Weapon', 'Weapon', False, BLADE.col[1])
        bone('Grip.'+side, wrist, wrist + palm @ (hand.tail-hand.head), 'Roll.'+side,
             'Mechanism', False, palm @ hand.z_axis)
        limb('Curl', (0,0,.5), (0,0,.53), 'Root', 'Mechanism', False)
    bpy.ops.object.mode_set(mode='OBJECT')
    groups['Mechanism'].is_visible = groups['Deform'].is_visible = False
    rig.show_in_front = True
    data.display_type = 'STICK'


def drive(rig, owner, prop, side, scale=1.0):
    driver = owner.driver_add(prop).driver
    driver.type = 'AVERAGE'
    var = driver.variables.new()
    var.type = 'SINGLE_PROP'
    if scale != 1.0:
        var.name = 'grip'
        driver.type = 'SCRIPTED'
        driver.expression = f'grip * {scale}'
    var.targets[0].id = rig
    var.targets[0].data_path = f'pose.bones["Weapon"]["Grip.{side}"]'
    return driver


def shoulder_rig(rig, side, sign):
    # Measure the elbow's excursion relative to the clavicle. This excludes
    # chest motion and axial arm twist, which otherwise pulls plates inwards.
    pose = rig.pose.bones
    def slide(name, path, axis, amount, factor='min(travel / 0.18, 1.35)'):
        drv = pose[name+'.'+side].driver_add(path, axis).driver
        var = drv.variables.new()
        var.name, var.type = 'travel', 'LOC_DIFF'
        for target, bone in zip(var.targets, ('Forearm', 'SleeveRest')):
            target.id, target.bone_target = rig, bone+'.'+side
        drv.expression = f'{amount} * {factor}'
        return drv

    follow = pose['Sleeve.'+side].constraints.new('DAMPED_TRACK')
    follow.target, follow.subtarget = rig, 'Forearm.'+side
    follow.track_axis, follow.influence = 'TRACK_Y', .96
    # Aim first, then slide the nested plates clear of the breastplate.
    offset = pose['Sleeve.'+side].constraints.new('COPY_LOCATION')
    offset.target, offset.subtarget = rig, 'Slide.'+side
    slide('Slide', 'location', 0, sign*.027)
    # The larger right wing clears the backplate by rolling around the arm.
    sleeve = slide('Sleeve', 'rotation_euler', 1, -.22 if sign==1 else .54,
                   'min(1,max(0,(travel-.215)/.105))')
    shoulder = pose['Clavicle.'+side]
    shoulder['PlateRoll'] = 0.
    shoulder.id_properties_ui('PlateRoll').update(
        subtype='ANGLE', min=-.52, max=.52, default=0.,
        description='Additional rotation of the nested shoulder plates around the sleeve')
    trim = sleeve.variables.new()
    trim.name, trim.type = 'trim', 'SINGLE_PROP'
    trim.targets[0].id = rig
    trim.targets[0].data_path = shoulder.path_from_id('["PlateRoll"]')
    sleeve.expression += ' + trim'
    slide('Pauldron', 'location', 1, .004)
    slide('Pauldron', 'rotation_euler', 2, sign*.055)


def articulated_plates(rig, side):
    # Rotation differences use a neutral reference in the proximal segment's
    # frame. No plate scales or shears when the foot rolls or the wrist turns.
    def hinge(name, path, axis, ref, target, limit, amount):
        driver = rig.pose.bones[name+'.'+side].driver_add(path,axis).driver
        variable = driver.variables.new()
        variable.name, variable.type = 'bend', 'ROTATION_DIFF'
        for value, joint in zip(variable.targets, (ref,target)):
            value.id, value.bone_target = rig, joint+'.'+side
        driver.expression = f'{amount} * min(bend/{limit},1)'

    hinge('Bracer','location',1,'WristRest','Hand',1.25,.011)
    hinge('Greave','rotation_euler',0,'AnkleRest','Foot',.32,.100)
    hinge('Greave','location',1,'AnkleRest','Foot',.32,.005)


def controls(rig):
    pose = rig.pose.bones
    for p in pose:
        p.lock_scale = (True,)*3
        p.lock_location = (not p.name.startswith(('Root','COG','IK.','Pole.','Weapon')),)*3
        p.rotation_mode = 'XYZ'
    for side, s in SIDES.items():
        key = 'Grip.'+side
        pose['Weapon'][key] = 0.0
        pose['Weapon'].id_properties_ui(key).update(min=0., max=1., default=0.,
            description='0 = independent hand IK, 1 = locked on Vespers with curled fingers')
        pose['Roll.'+side].lock_rotation = (True,False,True)

        def link(bone, kind, target):
            con = pose[bone+'.'+side].constraints.new(kind)
            con.target, con.subtarget = rig, target+'.'+side
            return con

        shoulder_rig(rig, side, s)
        articulated_plates(rig, side)
        link('ElbowBase', 'COPY_LOCATION', 'ElbowGuard')
        lock = link('IK.Hand','COPY_TRANSFORMS','Grip')
        lock.name = 'Lock wrist to weapon'
        drive(rig, lock, 'influence', side)
        for upper, lower, distal in [('UpperArm','Forearm','Hand'),('Thigh','Shin','Foot')]:
            target = 'AnkleTarget' if distal == 'Foot' else 'IK.Hand'
            ik = link(lower, 'IK', target)
            ik.chain_count, ik.use_stretch = 2, False
            ik.pole_target, ik.pole_subtarget = rig, 'Pole.'+distal+'.'+side
            a, b = (pose[name+'.'+side].bone for name in (upper,lower))
            pole = pose[ik.pole_subtarget].bone.head_local
            normal = (b.tail_local-a.head_local).cross(pole-a.head_local)
            axis = a.matrix_local.to_3x3().col[1]
            x = a.matrix_local.to_3x3().col[0]
            aim = normal.cross(axis).normalized()
            ik.pole_angle = -math.atan2(axis.dot(x.cross(aim)), x.dot(aim))
            link(distal,'COPY_ROTATION',target)
        for pivot in ('Heel', 'Ball'):
            pose[pivot+'.'+side].lock_rotation = (False, True, True)
        roll = link('Toe', 'COPY_ROTATION', 'Ball')
        roll.owner_space = roll.target_space = 'LOCAL'
        roll.mix_mode, roll.invert_x = 'BEFORE', True
        for name, target, k in [('Kneecap','Shin',.52),('Tasset','Thigh',.48)]:
            follow = link(name, 'COPY_ROTATION', target)
            follow.owner_space = follow.target_space = 'LOCAL'
            follow.influence = k
        pose['Curl.'+side].rotation_euler.z = s
        def distance_driver(driver):
            gap = driver.variables.new()
            gap.name, gap.type = 'gap', 'LOC_DIFF'
            for target, joint in zip(gap.targets, ('IK.Hand','Grip')):
                target.id, target.bone_target = rig, joint+'.'+side
            return 'min(1,max(0,(.095-gap)/.045))'

        # Spread the outside digits clear of the pommel and the guard collar.
        for digit, spread in [('Thumb',.33),('Index',.045),('Little',-.075)]:
            root = pose[digit+'.1.'+side]
            driver = root.driver_add('rotation_euler', 0).driver
            driver.expression = f'{spread} * ' + distance_driver(driver)
        for finger in FINGERS:
            for i in range(3):
                curl = link(f'{finger}.{i+1}', 'COPY_ROTATION', 'Curl')
                curl.owner_space = curl.target_space = 'LOCAL'
                curl.mix_mode = 'BEFORE'
                amount = CURL[finger][i]
                driver = drive(rig, curl, 'influence', side, amount)
                if finger == 'Thumb':
                    # Open the opposed thumb away from the hilt. Restore the
                    # relaxed curl only after the hand clears the leather.
                    reach = .13 if i == 0 else 0.
                    driver.expression = f'grip*{amount} + (1-grip)*{amount+reach}*' + distance_driver(driver)
    bpy.context.view_layer.update()


def widgets(rig):
    # Unlinked widget meshes are drawn only by Blender's pose controls.
    def shape(name, paths):
        verts, edges = [], []
        for line in paths:
            start = len(verts)
            verts.extend(line)
            edges.extend((j,j+1) for j in range(start,len(verts)-1))
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(verts, edges, [])
        return bpy.data.objects.new('Widget.'+name, mesh)

    circle = [(math.cos(i*math.pi/24),math.sin(i*math.pi/24),0) for i in range(49)]
    ring = shape('Ring',[circle])
    root = shape('Root',[circle, [(-.13,-1,0),(0,-1.18,0),(.13,-1,0)]])
    box = shape('Box', [[(x,y,z) for x,y in [(-1,-1),(-1,1),(1,1),(1,-1),(-1,-1)]] for z in [-1,1]] +
                [[(x,y,-1),(x,y,1)] for x in [-1,1] for y in [-1,1]])
    orb = shape('Sphere',[circle,[(x,0,y) for x,y,_ in circle],[(0,x,y) for x,y,_ in circle]])
    blade = shape('Sword', [[(-.08,-.11,0),(.08,-.11,0),(.08,.09,0),(.58,.09,0),(.58,.16,0),
                             (.09,.16,0),(.09,.8,0),(0,1,0),(-.09,.8,0),(-.09,.16,0),(-.58,.16,0),
                             (-.58,.09,0),(-.08,.09,0),(-.08,-.11,0)], circle])
    for p in rig.pose.bones:
        n = p.name
        p.bone.color.palette = ('THEME04' if n.endswith('.L') else 'THEME03' if n.endswith('.R') else 'THEME09')
        if n.startswith(('Socket.', 'Curl','Grip.')):
            p.bone.hide_select = True
            continue
        visual, size, offset = None, None, (0,0,0)
        if n == 'Root':
            visual,size = root,(.265,.225,.265)
        elif n == 'COG':
            visual,size = box,(.196,.151,.033)
            p.bone.color.palette = 'THEME02'
        elif n == 'Weapon':
            visual,size = blade,(.125,.142,.125)
            p.bone.color.palette = 'THEME02'
        elif n.startswith('Roll.'):
            visual,size = ring,(.057,)*3
        elif n.startswith('Pole.'):
            visual,size = orb,(.023,)*3
        elif n.startswith('IK.Hand'):
            visual,size,offset = box,(.048,.055,.052),(0,.042,0)
        elif n.startswith('IK.Foot'):
            visual,size,offset = box,(.051,.111,.044),(0,.065,-.01)
        elif n.startswith(('Heel.', 'Ball.')):
            visual,size = orb,(.062,.012,.012)
        elif n in ('Pelvis','Spine','Spine.01','Chest','Neck','Head'):
            radius = {'Pelvis':.16, 'Spine':.133, 'Spine.01':.14, 'Chest':.20, 'Neck':.101,'Head':.114}[n]
            visual,size = ring,(radius,radius*.85,radius)
            offset = (0,p.length*.63,0)
        if visual:
            p.custom_shape = visual
            p.use_custom_shape_bone_size = False
            p.custom_shape_scale_xyz = size
            p.custom_shape_translation = offset
            if visual in (ring,root) or n=='COG':
                p.custom_shape_rotation_euler.x = math.pi/2
    rig.data.collections['Cloth'].is_visible = False
    rig.data.collections['Digits'].is_visible = False


def smooth(t):
    t = min(1., max(0., t))
    return t*t*(3.-2.*t)


def fabric_weights(name, p):
    x,y,z = p
    if name == 'Hood':
        neck = smooth((1.044-z)/.065)
        nape = .6*smooth((y-.030)/.045)*smooth((1.090-z)/.044)
        lower = smooth((1.050-z)/.032)
        return {'Head': (1-neck)*(1-nape), 'Neck': neck*(1-nape),
                'Nape0': nape*(1-lower), 'Nape1': nape*lower}
    if name == 'Cape | Folded mantle':
        neck = .52*smooth((z-.96)/.05)
        side = .52*smooth((abs(x)-.055)/.11)
        return {'Chest': (1-neck)*(1-side), 'Neck': neck*(1-side),
                'Clavicle.'+('L' if x>0 else 'R'): side}
    # Three overlapping panels. Leave the shoulder seam locked to the chest.
    t = min(3.99, max(0., (.952-z)/.232))
    row = int(t)
    v = smooth(t-row)
    u = smooth(abs(x)/(.116+.030*t))
    weights = {}
    for lane, share in [('C',1-u), ('L' if x>0 else 'R',u)]:
        for i,w in [(row-1,1-v),(row,v)]:
            bone = 'Chest' if i<0 else f'Cape{i}.{lane}'
            weights[bone] = weights.get(bone,0.) + w*share
    return weights


def lining(obj):
    # Only the separate doublet meshes bend. Trim inset into steel stays with it.
    name = obj.name
    side = '.' + name[-1]
    if name.startswith('Hip.'):
        def hips(p):
            thigh = smooth((.644-p.z)/.083) * (.25+.75*smooth(abs(p.x)/.075))
            waist = smooth((p.z-.647)/.078)
            left = smooth((p.x+.032)/.064)
            return {'Thigh.L': thigh*left, 'Thigh.R': thigh*(1-left),
                    'Pelvis': 1-thigh-waist, 'Spine': waist}
        return hips if name.startswith(('Hip.Gusset','Hip.Backing','Hip.Flex')) else None
    if name.startswith('Cuisse.Flex.'):
        lower, upper, start, end = 'Shin'+side, 'Thigh'+side, .335, .415
    elif name.startswith(('Elbow.Doublet.', 'Couter.Lining.')):
        lower, upper, start, end = 'Forearm'+side, 'UpperArm'+side, .705, .774
    elif name.startswith('Underlap.'):
        lower, upper, start, end = 'Hand'+side, 'Forearm'+side, .605, .662
    elif name.endswith('.Arm.Padding'):
        lower, upper, start, end = 'UpperArm.'+name[0], 'Sleeve.'+name[0], .798, .911
    elif name in ('Waist.Return', 'Cuirass.Waist.Lining'):
        lower, upper, start, end = 'Spine', 'Spine.01', .681, .760
    elif name == 'Cuirass.Doublet':
        lower, upper, start, end = 'Spine.01', 'Chest', .759, .839
    elif name.startswith(('Gorget.Padding', 'Breast.Lip', 'Back.Lip')):
        lower, upper, start, end = 'Chest', 'Neck', .922, .994
    else:
        return None

    def seam(p):
        blend = smooth((p.z-start)/(end-start))
        return {lower: 1-blend, upper: blend}
    return seam


def plate(collection, obj):
    name = obj.name
    code = collection[:2]
    side = 'L' if (obj.matrix_world @ (sum(map(Vector,obj.bound_box),Vector())/8)).x > 0 else 'R'
    if code == '07':
        if name.startswith(('Left.Low','Right.Low')):
            return 'Tasset.'+side
        return 'Pelvis'
    if code == '09':
        return 'Spine.01' if name.startswith('Lumbar.') else 'Chest'
    if code == '14':
        return 'Chest'
    if collection=='13 | Helmet':
        return 'Head'
    if code == '13':
        fields = name.split('.')
        if fields[0] in FINGERS:
            return fields[0]+'.'+('1' if fields[1]=='Knuckle' else fields[1])+'.'+side
        return 'Hand.'+side
    if code == '05' and name.startswith(('Toe.', 'Vine.', 'Sabatons.Vamp')):
        return 'Toe.'+side
    if code == '12' and name.startswith('Vambrace.'):
        return 'Bracer.'+side
    joint = {'02':'Kneecap', '04':'Greave', '05':'Foot', '06':'Thigh',
             '10':'Pauldron', '11':'Sleeve', '12':'Forearm'}[code]
    return joint+'.'+side


def paint(obj, weights):
    # Batch equal coefficients to keep the high-detail cloth editable.
    batches = {}
    for i, values in enumerate(weights):
        for name, w in values.items():
            if w > 0:
                batches.setdefault((name,float(w)),[]).append(i)
    for (name, w), indices in batches.items():
        group = obj.vertex_groups.get(name) or obj.vertex_groups.new(name=name)
        group.add(indices,w,'REPLACE')


def hinge(obj, side, rig):
    # Cut the vamp and its metal inlays across the metatarsal line. Duplicate
    # the seam vertices so every polygon is rigid on exactly one plate.
    toe = rig.data.bones['Toe.'+side]
    pivot = toe.head_local
    forward = (toe.tail_local-pivot).normalized()
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    cut = bmesh.ops.bisect_plane(bm, geom=[*bm.verts,*bm.edges,*bm.faces],
                                 plane_co=pivot, plane_no=forward, dist=1e-7)
    edges = [e for e in cut['geom_cut'] if isinstance(e, bmesh.types.BMEdge)]
    bmesh.ops.split_edges(bm, edges=edges)
    bm.verts.index_update()
    fore = set()
    for face in bm.faces:
        if (face.calc_center_median()-pivot).dot(forward) > 0:
            fore.update(v.index for v in face.verts)
    bm.to_mesh(mesh)
    bm.free()
    names = ['Foot.'+side,'Toe.'+side]
    weights = [names[v.index in fore] for v in mesh.vertices]
    paint(obj, ({name:1.} for name in weights))
    return weights


def bind_marks(marks, plates):
    # A single scuff mesh can span both arms or several articulated digits.
    # Transfer the nearest plate's assignment without smoothing any steel.
    names = sorted({name for label in plates.values()
                    for name in ([label] if isinstance(label,str) else label)})
    if len(names) == 1:
        for obj in marks:
            rigid(obj, names[0])
        return
    tree = KDTree(sum(len(o.data.vertices) for o in plates))
    for piece, bone in plates.items():
        for v in piece.data.vertices:
            tree.insert(v.co, names.index(bone if isinstance(bone,str) else bone[v.index]))
    tree.balance()
    for obj in marks:
        # Keep each connected scratch together, even at a joint.
        mesh = obj.data
        links = [[] for v in mesh.vertices]
        for e in mesh.edges:
            a,b = e.vertices
            links[a].append(b)
            links[b].append(a)
        labels = [None]*len(links)
        for start in range(len(links)):
            if labels[start] is not None:
                continue
            island = [start]
            labels[start] = True
            votes = [0.]*len(names)
            for i in island:
                _,k,d = tree.find(mesh.vertices[i].co)
                votes[k] += 1/(.0001+d)
                for j in links[i]:
                    if labels[j] is None:
                        labels[j] = True
                        island.append(j)
            label = names[votes.index(max(votes))]
            for i in island:
                labels[i] = label
        paint(obj, ({name:1.} for name in labels))


def rigid(obj, name):
    obj.vertex_groups.new(name=name).add(list(range(len(obj.data.vertices))),1.,'REPLACE')


def bind(rig, body):
    for collection in body.children:
        marks, plates = [], {}
        for obj in collection.objects:
            if obj.type != 'MESH':
                continue
            world = obj.matrix_world.copy()
            obj.parent = None
            obj.matrix_parent_inverse.identity()
            obj.matrix_world = Matrix.Identity(4)
            obj.data.transform(world)
            if world.to_3x3().determinant() < 0:
                obj.data.flip_normals()
            if collection.name == '12 | Cape':
                paint(obj, (fabric_weights(obj.name,v.co) for v in obj.data.vertices))
            elif weights := lining(obj):
                paint(obj, (weights(v.co) for v in obj.data.vertices))
            elif obj.name.startswith('Sole.'):
                # Flexible boot sole under the rigid sabaton.
                side = obj.name[-1]
                toe = rig.data.bones['Toe.'+side]
                axis = (toe.tail_local-toe.head_local).normalized()
                blend = (smooth(.5+(v.co-toe.head_local).dot(axis)/.012) for v in obj.data.vertices)
                paint(obj, ({'Toe.'+side:t,'Foot.'+side:1.-t} for t in blend))
            elif 'Rubs and nicks' in obj.name or obj.name.startswith('Filigree |'):
                marks.append(obj)
            else:
                plates[obj] = plate(collection.name, obj)
                if plates[obj].startswith('Toe.'):
                    plates[obj] = hinge(obj, plates[obj][-1], rig)
                else:
                    rigid(obj, plates[obj])
            obj.parent = rig
            obj.modifiers.new('Hero1 Skin','ARMATURE').object = rig
        if marks:
            bind_marks(marks, plates)


def attach_sword(rig):
    with bpy.data.libraries.load(str(source('vespers')), link=False) as (lib, local):
        local.collections = [name for name in lib.collections if name=='Vespers | 晚祷']
    sword = local.collections[0]
    bpy.context.scene.collection.children.link(sword)
    mount = next(o for o in sword.objects if o.type=='EMPTY')
    # Preserve the assembled grip's local frame under the weapon bone.
    original = mount.matrix_basis.copy()
    mount.parent = rig
    mount.parent_type = 'BONE'
    mount.parent_bone = 'Weapon'
    bpy.context.view_layer.update()
    mount.matrix_world = Matrix.Translation(SWORD_CENTER-AXIS*.931) @ BLADE.to_4x4() @ original
    bpy.context.view_layer.update()
    return sword


def build(output):
    if output.exists() or output.suffix != '.blend':
        raise FileExistsError(output)
    bpy.ops.wm.open_mainfile(filepath=str(source('assembly')), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    bpy.ops.object.select_all(action='DESELECT')
    meshes = [o for o in scene.objects if o.type=='MESH']
    assert len(meshes)==711
    body = bpy.data.collections.new('Hero1 | Body')
    scene.collection.children.link(body)
    parts = {c for obj in meshes for c in obj.users_collection}
    for c in sorted(parts, key=lambda c:c.name):
        for parent in [scene.collection, *bpy.data.collections]:
            if c.name in parent.children:
                parent.children.unlink(c)
        body.children.link(c)
    rig = bpy.data.objects.new('Hero1.Rig',bpy.data.armatures.new('Hero1'))
    scene.collection.objects.link(rig)
    skeleton(rig)
    controls(rig)
    widgets(rig)
    bind(rig,body)
    bpy.context.view_layer.update()
    for obj in list(scene.objects):
        if obj.type=='EMPTY':
            bpy.data.objects.remove(obj, do_unlink=True)
        elif obj.type in ('CAMERA','LIGHT'):
            obj.hide_set(True)
    attach_sword(rig)
    rig.pose.bones['COG'].location.y = -.015
    bpy.context.view_layer.update()
    for side in SIDES:
        wrist = rig.pose.bones['IK.Hand.'+side]
        wrist.matrix = rig.pose.bones['Grip.'+side].matrix.copy()
        rig.pose.bones['Weapon']['Grip.'+side] = 1.0
    rig.update_tag()
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    rig.data.bones.active = rig.data.bones['Weapon']
    rig.pose.bones['Weapon'].select = True
    deps = PROFILE['dependencies']
    rig['sources'] = f"Hero1 assembly {deps['assembly'].upper()} / Vespers {deps['vespers'].upper()}"
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=='VIEW_3D':
                view = area.spaces.active
                view.overlay.show_relationship_lines = False
                view.overlay.show_extras = False
                view.shading.type = 'SOLID'
                view.shading.color_type = 'MATERIAL'
                view.region_3d.view_location = (0,0,.78)
                view.region_3d.view_distance = 2.36
                view.region_3d.view_rotation = Vector((-.5,1,-.24)).to_track_quat('-Z','Y')
                view.region_3d.view_perspective = 'ORTHO'
            elif area.type=='PROPERTIES':
                area.spaces.active.context = 'OBJECT'
    notes = bpy.data.texts.new('Hero1 - Controls')
    notes.write((ROOT / 'production/models/hero1/parts/rig/README.md').read_text(encoding='utf-8'))
    helper = bpy.data.texts.new('Hero1 - Match wrists.py')
    helper.write((ROOT / 'tools/hero1_match_hands.py').read_text(encoding='utf-8'))
    bpy.context.view_layer.update()
    author(rig)
    bpy.ops.wm.save_as_mainfile(filepath=str(output), compress=True, check_existing=False)


if __name__ == '__main__':
    build(Path(sys.argv[-1]).resolve())
