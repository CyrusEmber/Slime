"""Blender -b --factory-startup -P tools/ashen_dawn_leg.py, then Python for the review."""
from pathlib import Path
from math import pi
import sys
import numpy as np

root = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/'tools'))
import ashen_dawn_greave as g

base = root/'assets/models/production/ashen_dawn/work/ashen_dawn_02/Ashen Dawn - Greave Assembly.blend'
out = root/'assets/models/production/ashen_dawn/work/ashen_dawn_03'


def thigh(a,h):
    x,d,w,r = np.moveaxis(g.cubic(keys,h),-1,0)
    c,s = np.cos(a),np.sin(a)
    ridge = 6*(1-np.sqrt(.0016+s*s))*np.maximum(c,0)**3
    outer = 18*np.maximum(s,0)**1.4*np.exp(-((h-765)/96)**4)
    hollow = 15*np.maximum(-c,0)**1.75*np.exp(-((h-941)/49)**2)
    return np.stack(np.broadcast_arrays(x+w*s-outer,d+r*c+ridge-2*np.maximum(-c,0)**8+hollow,h),axis=-1)


def cuisse(data):
    global keys
    keys = np.array([[688,87,9,57,60],[730,88,11,70,75],[775,89,11,81,87],
                     [806,90,11,85,88],[850,93,9,77,79],[897,96,8,67,67],
                     [935,99,6,59,62],[978,101,5,57,62]],float)
    for row in keys[3:]:
        raw = np.array([np.interp(row[0],data[:,0],v) for v in data.T[1:]])
        row[1:] += np.clip(raw-row[1:],-6,6)*.18
    a = np.linspace(-pi,pi,161)[None,:-1]
    c = np.cos(a)
    hem = 974-37*np.maximum(c,0)**1.65*(1-np.sqrt(.002+np.sin(a)**2))-30*np.maximum(-c,0)**1.5
    top = 704+17*c**2+69/(1+np.exp(11*(np.sin(a)+.27)))
    ob = g.closed_plate('Ashen | Cuisse.L',top,hem,thigh,steel,gold)
    g.skin = g.tree(ob,True)
    g.sweep('Ashen | Femur',[(0,739),(0,787),(0,874),(0,925)],3.8,1.15,False,sample=thigh)
    g.sweep('Ashen | Rear spine',[(180,739),(180,815),(180,888),(180,933)],3,1,False,sample=thigh)
    for sign in (-1,1):
        for k,track in enumerate([[(33,747),(35,826),(6,833),(5,919)],
                                  [(58,758),(57,841),(12,848),(9,925)],
                                  [(80,790),(75,857),(24,866),(15,929)],
                                  [(102,814),(96,868),(43,880),(25,939)],
                                  [(128,782),(128,851),(161,876),(164,933)],
                                  [(151,789),(147,850),(172,864),(171,933)]]):
            track[0] = (track[0][0],max(track[0][1],798)) if sign<0 else track[0]
            g.sweep(f'Ashen | Thigh leaf {sign}.{k}',[(a*sign,h) for a,h in track],2,.74,sample=thigh)
    return ob


def poleyn(name,lower):
    u = np.linspace(-1,1,97)[None,:]
    t = np.linspace(0,1,101)[:,None]
    q = (np.sqrt(u*u+.0009)-.03)/.97045
    a = u*(1.40 if lower else 1.72)
    c,s = np.cos(a),np.sin(a)
    if lower:
        h = (1035-29*q)*(1-t)+(1092-54*q**.78)*t
        width = 50+6*t
        depth = 10+62*c-5*t+4*(1-q)**5+2.5*np.sin(pi*q)**2*t
    else:
        high = 949+32*q**.74
        fold = 1014-22*(np.sqrt(q*q+.01)-.1)
        low = 1067-40*q**.82
        v = 2*t-1
        h = fold+v*np.where(v<0,fold-high,low-fold)
        bend = (np.sqrt(v*v+.04)-.2)/.819804
        width = 62-bend*np.where(v<0,-.5,2)
        front = 90-bend*np.where(v<0,17,13)
        depth = 12+(front-12)*c+5*(1-q)**5-9*q**5*(1-bend)
    x = 101+.049*(h-977)+width*s
    p = np.stack(np.broadcast_arrays(x,depth,h),axis=-1)
    return open_plate(name,p,8 if lower else 6,steel,gold,not lower)


def open_plate(name,p,lip,steel,gold,cross_trim=False):
    du,dv = np.gradient(p,axis=1),np.gradient(p,axis=0)
    n = g.unit(np.cross(dv,du))
    assert n[len(p)//2,p.shape[1]//2,1]>.8
    rows,cols = p.shape[:2]
    delta = np.linalg.norm(np.cross(np.diff(p,axis=0),g.unit(du[:-1])),axis=-1)
    z = np.vstack([np.zeros(cols),np.cumsum(delta,axis=0)])
    delta = np.linalg.norm(np.cross(np.diff(p,axis=1),g.unit(dv[:,:-1])),axis=-1)
    y = np.column_stack([np.zeros(rows),np.cumsum(delta,axis=1)])
    dist = np.minimum(np.minimum(z,z[-1]-z),np.minimum(y,y[:,-1:]-y))
    raise_by = np.interp(dist,[0,1,lip-1,lip],[.1,1.1,1.1,0])
    grid = np.stack([p+n*raise_by[...,None],p-n*2.6])
    idx = np.arange(rows*cols).reshape(rows,cols)
    boundary = np.r_[idx[0,:-1],idx[:-1,-1],idx[-1,:0:-1],idx[:0:-1,0]]
    outer = np.stack([idx[:-1,:-1],idx[1:,:-1],idx[1:,1:],idx[:-1,1:]],axis=-1).reshape(-1,4)
    end = np.roll(boundary,-1)
    walls = np.stack([boundary,end,end+idx.size,boundary+idx.size],axis=1)
    faces = np.vstack([outer,outer[:,::-1]+idx.size,walls])
    ob = g.mesh_object(name,grid,faces.tolist(),steel)
    ob.data.materials.append(gold)
    gilt = dist.ravel()[outer].mean(1)<lip
    if cross_trim:
        gilt |= (abs(outer[:,0]%cols+0.5-cols//2)<1) | (outer[:,0]//cols==49)
    for face in ob.data.polygons:
        i = face.index
        face.material_index = int(i>=2*len(outer) or (i<len(outer) and gilt[i]))
        face.use_smooth = i<2*len(outer)
    ob['wall_mm'],ob['border_mm'] = 2.6,lip
    return ob


def check():
    objects = bpy.data.objects
    thigh_parts = [o for o in g.group.objects if o not in (cap,guard)]
    shell = {o.name:g.tree(o,True) for o in g.group.objects}
    skirt = {o.name:g.tree(o) for o in scene.objects if o.type=='MESH' and
             (o.name.startswith(('Rear fauld','Plackart','Tasset ')) and not o.name.endswith('.R'))}
    shin = [o for o in bpy.data.collections['09 | Ashen Dawn - Greave.L'].objects if 'insert' not in o.name]
    issues = []
    def compare(a,b,angle=0):
        for name,tree in a.items():
            for other,target in b.items():
                hits = tree.overlap(target)
                if hits:
                    if angle in (0,90):
                        m = objects[name].data
                        points = np.array([m.loop_triangles[i].center for i,j in hits])*[1000,-1000,-1000]+[0,0,1545]
                        print(name,angle,points.min(0).round(2),points.max(0).round(2),flush=True)
                    issues.append((angle,name,other,len(hits)))
    skirt['Hip lining'] = g.tree(objects['Hip lining'])
    skirt['Knee lining.L'] = g.tree(objects['Knee lining.L'])
    compare({o.name:shell[o.name] for o in thigh_parts},skirt)
    compare({o.name:shell[o.name] for o in (cap,guard)},
            {n:g.tree(objects[n]) for n in ('Knee lining.L','Ashen | Knee insert')})
    for i,o in enumerate(thigh_parts[1:]):
        compare({o.name:shell[o.name]},{p.name:shell[p.name] for p in thigh_parts[1:i+1]})
    pivot = Matrix.Translation(Vector(objects['Ashen | Greave.L']['estimated_knee_m']))
    for deg in range(0,91,15):
        def pose(f):
            return pivot@Matrix.Rotation(np.radians(deg*f),4,'X')@pivot.inverted()
        knee = {cap.name:g.tree(cap,pose=pose(.5))}
        under = {guard.name:g.tree(guard,pose=pose(.75))}
        leg = {o.name:g.tree(o,pose=pose(1)) for o in shin}
        compare(knee,under,deg)
        compare(knee|under,leg,deg)
        compare({o.name:shell[o.name] for o in thigh_parts},leg|knee|under,deg)
    print('BVH',len(issues),issues[:24],flush=True)
    assert not issues


def review():
    from PIL import Image, ImageDraw, ImageFont
    sheet = Image.new('RGB',(1040,3*530),'#252427')
    font = ImageFont.truetype('arial.ttf',17)
    widths = []
    for i,view in enumerate(('Front','Left','Back')):
        art,title = g.silver_reference(view,(105,5,940),(260,500))
        panels = [art]
        masks = [np.asarray(art).mean(2)<205]
        for label in ['02','03']:
            img = Image.open(out/f'{label}-{view}.png').convert('RGBA')
            masks.append(np.asarray(img.getchannel('A').resize(art.size))>127)
            bg = Image.new('RGB',img.size,'#f4f2f4')
            bg.paste(img,mask=img.getchannel('A'))
            panels.append(bg.resize(art.size,Image.Resampling.LANCZOS))
        start = {'Front':955,'Left':1030,'Back':980}[view]
        for h in range(start,1081,25):
            w = [int(np.ptp(np.flatnonzero(mask[h-690,10:-10])))+1 for mask in masks]
            widths.append([title,h,*w])
        panels.append(Image.blend(art,panels[-1],.52))
        for j,(panel,caption) in enumerate(zip(panels,['Ashen Dawn / '+title,'02','03','Silver-HD + 03'])):
            ImageDraw.Draw(sheet).text((j*260+10,i*530+4),caption,font=font,fill='#ffdfa0')
            sheet.paste(panel,(j*260,i*530+30))
    sheet.save(out/'Review.png')
    np.savetxt(out/'Widths.csv',widths,delimiter=',',fmt='%s',header='view,h,Silver_HD_px,before_px,after_px')
    w = np.array([row[2:] for row in widths])
    print('Width MAE',np.abs(w[:,1:]-w[:,:1]).mean(0))
    pair = Image.new('RGB',(1040,1030),'#252427')
    for j,label in enumerate(['02','03']):
        img = Image.open(out/f'{label}-Oblique.png').convert('RGBA')
        pair.paste('#f4f2f4',(520*j,30,520*(j+1),1030))
        pair.paste(img,(520*j,30),img.getchannel('A'))
        ImageDraw.Draw(pair).text((520*j+12,4),label+'  /  45 deg',font=font,fill='#ffdfa0')
    pair.save(out/'Oblique.png')


if __name__=='__main__':
    if 'bpy' not in sys.modules:
        review()
        sys.exit(0)
    import bpy
    import bmesh
    from mathutils import Matrix,Vector
    from mathutils.bvhtree import BVHTree
    assert bpy.app.background
    out.mkdir(parents=True,exist_ok=True)
    bpy.ops.wm.open_mainfile(filepath=str(base))
    scene = bpy.context.scene
    g.bpy,g.bmesh,g.Vector,g.BVHTree = bpy,bmesh,Vector,BVHTree
    g.group = bpy.data.collections.new('10 | Ashen Dawn - Cuisse and knee.L')
    scene.collection.children.link(g.group)
    steel,gold = [bpy.data.materials[k] for k in ('Pearl silver','Dawn gold')]
    g.gold = gold
    data = np.loadtxt(root/'assets/models/production/ashen_dawn/work/ashen_dawn_02/Left-sections.csv',delimiter=',')
    plate = cuisse(data)
    cap = poleyn('Ashen | Poleyn.L',False)
    guard = poleyn('Ashen | Lower lame.L',True)
    check()
    for name,stations in [
        ('Upper',[(935,100,42,18,19),(946,100,45,21,23),(953,101,48,20,24),
                  (965,101,46,20,24),(980,102,42,18,24)]),
        ('Lower',[(1062,106,56,6,8),(1068,106,63,6,3),(1075,107,64,6,2),
                  (1081,108,65,5,1.6),(1088,109,66,4,.85)])]:
        insert = g.gusset(f'Ashen | {name} knee backing.L',stations)
        surface = g.tree(insert,True)
        for other in (plate,cap,guard,bpy.data.objects['Ashen | Greave.L']):
            hits = surface.overlap(g.tree(other))
            if hits:
                p = np.array([insert.data.loop_triangles[i].center for i,j in hits])*[1000,-1000,-1000]+[0,0,1545]
                print(name,other.name,p.min(0),p.max(0),flush=True)
            assert not hits,(name,other.name,len(hits))
    if '--check' in sys.argv:
        sys.exit(0)
    old = [o for o in scene.objects if o.name.startswith(('Cuisse.L','Poleyn.L','Thigh tracery.L'))]
    visible = [o for o in scene.objects if o.type in ('MESH','CURVE') and not o.hide_render]
    for o in visible:
        o.hide_render = not (o in old or o.name.startswith(('Ashen |','Knee lining.L')))
    scene.render.resolution_x,scene.render.resolution_y = 520,1000
    scene.cycles.samples = 8
    focus = Vector((.105,-.005,.605))
    for view,direction in g.views.items():
        cam = bpy.data.objects['Detail.'+view].copy()
        cam.data = cam.data.copy()
        cam.name = 'Leg.'+view
        bpy.data.collections['Studio'].objects.link(cam)
        cam.location = focus+Vector(direction)
        cam.data.ortho_scale = .50
        scene.camera = cam
        for label in ('02','03'):
            g.group.hide_render = label=='02'
            for o in old:
                o.hide_render = label=='03'
            scene.render.filepath = str(out/f'{label}-{view}.png')
            bpy.ops.render.render(write_still=True)
    for o in visible:
        o.hide_render = o in old
    for o in old:
        o.hide_viewport = True
    scene.camera = bpy.data.objects['Front']
    scene.render.resolution_x,scene.render.resolution_y = 540,960
    scene.render.filepath = '//AshenDawn-03.png'
    bpy.ops.wm.save_as_mainfile(filepath=str(out/'Ashen Dawn - Left Leg.blend'),compress=True)
