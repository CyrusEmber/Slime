"""Morning Wings V20. Clay study of the Fit 05 torso and overlapping hip leaves."""
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_cuirass_v9 import CHEST, coords, ease, snapshot
from ashen_dawn_cuirass import clay
from ashen_dawn_check import Mesh, check

FITTINGS = {
    'cuirass': (CHEST, 'v17', 'v18'),
    'fauld': ('06   Fauld', 'v6', 'v7'),
    'tassets_l': ('11   Tassets.L', 'v6', 'v7'),
    'tassets_r': ('11   Tassets.R', 'v6', 'v7'),
}


def neutral(scene):
    # Only override the appearance in review copies. Mesh material slots stay intact.
    silver = clay('Fit 05 | Clay', .32, .355)
    lining = clay('Fit 05 | Recess', .105, .58)
    for obj in scene.objects:
        if obj.type != 'MESH':
            continue
        material = lining if obj.get('role') == 'lining' or obj.name == 'Plackart' else silver
        for slot in obj.material_slots:
            slot.link = 'OBJECT'
            slot.material = material



def round_shell(group):
    # Fit a smooth radial profile across the breast, then move the entire wall
    # and its inlays by the same offset. The collar and arm seats stay fixed.
    tree = Mesh(group.objects['Breast plate']).tree
    z_grid = np.arange(930, 1281, 3)
    theta = np.radians(np.arange(0, 94, 1.5))
    normals = np.stack((np.sin(theta), -np.cos(theta), np.zeros_like(theta)), axis=1)
    radii = np.zeros((len(z_grid), len(theta)))
    for i,z in enumerate(z_grid):
        for j,n in enumerate(normals):
            hit = tree.ray_cast(250*n+[0,-10,z], -n, 200)
            if hit[0] is not None:
                radii[i,j] = 250-hit[3]
    samples = radii>0
    def gaussian(v, sigma):
        return bell((v[:,None]-v[None,:])/sigma)
    vertical = gaussian(z_grid, 28)
    angular = gaussian(theta, .19)+bell((theta[:,None]+theta[None,:])/.19)
    mean = (vertical@radii@angular)/np.maximum(vertical@samples@angular, 1e-8)
    offset = (mean-radii)*samples
    for obj in group.objects:
        a = coords(obj)
        x,y,z = a.astype(float).T*1000
        p = -10-y
        angle = np.arctan2(abs(x), p)
        u = np.clip(angle/theta[1], 0, len(theta)-1.001)
        v = np.clip((z-z_grid[0])/3, 0, len(z_grid)-1.001)
        i,j = v.astype(int),u.astype(int)
        h,k = v-i,u-j
        delta = (1-h)*((1-k)*offset[i,j]+k*offset[i,j+1])+h*((1-k)*offset[i+1,j]+k*offset[i+1,j+1])
        weight = ease((z-980)/95)*ease((1240-z)/64)*ease((p-15)/55)
        dr = weight*(.98*delta+4*bell((z-1150)/54))
        a[:,0] += .001*dr*np.sin(angle)*np.sign(x)
        a[:,1] -= .001*dr*np.cos(angle)
        obj.data.vertices.foreach_set('co', a.ravel())
        obj.data.update()
    bpy.context.view_layer.update()


def stagger(obj, vertices):
    # Resample the inner edge on its own shell. Upper leaves start farther out
    # under the waistband, rather than converging on a single hinge.
    if obj.name.startswith('Leaf fillet'):
        return
    shift = (6., 3., 1., 0.)[int(obj.name.split('.')[-2][-1])-1]
    if not shift:
        return
    i = np.arange(169)
    u = i + shift*(1-ease(i/31))
    start = np.minimum(u.astype(int),167)
    t = (u-start)[None,:,None]
    if obj.name.startswith('Tasset'):
        rows = vertices.reshape(-1,169,3)
    else:
        rows = vertices[:-2].reshape(169,12,3).transpose(1,0,2)
    rows[:] = rows[:, start]*(1-t) + rows[:, start+1]*t
    if obj.name.startswith('Leaf hem'):
        vertices[-2] = rows[:,0].mean(axis=0)


def bell(t):
    return np.exp(-t*t)


def shape(group):
    for obj in group.objects:
        a = coords(obj)
        # Work in character space (mm), with x left, -y forward, z up.
        if group.name.startswith('11'):
            stagger(obj, a)
        x,y,z = a.astype(float).T*1000
        r = abs(x)
        p = -y
        # Follow the center chevrons, allowing less drop toward the hip seam.
        d = z-866-.54*r-24*ease(y/58)
        side = ease((r-40)/65)
        drop = 23*ease(d/111)*ease((1124-z)/124)
        drop += 6*side*bell((d-25)/38)
        # Round the front and ease back into the waist.
        crown = bell((z-1150)/60)*ease((1250-z)/60)
        front = ease((p-30)/69)
        depth = front*(11*crown-9*bell((z-1023)/65))
        limit = 95+.055*(950-z)-.00052*r*r
        extra = np.logaddexp(0, (p-limit)/5)*5
        pull = .645*extra*ease((995-z)/79)*ease((z-774)/97)*ease((130-r)/73)
        width = 1-.048*bell((z-1049)/41)+.047*bell((z-986)/40)
        # Sweep the hip leaves out and down.
        leaf = ease((r-63)/112)*ease((957-z)/82)
        width += .078*leaf*ease((z-607)/111)
        sweep = leaf*(23*bell((z-848)/73)+20*bell((z-716)/67))
        if obj.name == 'Hip foundation':
            sweep *= ease((z-881)/35)
            drop *= ease((z-881)/35)
        # Keep the two middle rolls parallel where they turn around the ribs.
        drop -= (3+6*side)*bell((d-58)/17)*ease((p+20)/60)
        drop += (3+2*side)*bell((d-35)/14)*ease((p+20)/60)
        # Let each leaf turn down at the side of the thigh.
        if group.name.startswith('11'):
            sweep += 10*ease((r-127)/54)*bell((z-854)/43)
            sweep -= 15*bell((r-112)/42)*bell((z-862)/82)*ease((p-40)/55)*ease((918-z)/44)
            sweep += 7*ease((r-127)/54)*bell((z-765)/48)
            width += .088*ease((r-130)/40)*ease((699-z)/109)
            sweep -= 9*bell((r-69)/27)*ease((p-60)/39)*bell((z-876)/22)
            width -= .055*bell((z-858)/40)*ease((r-112)/60)
        if obj.name == 'Plackart':
            sweep -= 14*ease((877-z)/52)
        # Fair the lames around the flanks, retaining the vertical centerline stations.
        level = z-drop-sweep
        theta = np.degrees(np.arctan2(r,p))
        level += 4*bell((theta-43)/24)*bell((level-952)/15)
        level -= 11*bell((theta-132)/17)*bell((level-1017)/22)
        level += 8*bell((theta-138)/27)*bell((level-968)/20)
        level -= 5*bell((theta-96)/34)*bell((level-942)/20)
        radius = np.hypot(x*width, p+depth-pull)
        tuck = .34*bell((theta-44)/24)*ease((level-877)/48)*ease((1045-level)/69)
        scale = 1-tuck*np.maximum(0, radius-90)/np.maximum(radius,1)
        # Ease each flared side into a shared concave waist envelope.
        envelope = 86 + .0036*(level-1025)**2
        fair = ease((r-66)/28)*ease((level-895)/39)*ease((1070-level)/60)
        width *= scale
        width += .68*fair*(envelope/np.maximum(r,1)-width)*bell(y/82)
        pull -= 14*ease((y-48)/71)*bell((level-927)/54)
        pull += (1-scale)*(p+depth-pull)
        # Blend the two middle courses around the hip and soften the rear lip.
        flank = ease((theta-39)/40)*ease((153-theta)/48)
        level += flank*(4*bell((level-975)/17)-4*bell((level-951)/19))
        level -= 3*bell((theta-130)/20)*bell((level-1012)/19)
        width -= .028*bell((theta-114)/22)*bell((level-945)/28)
        pull -= 4*bell((theta-133)/30)*bell((level-950)/32)
        # Tuck the rear corners under the rib cage without moving the skirt roots.
        outward = .82*r*width+.572*(y-depth+pull)
        curve = 86 + .36*(995-level) + .0014*(995-level)**2
        corner = .75*ease((level-887)/31)*ease((1045-level)/42)*np.logaddexp(0,(outward-curve)/4)*4
        width -= .82*corner/np.maximum(r,1)
        pull -= .572*corner
        # The back of the fold follows the pelvis; leave room for the upper thigh.
        back_limit = 77+.25*(938-level)
        pull -= .66*ease((level-846)/48)*ease((1000-level)/50)*np.logaddexp(0,(y+pull-back_limit)/5)*5
        # Close the step along the rear border of the arm-side return.
        level += 4*bell((theta-96)/13)*bell((level-965)/21)
        a[:,0] = x*width*.001
        a[:,1] = (y-depth+pull)*.001
        a[:,2] = level*.001
        obj.data.vertices.foreach_set('co',a.ravel())
        obj.data.update()
    bpy.context.view_layer.update()
    if group.name == '03   Cuirass':
        round_shell(group)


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
        assert parent == {'whole': 'v18', 'assembly': 'v19'}[part]
    bpy.ops.wm.open_mainfile(filepath=str(snapshot(part, parent)[0]), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    if part in FITTINGS:
        group = bpy.data.collections[FITTINGS[part][0]]
        shape(group)
    else:
        shoulder = bpy.data.collections['04   Pauldron.R']
        assert shoulder['source_version'] == 'ashen_dawn/shoulder_r/v7'
        fixed = {o.name: (coords(o), o.matrix_world.copy()) for o in shoulder.objects}
        for key in FITTINGS:
            replace_fitting(scene, key)
    neutral(scene)
    scene['shape_parent'] = f'ashen_dawn/{part}/{parent}'
    scene['review'] = 'Morning Wings | V20 Fit 05 clay | pending'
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
