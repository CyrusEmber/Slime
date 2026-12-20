"""Morning Wings V22. Refit the three waist courses while keeping the V21 suit."""
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_check import check
from ashen_dawn_form import Armor, grid, xyz, mix, ease
from ashen_dawn_cuirass import rivet
from ashen_dawn_cuirass_v9 import CHEST, coords, snapshot


class Waist(Armor):
    """Retain V21 topology, material overrides and attachment names."""
    def __init__(self, group):
        super().__init__(2, [])
        self.objects = group.objects

    def mesh(self, name, p, faces, slots, role='plate', flat_from=None, seat=None):
        obj = self.objects[name]
        p = p.reshape(-1,3)
        assert len(p) == len(obj.data.vertices)
        assert np.isfinite(p).all() and obj.get('role') == role
        if name.endswith('.L'):
            # The revolved studs and the side beads have mirrored ring orders.
            other = self.objects[name[:-2]+'.R']
            index = {tuple(q): i for i,q in enumerate(coords(obj)*[-1,1,1])}
            order = [index[tuple(q)] for q in coords(other)]
            self.place(other, p[order]*[-1,1,1])
        self.place(obj,p)
        return obj

    @staticmethod
    def place(obj, points):
        obj.data.vertices.foreach_set('co',np.ascontiguousarray(points*.001,dtype=np.float32).ravel())
        obj.data.update()


def curve(a, values, sharp=False):
    # Cubic B-spline stations, spaced 15 degrees about the torso axis.
    # The chevron has a distinct centre, but its radius turns smoothly there.
    v = np.array(values,dtype=float)
    end = np.array([v[1],v[-2]])
    if sharp:
        end = 2*v[[0,-1]]-end
    v = np.r_[end[0],v,end[1]]
    t = np.abs(np.degrees(a))/15
    i = np.minimum(t.astype(int),11)
    t = t-i
    return (v[i]*(1-t)**3+v[i+1]*(4-6*t*t+3*t**3)+v[i+2]*(1+3*t+3*t*t-3*t**3)+v[i+3]*t**3)/6

# The front and rear panels share the same guide at every course.
# Entries run from front to back, in millimetres.
HEIGHTS = [
    [947,962,972,980,987,994,996,996,1006,1008,1000,989,975],
    [920.77,931,942,953,964,972,977,979,980,977,968,957,945],
    [896.49,908,920,933,944,952,956,958,958,954,945,935,925],
    [867.87,880,894,910,927,936,938,939,940,933,920,905,894],
]
RADII = [
    [76,74,71,73,77,84,88,92,93,88,73,65,66],
    [79,78,79,82,87,94,98,100,100,93,83,81,83],
    [85,84,87,93,99,103,105,107,111,111,103,97,96],
    [97,96,103,112,117,117,115,117,123,131,125,120,119],
]

def panel(suit, j, back=False):
    belt = j == 3
    if belt:
        name = 'Waist chevron'
        v,u = grid(58,208,True)
        a = (2*u-1)*np.pi
    else:
        name = ('Lumbar' if back else 'Abdominal')+f' lame {j}'
        v,u = grid(51,193)
        end = np.radians(76 if back else 104)
        a = (2*u-1)*end
        if back:
            a = np.where(a<0,-np.pi,np.pi)-a
    t = mix(-.21,1.,v)
    upper,lower = [curve(a,HEIGHTS[k],True) for k in (j-1,j)]
    r0,r1 = [curve(a,RADII[k]) for k in (j-1,j)]
    radius = mix(r0-4.7,r1,t)
    if back and j == 1:
        radius -= 5.2*ease((abs(a)-2.16)/.30)*ease((.68-t)/.74)
    if belt:
        radius += 13.5*np.exp(-(np.sin(a)/.31)**2)*t*(1-t)
    z = mix(upper,lower,t)
    d = xyz(np.sin(a),-np.cos(a),0)
    p = radius[...,None]*d+[0,-20,0]+xyz(0,0,z)
    if not belt:
        # Match the vertical seam of the breastplate without splitting the
        # guide itself. The two halves finish at the same X and Z.
        joint = 2.55+(.61 if back else -.61)
        p[...,1] += (joint-p[:,-1:,1])*ease((abs(2*u-1)-.68)/.32)
    skin = suit.plate(name,p,1.85,wrap=belt,reverse=back,inner=p-1.85*d)
    if belt:
        suit.edge(skin,'Waist fold',width=3.25)
        suit.edge(skin,'Waist fillet',.866,.90,height=.34,metal=7)
    else:
        suit.edge(skin,name+' roll',width=3.25)
        suit.line(skin,name+' return.L',1.,np.linspace(.08,.875,52),1.04,rim=True,fade=.105)
        rivet(suit,skin,name+' pivot.L',.91,.56,2.6,.85)
    if not back:
        u = .5+([0,55,52,48][j])/(360 if belt else 206.4)
        for key,param in [('east',u),('west',1-u)]:
            suit.stud(skin,f'Waist stud {j} '+key,param,.55,3.65,2.55)


def shape(group):
    assert group.name == CHEST
    suit = Waist(group)
    for j in (1,2):
        panel(suit,j)
        panel(suit,j,True)
    panel(suit,3)
    v,u = grid(98,70)
    a = np.radians(94+20*u)
    radius = mix(70,93,v)
    p = xyz(radius*np.sin(a),-20-radius*np.cos(a),1013-64*v)
    suit.plate('Leather gusset.L',p,1.4,wrap=False,role='lining')
    bpy.context.view_layer.update()


def install_cuirass(scene):
    group = bpy.data.collections[CHEST]
    assert group['source_version'] == 'ashen_dawn/cuirass/v19'
    path, fingerprint = snapshot('cuirass','v20')
    for obj in list(group.objects):
        bpy.data.objects.remove(obj,do_unlink=True)
    bpy.data.collections.remove(group)
    with bpy.data.libraries.load(str(path),link=False) as (_,dst):
        dst.collections = [CHEST]
    group = dst.collections[0]
    scene.collection.children.link(group)
    group['source_version'] = scene['cuirass'] = 'ashen_dawn/cuirass/v20'
    group['source_sha256'] = fingerprint


def validate_waist(group):
    for j in (1,2):
        front,back = (coords(group.objects[k+' lame '+str(j)]).reshape(2,51,193,3)[0]*1000
                      for k in ('Abdominal','Lumbar'))
        for side in (0,-1):
            assert np.allclose(back[:,side]-front[:,side], [0,1.22,0], atol=.005, rtol=0)
            assert np.allclose(front[:,side,1],1.94,atol=.005)
    edges = ['Breast rim','Abdominal lame 1 roll','Abdominal lame 2 roll','Waist fold']
    heights = [coords(group.objects[name])[:,2].min()*1000 for name in edges]
    assert np.allclose(heights,[944.004,919.089,894.834,866.208],atol=.02,rtol=0)
    print('Centre heights (mm)',np.round(heights,3),'Side seams 1.22 mm, aligned L/R')


def build(part, parent, dest):
    if not bpy.app.background or dest.exists() or dest.suffix != '.blend':
        raise ValueError('Expected fresh background output')
    assert parent == {'cuirass':'v19','whole':'v20','assembly':'v21'}[part]
    bpy.ops.wm.open_mainfile(filepath=str(snapshot(part,parent)[0]),load_ui=False,use_scripts=False)
    scene = bpy.context.scene
    moving = ('Abdominal lame ', 'Lumbar lame ', 'Waist ', 'Leather gusset.')
    fixed = {obj.name:(coords(obj),obj.matrix_world.copy()) for obj in scene.objects
             if obj.type=='MESH' and not (obj.users_collection[0].name==CHEST and obj.name.startswith(moving))}
    if part == 'cuirass':
        shape(bpy.data.collections[CHEST])
    else:
        assert bpy.data.collections['04   Pauldron.R']['source_version'] == 'ashen_dawn/shoulder_r/v7'
        install_cuirass(scene)
    scene['shape_parent'] = f'ashen_dawn/{part}/{parent}'
    scene['review'] = 'Morning Wings | V22 Fit 05 | Waist seam | pending'
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.view_layer.update()
    for name,(points,matrix) in fixed.items():
        obj = scene.objects[name]
        assert np.array_equal(points,coords(obj)) and matrix==obj.matrix_world, name
    print('Unchanged meshes:',len(fixed))
    validate_waist(bpy.data.collections[CHEST])
    if part == 'assembly':
        check(scene)
    bpy.ops.wm.save_as_mainfile(filepath=str(dest),compress=True)


if __name__ == '__main__':
    key, base, target = sys.argv[sys.argv.index('--')+1:][:3]
    build(key, base, Path(target))
