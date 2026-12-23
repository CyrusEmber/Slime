"""Build the Hero1 Solar Wheel blocking study. Blender -b -P tools/hero1_solar_wheel.py -- new.blend [frames]"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import hero1_rig as hero

V = Vector
rad = math.radians


def turn(degrees, axis='Z'):
    return Matrix.Rotation(rad(degrees), 3, axis)


def proxy(body, rig):
    # All shapes are authored in the same rest space as the production skeleton.
    materials = []
    for name, rgb in [('Ivory', (.76,.76,.71)), ('Joints', (.055,.065,.085)),
                      ('Ochre', (.85,.40,.09)), ('Steel', (.45,.56,.67)), ('Wine', (.33,.038,.026))]:
        mat = bpy.data.materials.new(name)
        mat.diffuse_color = (*rgb,1)
        materials.append(mat)

    def shell(bone, a, b, rings, mat=0, sides=16, axes=None):
        a, b = V(a), V(b)
        axes = axes or (b-a).to_track_quat('Z','Y').to_matrix()
        vertices, faces = [], []
        for i,(t,x,y) in enumerate(rings):
            for j in range(sides):
                theta = math.tau*j/sides
                vertices.append(a.lerp(b,t)+axes@V((x*math.cos(theta),y*math.sin(theta),0)))
                if i:
                    m, n = i*sides+j, i*sides+(j+1)%sides
                    faces.append((m-sides,n-sides,n,m))
        faces.extend([tuple(reversed(range(sides))),tuple(range(len(vertices)-sides,len(vertices)))])
        data = bpy.data.meshes.new(bone)
        data.from_pydata(vertices,[],faces)
        data.materials.append(materials[mat])
        for poly in data.polygons:
            poly.use_smooth = sides>6 and poly.index < len(faces)-2
        obj = bpy.data.objects.new(bone,data)
        body.objects.link(obj)
        obj.vertex_groups.new(name=bone).add(list(range(len(vertices))),1.,'REPLACE')
        obj.parent = rig
        obj.modifiers.new('Hero1','ARMATURE').object = rig

    def pad(bone, center, x,y,z, mat=1):
        shell(bone,V(center)-V((0,0,z)),V(center)+V((0,0,z)),
              [((1-math.cos(t))/2,x*math.sin(t),y*math.sin(t)) for t in
               (.07,.45,.82,1.18,1.57,1.96,2.32,2.69,3.07)],mat,axes=Matrix.Identity(3))

    pad('Pelvis',(0,0,.612),.145,.099,.096)
    pad('Spine',(0,0,.688),.109,.08,.085)
    pad('Spine.01',(0,0,.758),.115,.087,.075)
    shell('Chest',(0,0,.745),(0,0,.964),[(0,.105,.078),(.38,.151,.108),(.7,.174,.116),(.88,.153,.09),(1,.067,.068)],axes=Matrix.Identity(3))
    pad('Chest',(0,-.115,.886),.027,.008,.027,2)
    pad('Neck',(0,0,.976),.056,.055,.072)
    pad('Head',(0,-.008,1.078),.09,.098,.115,0)
    pad('Head',(0,-.085,1.08),.078,.038,.032)
    pad('Head',(0,-.065,1.038),.066,.045,.052,0)
    for side,sign in hero.SIDES.items():
        for limb,r,s in [('Thigh',.081,.054),('Shin',.062,.036),
                         ('UpperArm',.053,.038),('Forearm',.043,.027)]:
            bone = rig.data.bones[limb+'.'+side]
            a,b = bone.head_local,bone.tail_local
            pad(bone.name,a,r*.89,r*.89,r*.89)
            shell(bone.name,a,b,[(.04,.72*r,.8*r),(.23,r,r),(.47,.94*r,r),(.89,s,s),(.94,.86*s,.86*s)])
        pad('Pauldron.'+side,(sign*.176,.004,.925),.077,.085,.072,4 if sign<0 else 3)
        pad('Hand.'+side,hero.mirror(hero.PALM,sign),.037,.049,.052)
        pad('Hand.'+side,hero.mirror(hero.WRIST,sign),.032,.032,.034,2)
        x = sign*.13
        shell('Foot.'+side,(x,-.037,.001),(x,.013,.113),
              [(0,.05,.11),(.22,.052,.113),(.48,.048,.103),(1,.037,.051)],1,axes=Matrix.Identity(3))
    # Blade, guard and grip use Vespers' native distances along the Weapon axis.
    rest = rig.data.bones['Weapon'].matrix_local
    def sword(a,b,r,s,mat,n=12):
        shell('Weapon',rest@V(a),rest@V(b),[(0,r,s),(1,r,s)],mat,n)
    sword((0,-.117,0),(0,.104,0),.014,.014,4)
    sword((0,-.125,0),(0,-.101,0),.024,.024,2)
    sword((-.137,.103,0),(.137,.103,0),.012,.015,2)
    pad('Weapon',rest@V((0,.103,0)),.037,.037,.037,2)
    shell('Weapon',rest@V((0,.11,0)),rest@V((0,.931,0)),
          [(0,.032,.011),(.74,.024,.008),(1,.0005,.0005)],3,4,
          rest.to_3x3()@turn(-90,'X'))


# frame, travel, pelvis height, hip yaw, shoulder yaw, lean,
# handle relative to chest base (cm), edge azimuth and elevation.
POSES = [
    (1,0,59,0,-6,1, (-28,7,-15), 175,-43),
    (6,6,54,8,-5,13, (-34,8,-14), 177,-40),
    (12,14,49,39,29,20, (-41,2,-9), 192,-32),
    (18,21,51,89,79,14, (-46,-5,3), 232,-13),
    (22,22,54,124,110,8, (-44,-10,11), 255,0),
    (25,23,54,161,146,4, (-36,-18,25), 258,10),
    (28,25,55,194,178,-3, (-19,-13,42), 232,14),
    (30,27,54,224,210,-6, (-6,-10,47), 203,9),
    (32,30,57,256,242,-8, (0,-7,48), 190,7),
    (35,39,62,303,293,-10, (0,-4,48), 178,10),
    (38,48,56,360,360,-6, (0,-9,48), 175,23),
    (40,53,52,363,352,6, (0,-23,38), 174,76),
    (41,55,49,367,357,14, (1,-28,14), 175,118),
    (42,57,46,370,364,23, (2,-30,1), 176,168),
    (43,58,44,372,369,31, (3,-29,-9), 179,210),
    (47,60,42,375,374,36, (2,-27,-13), 182,210),
    (52,59,43,374,373,33, (1,-27,-12), 181,210),
    (60,56,48,369,366,23, (0,-26,-9), 181,210),
]

# World-space ankle anchors in centimetres. Rotate over the planted leg.
FEET = {
    'L': [(1,12,-4,0,0),(6,12,1,6,10),(10,6,14,0,42),(19,6,14,0,101),
          (23,-4,13,4,136),(28,-10,24,0,211),(32,-10,24,0,260),
          (35,6,45,11,313),(38,11,54,6,348),(42,12,32,0,381),(60,12,32,0,381)],
    'R': [(1,-13,5,0,-9),(9,-13,5,0,12),(13,-12,21,5,54),(18,-3,32,0,99),
          (28,-3,32,0,205),(32,13,20,6,252),
          (35,-2,36,12,304),(38,-12,64,0,355),(60,-12,64,0,355)]
}
FREE = [(1,27,-18,-15),(12,35,-17,-6),(18,43,-7,4),(22,40,-4,16),
        (25,31,-10,23),(28,14,-19,26),(30,3,-15,29)]


def sample(keys, frame):
    for i,(a,b) in enumerate(zip(keys,keys[1:])):
        if frame <= b[0]:
            t = (frame-a[0])/(b[0]-a[0])
            left, right = keys[max(i-1,0)], keys[min(i+2,len(keys)-1)]
            for j,(x,y) in enumerate(zip(a[1:],b[1:]),1):
                # Bounded Hermite interpolation keeps planted controls still.
                delta = y-x
                def tangent(d, span):
                    return math.copysign(min(abs(delta),abs(d)*(b[0]-a[0])/span),delta) if d*delta>0 else 0
                m = tangent(x-left[j],a[0]-left[0])
                n = tangent(right[j]-y,right[0]-b[0])
                yield x + delta*t*t*(3-2*t) + t*(1-t)*((1-t)*m-t*n)
            return


def animate(rig):
    scene = bpy.context.scene
    scene.frame_start,scene.frame_end,scene.render.fps = 1,66,30
    pose = rig.pose.bones
    rig.animation_data_create().action = bpy.data.actions.new('Hero1 | 圣轮')
    for f,label in [(1,'拖剑'),(13,'展臂'),(20,'接剑'),(22,'蹬地'),(28,'落脚'),(46,'落剑'),(51,'卸力')]:
        scene.timeline_markers.new(label,frame=f)
    prior = {}
    def place(name,pos,axes=None):
        bone = pose[name]
        rest = bone.bone.matrix_local
        bone.location = rest.to_3x3().transposed()@(pos-rest.translation)
        bone.keyframe_insert('location',frame=f,group=name)
        if axes is not None:
            local = rest.to_3x3().transposed()@axes
            e = local.to_euler('XYZ',prior[name]) if name in prior else local.to_euler()
            prior[name] = e
            rotate(name,e)

    def rotate(name,e):
        pose[name].rotation_euler = e
        pose[name].keyframe_insert('rotation_euler',frame=f,group=name)

    keys = [(*k[:6],*k[6],*k[7:]) for k in POSES]
    timing = [(1,1),(13,18),(22,32),(28,38),(37,40),(46,43),(51,47),(66,60)]
    for f in range(1,67):
        t, = sample(timing,f)
        travel,h,hip,yaw,lean,x,y,z,az,el = sample(keys,t)
        origin = V((0,-travel,h))*.01
        place('COG',origin)
        rotate('Pelvis',(0,rad(hip),0))
        for name,w in [('Spine',.36),('Spine.01',.34),('Chest',.30)]:
            rotate(name,(rad(lean*w),rad((yaw-hip)*w),0))
        rotate('Head',(rad(-lean*.6),rad((hip-yaw)*.85),0))
        lift, = sample([(1,0),(18,6),(25,17),(28,35),(38,36),(42,5),(60,1)],t)
        for side,s in hero.SIDES.items():
            clav='Clavicle.'+side
            rest=pose[clav].bone.matrix_local.to_3x3()
            rotate(clav,(rest.transposed()@turn(-s*lift,'Y')@rest).to_euler())
            a,b,c,r = sample(FEET[side],t)
            foot = 'IK.Foot.'+side
            ankle = V((a,-b,c+7.8))*.01
            # Keep targets inside each two-bone chain's reach.
            base = origin+turn(hip)@V((s*.09,0,0))
            gap = ankle-base
            if gap.length>.535:
                ankle = base+gap.normalized()*.535
            place(foot,ankle,turn(r)@pose[foot].bone.matrix_local.to_3x3())
            place('Pole.Foot.'+side,base+turn(hip)@V((s*.1,-.52,-.21)))
        bpy.context.view_layer.update()
        root = pose['Chest'].head.copy()
        handle = root + turn(yaw)@V((x,y,z))*.01
        if t<=6 or t>=43:
            el = math.degrees(math.asin(-handle.z/.931))
            if t>=43:
                el = 180-el
        # Local Y is the blade. Local X spans the quillons.
        axes = turn(yaw+az)@turn(180-el,'X')@turn(90,'Y')
        place('Weapon',handle,axes)
        weapon = pose['Weapon']
        for side in hero.SIDES:
            # Align each wrist toward its shoulder around the grip axis.
            roll = 'Roll.'+side
            rest = pose[roll].bone.matrix_local
            initial = rest.inverted()@pose['Grip.'+side].bone.head_local
            target = rest.to_3x3().transposed()@weapon.bone.matrix_local.to_3x3()@axes.transposed()@(pose['UpperArm.'+side].head-handle)
            angle=math.atan2(initial.z,initial.x)-math.atan2(target.z,target.x)
            old = pose[roll].rotation_euler.y
            rotate(roll,(0,old+math.remainder(angle-old,math.tau),0))
            k = 'Grip.'+side
            weapon[k] = 1. if side=='R' else max(0,min(1,(t-26)/4))
            weapon.keyframe_insert('["'+k+'"]',frame=f,group='Weapon')
        if t<=30:
            place('IK.Hand.L',root+turn(yaw)@(V(list(sample(FREE,t)))*.01),
                  turn(yaw)@pose['IK.Hand.L'].bone.matrix_local.to_3x3())
        rig.update_tag()
        bpy.context.view_layer.update()
        # Shift hilt toward the shoulders only when a wrist would separate.
        for _ in range(8):
            for side in ('L','R'):
                if side=='L' and t<28:
                    continue
                gap = pose['Grip.'+side].head-pose['UpperArm.'+side].head
                if gap.length>.294:
                    handle -= gap.normalized()*(gap.length-.294)
                    place('Weapon',handle,axes)
                    bpy.context.view_layer.update()
            if t<=6 or t>=43:
                el = math.degrees(math.asin(-handle.z/.931))
                axes = turn(yaw+az)@turn(el if t>=43 else 180-el,'X')@turn(90,'Y')
                place('Weapon',handle,axes)
                bpy.context.view_layer.update()
    scene.frame_set(1)


def build(path):
    if path.exists():
        raise FileExistsError(path)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    body = bpy.data.collections.new('Solar Wheel')
    scene.collection.children.link(body)
    rig = bpy.data.objects.new('Hero1.Rig',bpy.data.armatures.new('Hero1'))
    scene.collection.objects.link(rig)
    hero.skeleton(rig)
    hero.controls(rig)
    hero.widgets(rig)
    proxy(body,rig)
    animate(rig)
    rig.show_in_front = False
    for area in bpy.context.screen.areas:
        if area.type=='VIEW_3D':
            space=area.spaces.active
            space.overlay.show_overlays=False
            space.shading.color_type='MATERIAL'
            space.region_3d.view_location=(0,-.3,.92)
            space.region_3d.view_rotation=V((1,.15,-.06)).to_track_quat('-Z','Y')
            space.region_3d.view_distance=2.9
            space.region_3d.view_perspective='ORTHO'
    camera = bpy.data.objects.new('Side',bpy.data.cameras.new('Side'))
    scene.collection.objects.link(camera)
    camera.location=(-5,-.9,1.36)
    camera.rotation_euler=(V((0,-.33,1.01))-camera.location).to_track_quat('-Z','Y').to_euler()
    camera.data.type='ORTHO'
    camera.data.ortho_scale=3.99
    scene.camera=camera
    scene.render.engine='BLENDER_WORKBENCH'
    shade=scene.display.shading
    shade.color_type='MATERIAL'
    shade.show_cavity=True
    shade.cavity_type='WORLD'
    shade.show_shadows=True
    shade.background_type='WORLD'
    scene.world=bpy.data.worlds.new('Stage')
    scene.world.color=(.058,.073,.098)
    bpy.ops.mesh.primitive_plane_add(size=200)
    floor=bpy.context.object
    floor.name='Stage'
    mat=bpy.data.materials.new('Slate')
    mat.diffuse_color=(.145,.172,.21,1)
    floor.data.materials.append(mat)
    scene.render.resolution_x,scene.render.resolution_y=1280,720
    scene.render.resolution_percentage=100
    scene.display.render_aa='8'
    bpy.context.view_layer.objects.active=rig
    rig.select_set(True)
    path.parent.mkdir(parents=True,exist_ok=True)
    return rig


if __name__=='__main__':
    args=sys.argv[sys.argv.index('--')+1:]
    if len(args) not in (1,2):
        raise ValueError("Expected an output file and optional frame directory")
    path=Path(args[0]).resolve()
    rig=build(path)
    scene=bpy.context.scene
    airborne=[]
    for f in range(1,67):
        scene.frame_set(f)
        p=rig.pose.bones
        tip=p['Weapon'].matrix@V((0,.931,0))
        h=p['Weapon'].matrix.inverted()@(p['Head'].head+p['Head'].vector*.6)
        if min(p['Foot.'+s].head.z for s in hero.SIDES)>.081:
            airborne.append(f)
        if f>=20 and h.y>0 and math.hypot(h.x,h.z)<.13:
            raise ValueError(f'Blade too close to head at {f}')
        errors=[(p['Hand.'+s].head-p['Grip.'+s].head).length for s in hero.SIDES if f>=21 or s=='R']
        if max(errors)>.002 or tip.z<-.004 or (f>=46 and abs(tip.z)>.004):
            raise ValueError(f'Grip or ground contact failed at {f}: {errors}, {tip}')
        if f in (1,13,20,25,28,38,46,66):
            print('CHECK',f,'tip',tuple(round(v,3) for v in tip),'grip mm',round(max(errors)*1000,1),
                  'ankle mm',[round(p['Foot.'+s].head.z*1000) for s in hero.SIDES])
    print('CHECK airborne',airborne)
    if not airborne or min(airborne)<23 or max(airborne)>27:
        raise ValueError('Unexpected flight')
    scene.frame_set(1)
    bpy.ops.wm.save_as_mainfile(filepath=str(path),compress=True)
    if len(args)>1:
        scene.render.filepath=str(Path(args[1]).resolve()/'frame')
        bpy.ops.render.render(animation=True)
