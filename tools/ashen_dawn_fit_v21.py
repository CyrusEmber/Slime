"""Morning Wings V21. Fair the chest, waist and skirt of the Fit 05 clay study."""
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_cuirass_v9 import CHEST, coords, ease, snapshot
from ashen_dawn_check import check

FITTINGS = {
    'cuirass': (CHEST, 'v18', 'v19'),
    'fauld': ('06   Fauld', 'v7', 'v8'),
    'tassets_l': ('11   Tassets.L', 'v7', 'v8'),
    'tassets_r': ('11   Tassets.R', 'v7', 'v8'),
}


def bell(t):
    return np.exp(-t*t)


def put(obj, points):
    obj.data.vertices.foreach_set('co', np.ascontiguousarray(points*.001, dtype=np.float32).ravel())
    obj.data.update()


def smooth_grid(p,axis,sigma,loop=False):
    # Odd extension preserves the open ends of the plate while rounding its span.
    radius = int(np.ceil(sigma*3))
    margins = [(0,0)]*3
    margins[axis] = (radius,radius)
    src = np.pad(p,margins,'wrap') if loop else np.pad(p,margins,'reflect',reflect_type='odd')
    k = bell(np.arange(-radius,radius+1)/(sigma*np.sqrt(2)))
    return np.einsum('ijkl,l->ijk',np.lib.stride_tricks.sliding_window_view(src, len(k), axis=axis),k/k.sum())


def relax(group, name, ncols, along, across, strength, wrap=False):
    # Apply the same displacement to the lining, trim and rivets via the outer shell.
    from mathutils.bvhtree import BVHTree
    obj = group.objects[name]
    n = len(obj.data.vertices)//2
    shell = coords(obj).astype(float).reshape(2,-1,ncols,3)*1000
    outer = shell[0]
    smooth = smooth_grid(smooth_grid(outer,0,along),1,across,wrap)
    delta = (smooth-outer)*strength(*np.moveaxis(outer,-1,0))[...,None]
    tree = None
    for child in group.objects:
        if child.get('seat') != name:
            continue
        if tree is None:
            idx = np.arange(n).reshape(-1,ncols)
            cells = np.stack([idx[:-1],np.roll(idx[:-1],-1,axis=1),np.roll(idx[1:],-1,axis=1),idx[1:]],axis=2)
            if not wrap:
                cells = cells[:,:-1]
            triangles = cells.reshape(-1,4)[:,[0,1,2,0,2,3]].reshape(-1,3)
            hand = -1 if name.endswith('.R') else 1
            points = outer.reshape(-1,3)*[hand,1,1]
            tree = BVHTree.FromPolygons(points.tolist(),triangles.tolist(),all_triangles=True)
        verts = coords(child).astype(float)*1000
        probe = verts.copy()
        probe[:,0] = abs(probe[:,0])
        tri = triangles[[tree.find_nearest(p)[2] for p in probe]]
        t = points[tri]
        f = (t[:,1:]-t[:,:1]).transpose(0,2,1)
        uv = (np.linalg.pinv(f) @ (probe-t[:,0])[...,None]).squeeze(-1)
        weights = np.column_stack([1-uv.sum(1),uv])
        offset = np.einsum('ijk,ij->ik',delta.reshape(-1,3)[tri],weights)
        offset[:,0] *= hand*np.sign(verts[:,0])
        put(child, verts+offset)
    put(obj,shell+delta)


def skirt(group):
    for obj in group.objects:
        a = coords(obj).astype(float)*1000
        x,y,z = a.T.copy()
        r = abs(x)
        # Guide the two outer leaves down the hip instead of swelling out above it.
        lateral = ease((r-93)/61)*ease((82-y)/33)
        turn = (bell((z-889)/45) + .22*bell((z-850)/39))*lateral
        a[:,0] -= np.sign(x)*(15.3*turn + 3*bell((z-797)/55)*lateral)
        a[:,2] -= 10*turn
        a[:,1] += 4*turn*ease((-y-5)/54)
        # Roll the front edges down at the root and ease out toward the thigh.
        front = ease((-y-51)/52)
        a[:,2] -= front*bell((z-874)/48)*bell((r-95)/28)*15
        a[:,2] += front*bell((z-818)/57)*bell((r-150)/37)*15
        # The inner blade falls to a single tapered point. Reduce the rear bulge
        # and ease out the reverse bend near the end, including the metal trim.
        if ' 4.' in obj.name:
            end = ease((684-z)/54)*ease((r-138)/39)
            a[:,0] += np.sign(x)*end*(7.8*bell((y+14)/23) - 4.0*bell((y-26)/23))
        put(obj,a)
    for j in (1,2,3,4):
        relax(group,'Tasset '+str(j)+group.name[-2:],169,8,7 if j<4 else 4,
              lambda x,y,z: .95*ease((80-y)/41)*ease((abs(x)-57)/30)*ease((928-z)/37))
    # Preserve thickness across the folded edge, tapering into a rounded metal tip.
    for obj in group.objects:
        if not any(k in obj.name for k in (' 3.', ' 4.')):
            continue
        a = coords(obj).astype(float)*1000
        x,y,z = a.T.copy()
        if ' 4.' in obj.name:
            d = z-608
            target = 188.1+.296*d-.0016*d*d
            centre = 190.5+.235*d-.00065*d*d
            spread = .35+.65*ease(d/33)
            control = ease((62-d)/42)
            a[:,0] += np.sign(x)*control*(target+(abs(x)-centre)*spread-abs(x))
        else:
            d = z-670
            control = ease((30-d)/26)
            a[:,0] += np.sign(x)*control*(213.4-.13*d+(abs(x)-211)*(.49+.51*ease(d/19))-abs(x))
        put(obj,a)
    bpy.context.view_layer.update()


def torso(group):
    # Rebalance the crown in front elevation. The neck, waist and shoulder fastenings stay fixed.
    for obj in group.objects:
        if not obj.name.startswith(('Breast ', 'Dawn ', 'Solar ', 'Sun ')):
            continue
        a = coords(obj).astype(float)*1000
        x,y,z = a.T.copy()
        crown = bell((z-1154)/77)*ease((z-1007)/97)*ease((-y-6)/46)
        crown *= 1-ease((z-1166)/55)*ease((y+110)/49)
        crown *= ease((1234-z)/51)
        a[:,0] *= 1+.158*crown
        a[:,1] -= 4*crown
        put(obj,a)
    relax(group,'Breast plate',161,8,6,lambda x,y,z: .85*ease((z-979)/68)*ease((1221-z)/53)*ease((-y-11)/41))
    for j in (1,2):
        relax(group, 'Abdominal lame '+str(j),193,12,9,
              lambda x,y,z: 1.01*ease((abs(x)-7)/36)*ease((-26-y)/28))
    relax(group,'Waist chevron',208,9,4,lambda x,y,z: .63*ease((abs(x)-20)/38)*ease((62-y)/57), True)

    # Fair the two ridges around the flanks together to preserve the laps.
    # Stations measured along the trims from the front centre towards the back.
    az = np.arange(0,106,5)
    def profile(index):
        roll = group.objects[f'Abdominal lame {index} roll']
        path = coords(roll)[:-2].reshape(-1,12,3).mean(1)*1000
        angle = np.degrees(np.arctan2(path[:,0], -path[:,1]))
        order = np.argsort(angle)
        return np.interp(az, angle[order], path[order,2])
    uppers = profile(1)
    lowers = profile(2)
    ss = np.sin(np.radians(az))
    fall = ease((az-15)/37)*ease((104-az)/12)
    lift1 = (920+56*ss**1.05-uppers)*fall
    lift2 = (896.6+60*ss**1.12-lowers)*fall
    for obj in group.objects:
        a = coords(obj).astype(float)*1000
        x,y,z = a.T.copy()
        if z.min()>1010:
            continue
        angle = np.degrees(np.arctan2(abs(x),-y))
        w = bell((angle[:,None]-az)/5.2)
        def sample(values):
            return (w @ values)/np.maximum(w.sum(1),1.e-7)
        top = sample(uppers)
        low = sample(lowers)
        rate = ease((z-low)/np.maximum(top-low,10))
        amount = (1-rate)*sample(lift2) + rate*sample(lift1)
        a[:,2] += amount*ease((top+28-z)/24)*ease((z-low+23)/20)
        nudge = -3.1*bell((angle-57)/15)*bell((z-top)/21)
        nudge -= 4.1*bell((angle-49)/16)*bell((z-low)/20)
        a[:,:2] *= (1+nudge/np.maximum(1,np.hypot(x,y)))[:,None]
        put(obj,a)
    bpy.context.view_layer.update()


def rear_arc(group):
    # Pull in the return of the hip leaves and the matching back plates together.
    for obj in group.objects:
        if obj.name.startswith(('Plackart','Hip foundation')):
            continue
        a = coords(obj).astype(float)*1000
        x,y,z = a.T.copy()
        rear = ease((y-41)/49)*ease((abs(x)-48)/65)*ease((935-z)/56)*ease((z-717)/95)
        a[:,0] -= np.sign(x)*12*rear
        a[:,1] -= 3*rear
        put(obj,a)
    bpy.context.view_layer.update()


def shape(group):
    if group.name.startswith("11"):
        skirt(group)
        rear_arc(group)
    elif group.name.startswith("03"):
        torso(group)
    elif group.name.startswith("06"):
        rear_arc(group)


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
        assert parent == {'whole': 'v19', 'assembly': 'v20'}[part]
    bpy.ops.wm.open_mainfile(filepath=str(snapshot(part, parent)[0]), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    if part in FITTINGS:
        group = bpy.data.collections[FITTINGS[part][0]]
        if part == 'cuirass':
            width = np.ptp(coords(group.objects['Breast plate'])[:,0])
        shape(group)
        if part == 'cuirass':
            after = np.ptp(coords(group.objects['Breast plate'])[:,0])
            print('Front width (mm)', width*1000, after*1000)
            assert 1.095 <= after/width <= 1.105
        if part.startswith('tassets_'):
            side = group.name[-2:]
            def reach(leaf, height):
                points = coords(group.objects[f'Tasset {leaf}'+side])*1000
                return abs(points[abs(points[:,2]-height)<2,0]).max()
            assert reach(1,890) < 157
            assert reach(4,610) > 185
            assert reach(4,610) < reach(4,630) < reach(4,660)
    else:
        shoulder = bpy.data.collections['04   Pauldron.R']
        assert shoulder['source_version'] == 'ashen_dawn/shoulder_r/v7'
        fixed = {o.name: (coords(o), o.matrix_world.copy()) for o in shoulder.objects}
        for key in FITTINGS:
            replace_fitting(scene, key)
    scene['shape_parent'] = f'ashen_dawn/{part}/{parent}'
    scene['review'] = 'Morning Wings | V21 Fit 05 clay | pending'
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.view_layer.update()
    if part not in FITTINGS:
        assert set(fixed) == set(shoulder.objects.keys())
        for obj in shoulder.objects:
            points, matrix = fixed[obj.name]
            assert np.array_equal(coords(obj), points) and matrix == obj.matrix_world
        print('Right shoulder unchanged:', len(fixed), 'meshes')
        if part == 'assembly':
            check(scene)
    if part in ('cuirass', 'whole', 'assembly'):
        rims = ['Breast rim', 'Abdominal lame 1 roll', 'Abdominal lame 2 roll', 'Waist fold']
        levels = [coords(bpy.data.objects[n])[:, 2].min()*1000 for n in rims]
        print('Centerline heights (mm)', levels)
        assert np.allclose(levels, [944, 919, 895, 866], atol=2)
        sun = coords(bpy.data.objects['Solar clasp'])[:, 2].mean()*1000
        share = (levels[0]-levels[-1])/(sun-levels[-1])
        depths = [-coords(bpy.data.objects[n])[:, 1].min()*1000 for n in rims]
        breast = -coords(bpy.data.objects['Breast plate'])[:, 1].min()*1000
        print('Waist share, depth of trims and breast (mm)', share, depths, breast)
        assert .27 <= share <= .29 and max(np.diff(depths)) < 14
        assert breast-depths[-1] > 24
        assert bpy.data.objects['Waist chevron'].users_collection[0].name == CHEST
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True)


if __name__ == '__main__':
    key, base, target = sys.argv[sys.argv.index('--')+1:][:3]
    build(key, base, Path(target))
