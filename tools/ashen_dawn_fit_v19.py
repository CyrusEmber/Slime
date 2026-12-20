"""Morning Wings V19. Fit the chest and hip assembly to hero2-fit-05."""
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_cuirass_v9 import CHEST, coords, snapshot

from ashen_dawn_cuirass_v9 import ease
from ashen_dawn_form import Armor
from ashen_dawn_check import Mesh, check

FITTINGS = {
    'cuirass': (CHEST, 'v16', 'v17'),
    'fauld': ('06   Fauld', 'v5', 'v6'),
    'tassets_l': ('11   Tassets.L', 'v5', 'v6'),
    'tassets_r': ('11   Tassets.R', 'v5', 'v6'),
}


def shape(group):
    for obj in list(group.objects):
        if obj.name.startswith('Plackart'):
            if obj.name != 'Plackart':
                bpy.data.objects.remove(obj, do_unlink=True)
                continue
            else:
                for poly in obj.data.polygons:
                    poly.material_index = 6
        if obj.name.startswith('Breast wing 1'):
            bpy.data.objects.remove(obj, do_unlink=True)
            continue
        a = coords(obj)
        x,y,z = a.astype(float).T*1000
        # Measure elevation above the hem along the hip, rather than a horizontal cut.
        angle = np.arctan2(abs(x), -y)
        rise = (.67*abs(x)+27*ease((angle-1.65)/1.49))
        d = z-868-rise
        w = (1-np.exp(-(np.maximum(d,0)/64)**1.65))*ease((1142-z)/134)
        if obj.name == 'Hip foundation':
            w *= ease((z-881)/53)
        side = ease(abs(x)/99)
        a[:,2] -= .046*w + .027*side*np.exp(-((d-139)/39)**2)*ease((1130-z)/52)
        spread = side*np.exp(-((d-94)/42)**2)
        a[:,0] *= 1 + .012*w + .155*spread + .091*np.exp(-((z-1144)/47)**2)*ease((-y-32)/40)
        a[:,0] *= 1 - .117*side*np.exp(-((d-152)/30)**2)*ease((1120-z)/50)
        a[:,1] *= 1 + .128*w + .049*spread + .042*np.exp(-((z-1140)/43)**2)*ease((-y-48)/50)
        # Blend the waist into the upper leaves with a broad continuous hip arc.
        hip = ease((z-800)/95)*ease((1000-z)/85)
        a[:,0] *= 1 + .075*hip*ease((abs(x)-105)/45)
        a[:,0] *= 1 + .075*side*np.exp(-((d-121)/26)**2) - .024*side*np.exp(-((d-65)/25)**2)
        a[:,2] += .009*hip*ease((abs(x)-116)/42)
        a[:,0] *= 1 + .038*side*np.exp(-((d-26)/19)**2)
        a[:,1] *= 1 + .021*ease((-y-46)/50)*np.exp(-((d-22)/20)**2)
        # Soften the step at each side without changing the centerline.
        r = abs(a[:,0])*1000
        level = a[:,2]*1000
        radius = 87 + .0029*(level-1048)**2
        strength = .58*ease((r-48)/29)*np.exp(-(y/61)**2)*ease((1085-level)/53)*ease((level-912)/43)
        a[:,0] += .001*np.sign(x)*(radius-r)*strength
        if obj.name == 'Plackart':
            a[:,1] += .001*ease((z-870)/32)*np.exp(-(x/24)**2)
        if obj.name == 'Hip foundation':
            a[:,1] *= .97
        a[:,2] -= .006*ease(abs(x)/76)*np.exp(-((level-943)/28)**2)*ease((-y-5)/58)
        obj.data.vertices.foreach_set('co', a.ravel())
        obj.data.update()
    bpy.context.view_layer.update()
    if group.name == CHEST:
        decorate(group)


class Front:
    def __init__(self, obj):
        self.obj = obj
        self.tree = Mesh(obj).tree

    def at(self, x, z):
        hits = [self.tree.ray_cast((u,-300,v),(0,1,0)) for u,v in zip(np.atleast_1d(x),np.atleast_1d(z))]
        p = np.array([h[0] for h in hits])*[1,-1,-1]+[0,0,1545]
        n = np.array([h[1] for h in hits])*[1,-1,-1]
        if np.ndim(x) == 0:
            return p[0], n[0]
        return p,n


def decorate(group):
    breast = group.objects['Breast plate']
    breast.data.materials[0] = breast.data.materials[1]
    breast.data.materials[3] = breast.data.materials[1]
    suit = Armor(2, list(group.objects['Breast rim'].data.materials))
    suit.group = group
    skin = Front(breast)
    suit.stud(skin,'Solar clasp',0,1144,5.7,3.2)
    t = np.linspace(0,1,144)
    suit.line(skin,'Sun axis',0*t,1136-161*t,1.25,.52)
    for sign, side in [(1,'east'),(-1,'west')]:
        for i,(start,end,x0,x1,bow) in enumerate([
            (1137,999,3,24,14),(1139,1019,6,57,22),(1141,1030,19,78,24)]):
            x = x0+(x1-x0)*t+bow*np.sin(np.pi*t)
            suit.line(skin,'Dawn ray '+side+str(i),sign*x,start+(end-start)*t,1.28,.55)
    for i,(name,x,z) in enumerate([('Abdominal lame 1',64,979),('Abdominal lame 2',70,948),
                                     ('Waist chevron',76,920)]):
        skin = Front(group.objects[name])
        for sign, side in [(1,'east'),(-1,'west')]:
            suit.stud(skin, f'Waist stud {i+1} {side}', sign*x, z, 3.1, 1.9)
    bpy.context.view_layer.update()


def transfer_hem(group):
    # The lowest V is part of the new three-tier cuirass. Load only that flange.
    path, _ = snapshot('fauld', 'v5')
    with bpy.data.libraries.load(str(path), link=False) as (src, dst):
        dst.objects = [name for name in src.objects if name.startswith('Waist')]
    assert len(dst.objects) == 3
    for obj in dst.objects:
        group.objects.link(obj)


def replace_fitting(scene, key):
    label, parent, version = FITTINGS[key]
    group = bpy.data.collections[label]
    assert group['source_version'] == f'ashen_dawn/{key}/{parent}'
    path, fingerprint = snapshot(key, version)
    for obj in list(group.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.collections.remove(group)
    with bpy.data.libraries.load(str(path), link=False) as (_, dst):
        dst.collections = [label]
    group = dst.collections[0]
    scene.collection.children.link(group)
    group['source_version'] = scene[key] = f'ashen_dawn/{key}/{version}'
    group['source_sha256'] = fingerprint


def build(part, parent, dest):
    if not bpy.app.background or dest.exists() or dest.suffix != '.blend':
        raise ValueError('Expected fresh background output')
    if part in FITTINGS:
        assert parent == FITTINGS[part][1]
    else:
        assert parent == {'whole': 'v17', 'assembly': 'v18'}[part]
    bpy.ops.wm.open_mainfile(filepath=str(snapshot(part, parent)[0]), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    if part in FITTINGS:
        group = bpy.data.collections[FITTINGS[part][0]]
        if part == 'cuirass':
            transfer_hem(group)
        if part == 'fauld':
            for obj in list(group.objects):
                if obj.name.startswith('Waist'):
                    bpy.data.objects.remove(obj, do_unlink=True)
        shape(group)
    else:
        shoulder = bpy.data.collections['04   Pauldron.R']
        assert shoulder['source_version'] == 'ashen_dawn/shoulder_r/v7'
        fixed = {o.name: coords(o) for o in shoulder.objects}
        # Remove the old flange from the skirt before linking the new torso.
        for key in ('fauld', 'cuirass', 'tassets_l', 'tassets_r'):
            replace_fitting(scene, key)
    scene['shape_parent'] = f'ashen_dawn/{part}/{parent}'
    scene['review'] = 'Morning Wings B | V19 Fit 05 | pending'
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.view_layer.update()
    if part not in FITTINGS:
        assert all(np.array_equal(coords(o), fixed[o.name]) for o in shoulder.objects)
        if part == 'assembly':
            check(scene)
    if part in ('cuirass', 'whole', 'assembly'):
        rims = ['Breast rim', 'Abdominal lame 1 roll', 'Abdominal lame 2 roll', 'Waist fold']
        levels = [coords(bpy.data.objects[n])[:, 2].min()*1000 for n in rims]
        print('Centerline heights (mm)', levels)
        assert np.allclose(levels, [966,931,903,866], atol=2)
        assert bpy.data.objects['Waist chevron'].users_collection[0].name == CHEST
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True)


if __name__ == '__main__':
    key, base, target = sys.argv[sys.argv.index('--')+1:][:3]
    build(key, base, Path(target))
