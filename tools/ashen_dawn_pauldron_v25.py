"""Fair the neck-side return of Ashen Dawn's V8 right pauldron in background Blender."""
from pathlib import Path
import sys

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_check import check
from ashen_dawn_cuirass_v9 import coords, snapshot
from ashen_dawn_finish import geometry
from ashen_dawn_finish_v23 import material_state
from ashen_dawn_finish_v24 import SHOULDER
from ashen_dawn_form import Surface, unit, normal, ease
from ashen_dawn_shoulders import sunrise


def blur(points, axis, sigma):
    # Continue the boundary tangents so the free edge retains its section.
    radius = int(4*sigma)
    x = np.arange(-radius, radius+1)
    weights = np.exp(-.5*(x/sigma)**2)
    pads = [(0,0)]*3
    pads[axis] = (radius,radius)
    a = np.pad(points, pads, mode='reflect', reflect_type='odd')
    window = np.lib.stride_tricks.sliding_window_view(a, len(x), axis=axis)
    return np.einsum('ijkm,m->ijk',window,weights/weights.sum())


def fair(p):
    # Work on the small return of the 175 x 218 crescent grid. Fade to zero
    # before the outer wing and hem, pinning the point of the short horn.
    y,x = np.indices(p.shape[:2])
    t = abs(y-87)
    pin = ease((x-7)/21)*ease((31-t)/29)
    weight = ease((65-x-10*ease((t-31)/35))/27)*ease((79-t)/22)*(1-pin)
    soft = blur(blur(p, 0, 10), 1, 8)
    q = p+(soft-p)*weight[...,None]*[1,.92,.84]
    # Roll into the neck-side edge without flattening the top hook.
    q[...,0] += 1.55*np.exp(-((t-23)/20)**2-(x/11)**2)*ease(t/20)*weight
    return q


def write(obj, data):
    a = np.ascontiguousarray(data*.001, dtype=np.float32)
    obj.data.vertices.foreach_set('co', a.ravel())
    obj.data.update()


class Relief:
    """Move each affected ring with the plate, keeping its original cross section."""
    fine = True

    def __init__(self, group, old, new):
        self.group = group
        self.old = old
        self.new = new

    def plate(self, *args, **kw):
        pass  # The half sun stays on the fixed hem.

    def line(self, skin, name, u, v, *args, **kw):
        obj = self.group.objects[name+'.R']
        def frame(surface):
            p,n = surface.at(u,v)
            tangent = unit(np.gradient(p,axis=0))
            across = unit(np.cross(n,tangent))
            return p,np.stack((tangent,across,np.cross(tangent,across)),axis=1)
        a,A = frame(self.old)
        b,B = frame(self.new)
        if np.array_equal(a,b):
            return
        data = coords(obj).astype(float)*1000
        r = np.r_[np.repeat(np.arange(len(a)),12),0,len(a)-1]
        rotation = np.swapaxes(A,1,2)@B
        moved = np.einsum('ij,ijk->ik',data-a[r],rotation[r])+b[r]
        write(obj,moved)


def smooth(group):
    obj = group.objects['Crescent.R']
    outer,inner = (coords(obj).astype(float)*1000).reshape(2,175,218,3)
    target = fair(outer)
    old = Surface(obj,outer,normal(outer,False,True),False)
    new = Surface(obj,target,normal(target,False,True),False)
    relief = Relief(group,old,new)
    q = np.linspace(.012,.988,163)
    relief.line(old,'Crescent crest',q,.5)
    relief.line(old,'Return 0',0,q)
    # Reuse the original ray paths on both sides of the formed shell.
    sunrise(relief,old)
    write(obj,np.stack([target,inner+(target-outer)]))
    bpy.context.view_layer.update()


def replace_shoulder(scene):
    old = bpy.data.collections[SHOULDER]
    assert old['source_version'] == 'ashen_dawn/shoulder_r/v8'
    assert old['source_sha256'] == snapshot('shoulder_r', 'v8')[1]
    path, fingerprint = snapshot('shoulder_r', 'v9')
    for obj in list(old.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.collections.remove(old)
    with bpy.data.libraries.load(str(path), link=False) as (_, dst):
        dst.collections = [SHOULDER]
    group, = dst.collections
    scene.collection.children.link(group)
    group['source_version'] = scene['shoulder_r'] = 'ashen_dawn/shoulder_r/v9'
    group['source_sha256'] = fingerprint


def build(part, parent, dest):
    if not bpy.app.background or dest.exists() or dest.suffix != '.blend':
        raise ValueError('Expected fresh background output')
    assert parent == {'shoulder_r':'v8', 'whole':'v23', 'assembly':'v24'}[part]
    path, _ = snapshot(part, parent)
    bpy.ops.wm.open_mainfile(filepath=str(path), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    group = bpy.data.collections[SHOULDER]
    before = geometry()
    palette = material_state(group)
    original = {obj.name:coords(obj) for obj in group.objects}
    if part == 'shoulder_r':
        smooth(group)
    else:
        replace_shoulder(scene)
    scene['shape_parent'] = f'ashen_dawn/{part}/{parent}'
    scene['review'] = 'Morning Wings | V25 | pending'
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True)
    bpy.ops.wm.open_mainfile(filepath=str(dest), load_ui=False, use_scripts=False)
    group = bpy.data.collections[SHOULDER]
    after = geometry()
    assert before.keys() == after.keys() and material_state(group) == palette
    changed = {k for k in after if before[k] != after[k]}
    allowed = {'Crescent.R','Crescent crest.R','Return 0.R'}
    allowed.update(f'Daybreak {i:02}.R' for i in range(2,9))
    allowed.update(f'Vesper {i:02}.R' for i in range(2,9,2))
    assert changed == allowed, changed ^ allowed
    a = np.concatenate(list(original.values()))
    b = np.concatenate([coords(group.objects[name]) for name in original])
    for extrema in (np.min, np.max):
        assert np.array_equal(extrema(a,axis=0),extrema(b,axis=0))
    print('Unchanged meshes:', len(after)-len(changed), 'of',len(before))
    print('Pauldron extents mm:',np.ptp(b,axis=0)*1000)
    print('Maximum movement mm:',np.linalg.norm(b-a,axis=1).max()*1000)
    if part == 'assembly':
        check(bpy.context.scene)


if __name__ == '__main__':
    key, base, target = sys.argv[sys.argv.index('--')+1:]
    build(key, base, Path(target))
