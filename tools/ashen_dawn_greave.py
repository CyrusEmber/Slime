"""Run in background Blender with -P tools/ashen_dawn_greave.py. Run in Python for the review sheet."""
from pathlib import Path
from math import pi
import json
import struct
import numpy as np

root = Path(__file__).resolve().parents[1]
out = root / 'assets/models/production/ashen_dawn/work/ashen_dawn_02'
source = root / 'assets/models/Ledenary/Ashen Dawn/Ashen Dawn.glb'
base = root / 'assets/models/production/ashen_dawn/work/ashen_dawn_01/Ashen Dawn.blend'
views = {'Front': (0,-1,0), 'Left': (1,0,0), 'Back': (0,1,0), 'Oblique': (1,-1,0)}


def measure():
    with source.open('rb') as f:
        f.seek(12)
        length, kind = struct.unpack('<II', f.read(8))
        doc = json.loads(f.read(length))
        f.seek(8, 1)
        node = next(n for n in doc['nodes'] if n['name']=='tripo_part_1')
        primitive = doc['meshes'][node['mesh']]['primitives'][0]
        acc = doc['accessors'][primitive['attributes']['POSITION']]
        view = doc['bufferViews'][acc['bufferView']]
        assert kind == 0x4e4f534a and acc['componentType']==5126 and view.get('byteStride',12)==12
        f.seek(view.get('byteOffset',0)+acc.get('byteOffset',0), 1)
        v = np.fromfile(f,'<f4',acc['count']*3).reshape(-1,3)
    x,y,z = ((v+node['translation'])*1564).T
    cloud = np.column_stack((-z,-x))
    rows = []
    for h in range(800,1441,5):
        band = cloud[abs(778-y-h)<2.5]
        if len(band)>8:
            lo,hi = np.percentile(band,[1,99],axis=0)
            rows.append([h,*((lo+hi)/2),*((hi-lo)/2)])
    table = np.array(rows)
    np.savetxt(out/'Left-sections.csv',table,delimiter=',',fmt='%.4f',header='h,x,depth,half_width,half_depth')
    return table


def unit(v):
    return v/np.linalg.norm(v,axis=-1,keepdims=True)


def cubic(keys,h):
    z,vals = keys[:,0],keys[:,1:]
    slope = np.gradient(vals,z,axis=0)
    i = np.clip(np.searchsorted(z,h)-1,0,len(z)-2)
    step = z[i+1]-z[i]
    t = ((h-z[i])/step)[...,None]
    return ((1-t)**2*(1+2*t)*vals[i]+t*t*(3-2*t)*vals[i+1]
            +step[...,None]*t*(1-t)*((1-t)*slope[i]-t*slope[i+1]))


def world(p):
    return (p*[1,-1,-1]+[0,0,1545])*.001


def surface(a,h):
    x,d,w,r = np.moveaxis(cubic(keys,h),-1,0)
    c,s = np.cos(a),np.sin(a)
    front,back = np.maximum(c,0),np.maximum(-c,0)
    relief = (1-np.sqrt(s*s+.0025))*front**3
    depth = d+r*c+6*relief-2.2*back**8-12*front**3*np.exp(-((h-1071)/22)**2)
    return np.stack(np.broadcast_arrays(x+w*s+2.6*front**4,depth,h),axis=-1)


def mesh_object(name,p,faces,mat):
    m = bpy.data.meshes.new(name)
    m.from_pydata(world(p.reshape(-1,3)).tolist(),[],faces)
    assert not m.validate(),name
    bm = bmesh.new()
    bm.from_mesh(m)
    assert all(e.is_manifold and e.is_contiguous for e in bm.edges),name
    if bm.calc_volume(signed=True)<0:
        bmesh.ops.reverse_faces(bm,faces=list(bm.faces))
    assert bm.calc_volume(signed=True)>0,name
    bm.to_mesh(m)
    bm.free()
    m.update()
    m.materials.append(mat)
    m.polygons.foreach_set('use_smooth',np.ones(len(m.polygons),bool))
    ob = bpy.data.objects.new(name,m)
    group.objects.link(ob)
    return ob


def rings(n,w):
    i = np.arange(n*w).reshape(n,w)
    j = np.roll(i,-1,axis=1)
    return np.stack((i[:-1],i[1:],j[1:],j[:-1]),axis=-1).reshape(-1,4)


def tree(ob,check=False,pose=None):
    m = ob.data
    matrix = ob.matrix_world if pose is None else pose@ob.matrix_world
    m.calc_loop_triangles()
    tri = [tuple(t.vertices) for t in m.loop_triangles]
    bvh = BVHTree.FromPolygons([matrix@v.co for v in m.vertices],tri,all_triangles=True)
    if check:
        assert min(t.area for t in m.loop_triangles)>0,ob.name
        hits = [(i,j) for i,j in bvh.overlap(bvh) if i<j and set(tri[i]).isdisjoint(tri[j])]
        assert not hits,(ob.name,len(hits),hits[:3])
    return bvh


def closed_plate(name,top,hem,sample,steel,gold,border=9.2):
    a = np.linspace(-pi,pi,161)[None,:-1]
    h = top+(hem-top)*np.linspace(0,1,401)[:,None]
    path = sample(a,h)
    tangent = unit(np.roll(path,-1,1)-np.roll(path,1,1))
    ds = np.linalg.norm(np.cross(np.diff(path,axis=0),tangent[:-1]),axis=2)
    length = np.vstack([np.zeros_like(top),np.cumsum(ds,axis=0)])
    band = np.array([0,.65,1.6,7.6,8.6,9.2])[:,None]*(border/9.2)
    steps = np.vstack([band+0*top,np.linspace(11,length[-1]-11,95),length[-1]-band[::-1]])
    rows = np.array([np.interp(s,l,z) for s,l,z in zip(steps.T,length.T,h.T)]).T
    p = sample(a,rows)
    n = unit(np.cross(np.gradient(p,axis=0),np.roll(p,-1,1)-np.roll(p,1,1)))
    assert n[50,80,1]>.8
    relief = np.zeros_like(rows)
    relief[:6] = np.array([.1,1.15,1.55,1.55,1.1,0])[:,None]
    relief[-6:] = relief[:6][::-1]
    exterior = p+relief[...,None]*n
    inside = p-2.6*n
    grid = np.vstack([exterior,inside[::-1],exterior[:1]])
    count,w = p.shape[:2]
    faces = rings(len(grid),w)%(2*count*w)
    ob = mesh_object(name,grid[:-1],faces.tolist(),steel)
    ob.data.materials.append(gold)
    for face in ob.data.polygons:
        row = face.index//w
        face.material_index = int(row<5 or count-6<=row<count or row==2*count-1)
        face.use_smooth = row not in (count-1,2*count-1)
    ob['wall_mm'],ob['border_mm'] = 2.6,border
    return ob


def shell():
    c = np.cos(np.linspace(-pi,pi,161)[None,:-1])
    top = 1051+18*np.maximum(c,0)**3+44*np.maximum(-c,0)**1.25
    hem = 1400-24*np.maximum(c,0)**2-10*np.maximum(-c,0)**2
    return closed_plate('Ashen | Greave.L',top,hem,surface,steel,gold)


def sweep(name,controls,width,height,fade=True,*,sample=surface):
    t = np.linspace(0,1,101)[:,None]
    a,h = ((1-t)**3*controls[0]+3*t*(1-t)**2*controls[1]+3*t*t*(1-t)*controls[2]+t**3*controls[3]).T
    q = sample(np.radians(a),h)
    hits = [skin.find_nearest(Vector(p)) for p in world(q)]
    assert max(hit[3] for hit in hits)<.0004,name
    centers = (np.array([hit[0] for hit in hits])*1000-[0,0,1545])*[1,-1,-1]
    normals = np.array([hit[1] for hit in hits])*[1,-1,-1]
    across = unit(np.cross(normals,np.gradient(centers,axis=0)))
    scale = np.minimum(1,.08+np.minimum(t,1-t)*7) if fade else np.ones_like(t)
    profile = [(-.5,-.24),(-.48,.06),(-.32,.72),(0,1),(.32,.72),(.48,.06),(.5,-.24)]
    grid = np.stack([centers+scale*(u*width*across+v*height*normals) for u,v in profile],axis=1)
    n,w = grid.shape[:2]
    faces = rings(n,w).tolist()
    faces.extend([list(range(w)),list(range(n*w-1,n*w-w-1,-1))])
    ob = mesh_object(name,grid,faces,gold)
    signed = []
    for vertex in ob.data.vertices:
        pos,normal,_,_ = skin.find_nearest(vertex.co)
        signed.append((vertex.co-pos).dot(normal))
    distances = np.reshape(signed,(n,w))
    assert np.all(distances[:,3]>0) and np.all(distances.min(axis=1)<0),name
    ob['width_mm'] = width
    return ob


def gusset(name,stations):
    h = np.linspace(stations[0][0],stations[-1][0],33)[:,None]
    x,d,w,r = np.moveaxis(cubic(np.array(stations,float),h),-1,0)
    angle = np.linspace(0,2*pi,64,endpoint=False)[None,:]
    grid = np.stack(np.broadcast_arrays(x+w*np.sin(angle),d+r*np.cos(angle),h),axis=-1)
    n,width = grid.shape[:2]
    faces = rings(n,width).tolist()
    faces.extend([list(range(width)),list(range(n*width-1,n*width-width-1,-1))])
    return mesh_object(name,grid,faces,bpy.data.materials['Joint leather'])


def render(label):
    for view,cam in cams.items():
        scene.camera = cam
        scene.render.filepath = str(out/f'Assembly-{label}-{view}.png')
        bpy.ops.render.render(write_still=True)


def silver_reference(view,center,size):
    from PIL import Image,ImageOps
    refs = root/'ref/art-direction/传奇/Ashen Pilgrim/Ashen Dawn/Silver-HD'
    file,axis,top,sole = {
        'Front': ('01-front.png',471,13,1616),
        'Left': ('02-right.png',464,19,1652),
        'Back': ('03-back.png',473,15,1650),
    }[view]
    x,depth,h = center
    scale = (sole-top)/1545
    cx = axis+scale*{'Front':x,'Left':depth,'Back':-x}[view]
    cy = top+h*scale
    w,r = np.array(size)*scale/2
    with Image.open(refs/file) as source:
        art = source.convert('RGB').resize(size,Image.Resampling.LANCZOS,box=(cx-w,cy-r,cx+w,cy+r))
    if view=='Left':
        return ImageOps.mirror(art),'Right mirrored'
    return art,view


def review():
    from PIL import Image,ImageDraw,ImageFont
    sheet = Image.new('RGB',(960,3*504),'#252427')
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.truetype('arial.ttf',16)
    measurements = []
    for i,view in enumerate(('Front','Left','Back')):
        art,title = silver_reference(view,(120,-18,1220),(240,480))
        panels = [art]
        masks = [np.array(art).mean(axis=2)<205]
        for label in ['Plate01','Plate02']:
            img = Image.open(out/f'Assembly-{label}-{view}.png').convert('RGBA')
            masks.append(np.asarray(img.getchannel('A').resize(art.size))>127)
            bg = Image.new('RGB',img.size,'#f4f2f4')
            bg.paste(img,mask=img.getchannel('A'))
            panels.append(bg.resize(art.size,Image.Resampling.LANCZOS))
        for h in range(1100,1351,50):
            widths = [int(np.ptp(np.flatnonzero(mask[h-980])))+1 for mask in masks]
            measurements.append([title,h,*widths])
        panels.append(Image.blend(art,panels[-1],.52))
        for j,(panel,caption) in enumerate(zip(panels,['Ashen Dawn / '+title,'01','02','Silver-HD + 02'])):
            draw.text((j*240+10,i*504+2),caption,font=font,fill='#ffdfa0')
            sheet.paste(panel,(j*240,i*504+24))
    sheet.save(out/'Greave-review.png')
    oblique = Image.new('RGB',(840,870),'#252427')
    for j,label in enumerate(['Plate01','Plate02']):
        img = Image.open(out/f'Assembly-{label}-Oblique.png').convert('RGBA')
        oblique.paste('#f4f2f4',(420*j,30,420*(j+1),870))
        oblique.paste(img,(420*j,30),img.getchannel('A'))
        ImageDraw.Draw(oblique).text((420*j+10,5),f'0{j+1}  /  45 deg',font=font,fill='#ffdfa0')
    oblique.save(out/'Oblique.png')
    np.savetxt(out/'Widths.csv',measurements,delimiter=',',fmt='%s',header='view,h,Silver_HD_px,before_px,after_px')
    widths = np.array([row[2:] for row in measurements])
    print('Width MAE (px) before / after:',np.abs(widths[:,1:]-widths[:,:1]).mean(axis=0))


def fit_sections(data):
    targets = np.array([[1040,104,3,54,56],[1085,108,-3,65,67],[1140,113,-14,74,69],
        [1170,117,-21,72,64],[1210,121,-25,58,53],[1260,126,-26,43,43],
        [1325,130,-24,38,38],[1360,132,-22,40,42],[1400,135,-18,49,56]],float)
    raw = np.stack([np.interp(targets[:,0],data[:,0],v) for v in data.T],axis=1)
    return targets+np.clip(raw-targets,-8,8)*[0,.45,.36,.22,.23]


if __name__=='__main__':
    import sys
    if 'bpy' not in sys.modules:
        review()
        sys.exit(0)
    import bpy
    import bmesh
    from mathutils import Matrix, Vector
    from mathutils.bvhtree import BVHTree
    assert bpy.app.background
    out.mkdir(parents=True,exist_ok=True)
    bpy.ops.wm.open_mainfile(filepath=str(base))
    scene = bpy.context.scene
    data = measure()
    keys = fit_sections(data)
    print('Fitted sections',keys.round(2),flush=True)
    group = bpy.data.collections.new('09 | Ashen Dawn - Greave.L')
    scene.collection.children.link(group)
    steel,gold = [bpy.data.materials[k] for k in ['Pearl silver','Dawn gold']]
    old = [bpy.data.objects[k] for k in ('Greave.L','Greave.L.t','Greave.L.b','Greave flutes.L')]
    plate = shell()
    joints = []
    for name,h in [('knee',1015),('ankle',1350)]:
        center = data[np.abs(data[:,0]-h)<=15,1:3].mean(axis=0)
        joint = world(np.array([*center,h]))
        plate[f'estimated_{name}_m'] = joint.tolist()
        joints.append(joint)
    plate['estimated_shin_axis'] = unit(joints[1]-joints[0]).tolist()
    skin = tree(plate,True)
    sweep('Ashen | Tibia',[(0,1080),(0,1140),(0,1280),(0,1365)],3.5,1.1,False)
    sweep('Ashen | Calf',[(180,1106),(180,1150),(180,1280),(180,1379)],3.2,1,False)
    for side in (-1,1):
        for k,ctrl in enumerate([[(36,1075),(29,1120),(9,1140),(5,1220)],
                [(72,1095),(52,1130),(14,1150),(9,1260)],
                [(96,1128),(73,1160),(28,1160),(19,1330)],
                [(111,1165),(79,1195),(47,1200),(44,1360)]]):
            sweep(f'Ashen | Leaf {side}.{k}',[(a*side,h) for a,h in ctrl],1.9,.72)
    checks = {name:tree(bpy.data.objects[name]) for name in ['Poleyn.L','Knee lining.L','Lame 1.L','Shoe.L','Cuisse.L']}
    for ob in group.objects:
        bvh = skin if ob==plate else tree(ob,True)
        overlaps = {k:len(bvh.overlap(v)) for k,v in checks.items()}
        print(ob.name,overlaps,flush=True)
        assert not any(overlaps.values()),(ob.name,overlaps)
        if ob!=plate:
            checks[ob.name] = bvh
    pivot = Matrix.Translation(Vector(joints[0]))
    for angle in (45,90):
        bend = pivot@Matrix.Rotation(np.radians(angle),4,'X')@pivot.inverted()
        cap = pivot@Matrix.Rotation(np.radians(angle/2),4,'X')@pivot.inverted()
        knee = tree(bpy.data.objects['Poleyn.L'],pose=cap)
        for ob in group.objects:
            bent = tree(ob,pose=bend)
            assert not bent.overlap(checks['Cuisse.L']),(angle,ob.name,'thigh')
            assert not bent.overlap(knee),(angle,ob.name,'knee')
    for insert in [gusset('Ashen | Knee insert',[(1041,105,31,18,22),(1052,105,35,21,23),
                         (1063,106,38,18,22),(1074,106,33,16,18),(1085,106,22,15,20)]),
                   gusset('Ashen | Instep insert',[(1368,132,0,11,14),(1378,133,3,12,17),
                         (1385,134,12,13,21),(1391,135,15,14,27),(1402,136,15,15,26),(1412,137,18,17,24)])]:
        bvh = tree(insert,True)
        for other in [plate,bpy.data.objects['Poleyn.L'],bpy.data.objects['Lame 1.L']]:
            assert not bvh.overlap(tree(other)),(insert.name,other.name)
    cams = {}
    focus = Vector((.120,.018,.325))
    for view,direction in views.items():
        camera = bpy.data.cameras.new('Detail.'+view)
        cam = cams[view] = bpy.data.objects.new(camera.name,camera)
        bpy.data.collections['Studio'].objects.link(cam)
        cam.location = focus+Vector(direction)
        cam.rotation_euler = (focus-cam.location).to_track_quat('-Z','Y').to_euler()
        camera.type,camera.ortho_scale = 'ORTHO',.48
    body = [o for o in scene.objects if o.type in ('CURVE','MESH') and o not in group.objects[:] and not o.hide_render]
    for o in body:
        o.hide_render = not (o.name.startswith(('Cuisse.L','Poleyn.L','Shoe.L','Sole.L',
                                                'Lame 1.L','Lame 2.L','Lame 3.L','Lame 4.L'))
                             or o.name in ('Thigh tracery.L','Knee lining.L') or o in old)
    scene.render.resolution_x,scene.render.resolution_y = 420,840
    scene.cycles.samples = 6
    if '--geometry-only' not in sys.argv:
        group.hide_render = True
        render('Plate01')
    for o in old:
        o.hide_render = o.hide_viewport = True
    if '--geometry-only' not in sys.argv:
        group.hide_render = False
        render('Plate02')
    for o in body:
        o.hide_render = o in old
    scene.camera = bpy.data.objects['Front']
    scene.render.resolution_x,scene.render.resolution_y = 540,960
    scene.render.filepath = '//AshenDawn-02.png'
    bpy.ops.wm.save_as_mainfile(filepath=str(out/'Ashen Dawn - Greave Assembly.blend'),compress=True)
