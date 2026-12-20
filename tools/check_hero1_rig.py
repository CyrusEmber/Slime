"""Blender background check of the saved Hero1 rig. All poses are in memory."""
from math import degrees, hypot, radians
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree


rig = bpy.data.objects['Hero1.Rig']
body = bpy.data.collections['Hero1 | Body'].all_objects
pose = rig.pose.bones
weapon = pose['Weapon']
sides = ('L', 'R')
cloth = ('Hood', 'Cape | Folded mantle', 'Cape | Ashen Pilgrim')
fingers = ('Index', 'Middle', 'Ring', 'Little', 'Thumb')


def update():
    rig.update_tag()
    bpy.context.view_layer.update()


def check_weights():
    assert len(body) == 711
    linings = 0
    for obj in body:
        assert obj.type == 'MESH' and obj.find_armature() == rig, obj.name
        bones = {g.index for g in obj.vertex_groups if g.name in pose}
        mats = [m.name.split('|')[-1].strip().split('.')[0] for m in obj.data.materials]
        lining = 'Doublet' in mats and {mats[f.material_index] for f in obj.data.polygons} == {'Doublet'}
        linings += lining
        flexible = obj.name in cloth or obj.name.startswith('Sole.') or lining
        mixed = 0
        for v in obj.data.vertices:
            w = [g.weight for g in v.groups if g.group in bones and g.weight > 0]
            assert len(w) <= 4 and abs(sum(w)-1) < .00001, (obj.name,v.index,w)
            mixed += len(w) > 1
        assert bool(mixed) == flexible, (obj.name,mixed)
        if not flexible and len(bones) > 1:
            # One weight per vertex can still stretch a triangle across bones.
            labels = [next(g.group for g in v.groups if g.group in bones and g.weight > 0)
                      for v in obj.data.vertices]
            assert all(labels[e.vertices[0]] == labels[e.vertices[1]] for e in obj.data.edges), obj.name
        if obj.name in cloth:
            print('Smooth vertices', obj.name, mixed)
    assert linings == 26, linings
    assert all(p.custom_shape for p in pose if p.name.startswith(('IK.', 'Pole.', 'COG', 'Weapon','Heel.','Ball.')))
    assert not bpy.data.libraries
    print('Bound', len(body), 'soft liners', linings, 'controls and bones', len(pose))


def grasp(side):
    # Compare the actual asset's grip axis, not the wrist target alone.
    mount = bpy.data.objects['Vespers | Grip pivot'].matrix_world
    sign = 1 if side=='L' else -1
    contact = mount @ Vector((0,0,sign*.040-.001))
    err = (pose['Socket.'+side].head-contact).length
    assert err < .0006, (side, 'grip drift', err)
    for finger in fingers:
        for i in range(1,4):
            b = pose[f'{finger}.{i}.{side}']
            for point in (b.head,b.tail):
                local = mount.inverted() @ point
                assert hypot(local.x,local.y) > .016, (finger, local)
        tip = mount.inverted() @ b.tail
        assert hypot(tip.x,tip.y) < .028, (finger, tip)
    return err


def translate(bone, xyz):
    bone.matrix = Matrix.Translation(xyz) @ bone.matrix


def evaluated(name):
    return bpy.data.objects[name].evaluated_get(bpy.context.evaluated_depsgraph_get())


def surface(name):
    obj = evaluated(name)
    return BVHTree.FromPolygons([obj.matrix_world @ v.co for v in obj.data.vertices],
                                [f.vertices[:] for f in obj.data.polygons])


def check_contact():
    handles = [surface(o.name) for o in bpy.data.objects['Vespers | Grip pivot'].children
               if o.name.startswith('Grip |')]
    assert len(handles) == 5
    for obj in body:
        if obj.name.startswith(tuple(f+'.' for f in fingers)+('Palm.','Glove.')):
            part = surface(obj.name)
            assert not any(part.overlap(handle) for handle in handles), obj.name


def plate_clearance():
    # Body objects have identity transforms. Use their evaluated BVHs directly.
    graph = bpy.context.evaluated_depsgraph_get()
    trees = {}
    def hull(name):
        if name not in trees:
            trees[name] = BVHTree.FromObject(body[name],graph)
        return trees[name]

    def clear(a, *others):
        for b in others:
            assert not hull(a).overlap(hull(b)), (bpy.context.scene.frame_current, a, b)

    torso = ('Breast.Shell','Back.Shell','Hood')
    for s in sides:
        shell = 'Pauldron.'+s
        clear(shell, *torso)
        for i in '01':
            clear(s+'.Lame.'+i, shell, *torso)
        for part in ('Dorsal','Volar'):
            clear('Vambrace.'+part+'.'+s,'Metacarpal.'+s,'Couter.'+s,'Breast.Shell')
        instep = 'Sabatons.Instep.1' + ('.R' if s=='R' else '')
        clear('Greave.Shell.'+s, instep, 'Sabatons.Counter.'+s, 'Sabatons.Vamp.'+s,
              'Knee.Cap.'+s, 'Knee.Lappet.'+s, 'Cuisse.Shell.'+s)


def check_roll():
    def low(name):
        return min(v.co.z for v in evaluated(name).data.vertices)
    for s in sides:
        for control, angle in [('Toe',20),('Heel',15),('Ball',-15)]:
            pivot = pose[control+'.'+s]
            pivot.rotation_euler.x = radians(angle)
            update()
            toe, heel = low('Toe.Return.'+s), low('Heel.'+s)
            assert low('Sabatons.Vamp.'+s) > .008
            assert low('Sole.'+s) > -.0005 and heel > -.0005
            if control == 'Ball':
                assert heel > .01 and .010 < toe < .012
            else:
                assert toe > .035 and abs(heel) < .0005
            pivot.rotation_euler.x = 0
            update()


def check_guard():
    check_contact()
    check_roll()
    before = weapon.matrix.copy()
    for turn in (0,-20,20):
        pose['Chest'].rotation_euler.y = radians(turn)
        update()
        plate_clearance()
        for s in sides:
            grasp(s)
    pose['Chest'].rotation_euler.y = 0
    translate(pose['COG'], (0,0,.01))
    update()
    for s in sides:
        assert abs(min(v.co.z for v in evaluated('Sole.'+s).data.vertices)) < .0002
    translate(pose['COG'], (0,0,-.01))
    translate(weapon, (0,-.03,0))
    update()
    for s in sides:
        grasp(s)
    weapon.matrix = before
    update()
    for step in (0., .5, 1.):
        for s in sides:
            weapon['Grip.'+s] = step
        update()
        check_contact()
        for s in sides:
            assert (pose['Hand.'+s].head-pose['Grip.'+s].head).length < .0002
    print('Guard, release, shoulder clearance and foot roll passed')


def check_animation():
    scene = bpy.context.scene
    action = rig.animation_data.action
    assert action and action.name == 'Hero1 | 踏步纵斩'
    assert scene.render.fps == 30 and scene.frame_end == 100
    mount = bpy.data.objects['Vespers | Grip pivot']
    # The pommel sweeps towards the chest as the sword is brought back up.
    scene.frame_set(1)
    pommel = [surface(o.name) for o in mount.children if o.name.startswith(('Pommel','Finial'))]
    assert pommel
    initial_mount = mount.matrix_world.copy()
    first = {}
    worst = dict(grip=0., ankle=0., bend=0.)
    plant = None
    for frame in range(1,102):
        scene.frame_set(frame)
        if frame == 1:
            first = {b.name:b.matrix.copy() for b in pose}
        plate_clearance()
        chest = evaluated('Breast.Shell')
        local = initial_mount @ mount.matrix_world.inverted() @ chest.matrix_world
        shell = BVHTree.FromPolygons([local @ v.co for v in chest.data.vertices],
                                     [f.vertices[:] for f in chest.data.polygons])
        assert not any(shell.overlap(part) for part in pommel), (frame, 'pommel at chest')
        if frame in (19,34,43,49,54,77):
            check_contact()
        for s in sides:
            worst['grip'] = max(worst['grip'],grasp(s)*1000)
            assert abs(degrees(pose['Roll.'+s].rotation_euler.y)) < (55 if s=='L' else 28), (frame,s)
            arm, hand = pose['Forearm.'+s], pose['Hand.'+s]
            worst['bend'] = max(worst['bend'],degrees(arm.vector.angle(hand.vector)))
            dist = (pose['Foot.'+s].head-pose['AnkleTarget.'+s].head).length
            worst['ankle'] = max(worst['ankle'], dist*1000)
            for label in ('Heel.', 'Sole.'):
                assert min(v.co.z for v in evaluated(label+s).data.vertices) > -.0005, (frame,s,label)
        if frame == 38:
            plant = pose['Foot.L'].head.copy()
        if 38 <= frame <= 71:
            assert (pose['Foot.L'].head-plant).length < .0002
        if frame == 41:
            rear_load = pose['Shin.R'].vector.angle(pose['Thigh.R'].vector)
            for s in sides:
                assert pose['Clavicle.'+s].matrix_basis.to_quaternion().angle > radians(6), s
        if frame == 46:
            assert rear_load - pose['Shin.R'].vector.angle(pose['Thigh.R'].vector) > radians(8)
        if 54 <= frame <= 70:
            assert pose['UpperArm.R'].vector.angle(pose['Forearm.R'].vector) > radians(35), frame
        tip = mount.matrix_world @ Vector((0,0,-.932))
        assert tip.z > .02
        if 47 <= frame <= 51:
            travel = (tip-previous).normalized()
            assert abs(travel.dot(mount.matrix_world.col[1].xyz)) < .20, frame
        previous = tip
    assert worst['ankle'] < .2 and worst['grip'] < .2 and worst['bend'] < 60, worst
    assert max((b.matrix.translation-first[b.name].translation).length for b in pose) < .0001
    print('100 frames and loop boundary passed. Peak errors in mm and wrist bend in degrees', worst)
    scene.frame_set(1)
    rig.animation_data.action = None
    update()


def check_pose():
    update()
    assert all(weapon['Grip.'+s]==1 for s in sides)
    check_guard()
    errors = [grasp(s) for s in sides]
    # Translate and roll the weapon. Neither the mounting point nor the wrap may slip.
    weapon.location.x += .010
    weapon.rotation_euler.y += .12
    update()
    errors.extend(grasp(s) for s in sides)
    exec(bpy.data.texts['Hero1 - Match wrists.py'].as_string(), {'__name__':'__main__'})
    for k in (.75, .5, .25, 0.):
        weapon['Grip.L'] = k
        update()
        errors.append(grasp('R'))
        assert (pose['Hand.L'].head-pose['Grip.L'].head).length < .0001
    weapon.matrix_basis = Matrix.Identity(4)
    weapon['Grip.R'] = 0.
    pose['COG'].matrix_basis = Matrix.Identity(4)
    update()
    for s in sides:
        pose['IK.Hand.'+s].matrix_basis = Matrix.Identity(4)
        pole = pose['Pole.Hand.'+s]
        pole.matrix = pole.bone.matrix_local.copy()
    update()
    rest = max((p.tail-p.bone.tail_local).length for p in pose if p.bone.use_deform)
    assert rest < .00005, rest
    feet = {s:pose['Foot.'+s].head.copy() for s in sides}
    for s in sides:
        translate(pose['IK.Hand.'+s], (0,-.054,.039))
    update()
    for s in sides:
        assert (pose['Hand.'+s].head-pose['IK.Hand.'+s].head).length < .0002
        pose['IK.Hand.'+s].matrix_basis = Matrix.Identity(4)
    translate(pose['COG'], (.026,.012,-.083))
    update()
    for s in sides:
        assert (pose['Foot.'+s].head-feet[s]).length < .0002
        assert pose['Shin.'+s].head.y < -.10
    for s in sides:
        translate(pose['IK.Foot.'+s],(0,-.062,.025))
    update()
    for s in sides:
        assert (pose['Foot.'+s].head-pose['IK.Foot.'+s].head).length < .0002
    before = pose['Toe.L'].tail.copy()
    pose['Toe.L'].rotation_euler.x += .25
    pose['Head'].rotation_euler.x -= .32
    pose['Cape1.C'].rotation_euler.x += .19
    update()
    assert (pose['Toe.L'].tail-before).length > .01
    assert (pose['Cape3.C'].tail-pose['Cape3.C'].bone.tail_local).length > .1
    assert all(c.is_valid for bone in pose for c in bone.constraints)
    assert all(c.driver.is_valid for c in rig.animation_data.drivers)
    print('Pose checks passed. Max two-hand error (mm)', max(errors)*1000, 'rest drift (mm)', rest*1000)


check_weights()
check_animation()
check_pose()
