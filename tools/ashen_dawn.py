"""Build Ashen Dawn in a clean Blender background process."""
from pathlib import Path
import sys
import csv
from math import pi
import bpy
import bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

root = Path(__file__).resolve().parents[1]
out = root / 'assets/models/production/ashen_dawn/work/ashen_dawn_01'
out.mkdir(parents=True,exist_ok=True)
source = root / 'assets/models/Ledenary/Ashen Dawn/Ashen Dawn.glb'
if not bpy.app.background:
    raise RuntimeError('Run in a new background process')
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.name = 'Ashen Dawn'
scene.render.engine = 'CYCLES'
scene.cycles.samples = 5
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 2
scene.render.resolution_x, scene.render.resolution_y = 540, 960
scene.render.resolution_percentage = 100
scene.render.film_transparent = True
scene.render.image_settings.color_mode = 'RGBA'
scene.world = bpy.data.worlds.new('Pearl')
scene.world.color = (.36, .34, .33)
scene.view_settings.view_transform = 'AgX'
scene.view_settings.look = 'AgX - Medium High Contrast'
scene.render.use_persistent_data = True


def group(name):
    c = bpy.data.collections.new(name)
    scene.collection.children.link(c)
    return c


def material(name, rgb, metallic, roughness):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb, 1)
    mat.use_nodes = True
    bs = mat.node_tree.nodes.get('Principled BSDF')
    bs.inputs['Base Color'].default_value = mat.diffuse_color
    bs.inputs['Metallic'].default_value = metallic
    bs.inputs['Roughness'].default_value = roughness
    return mat


steel = material('Pearl silver', (.57, .53, .5), .84, .34)
gold = material('Dawn gold', (.85, .49, .18), .78, .28)
lining = material('Joint leather', (.055, .042, .036), .14, .57)
void = material('Visor shadow', (.009, .007, .006), 0, .86)
rig = group('Studio')
target = Vector((0, 0, .745))
for pos, power, size in [((-.75,-1.25,2.1), 62, 1.1), ((1.15,-.48,1.3), 35, .64),
                         ((-.7,.88,1.9), 85, .75), ((.35,-1.1,.15), 23, .9), ((.6,.9,.4), 33, .7)]:
    data = bpy.data.lights.new('Softbox', 'AREA')
    lamp = bpy.data.objects.new('Softbox', data)
    rig.objects.link(lamp)
    lamp.location = pos
    lamp.rotation_euler = (target-lamp.location).to_track_quat('-Z','Y').to_euler()
    data.energy, data.size = power, size
    data.shape, data.size_y = 'RECTANGLE', size*1.65
cams = {}
for name, direction in [('Front',(0,-1,0)),('Right',(-1,0,0)),('Back',(0,1,0)),('ThreeQuarter',(-.7,-1,0))]:
    data = bpy.data.cameras.new(name)
    cam = cams[name] = bpy.data.objects.new(name, data)
    rig.objects.link(cam)
    cam.location = target + Vector(direction)*3
    cam.rotation_euler = (target-cam.location).to_track_quat('-Z','Y').to_euler()
    data.type, data.ortho_scale = 'ORTHO', 1.6
scene.camera = cams['Front']


def render(label):
    for name, cam in cams.items():
        scene.camera = cam
        scene.render.filepath = str(out / f'{label}-{name}.png')
        bpy.ops.render.render(write_still=True)
    scene.camera = cams['Front']


if '--source' in sys.argv:
    bpy.ops.import_scene.gltf(filepath=str(source))
    samples = []
    for obj in [o for o in scene.objects if o.type == 'MESH']:
        idx = int(obj.name.split('_')[-1])
        m = obj.data
        xyz = np.empty((len(m.vertices), 3), np.float32)
        m.vertices.foreach_get('co', xyz.ravel())
        w = np.asarray(obj.matrix_world)
        xyz = (xyz @ w[:3,:3].T + w[:3,3]) * 1564
        x, depth, h = xyz[:,1], -xyz[:,0], 778-xyz[:,2]
        for z in range(15,1545,5):
            mask = abs(h-z) < 2.5
            if mask.sum() > 8:
                samples.append([idx,z,*np.percentile(x[mask],[1,99]),*np.percentile(depth[mask],[1,99])])
        obj.matrix_world = np.eye(4)
        m.vertices.foreach_set('co', (np.column_stack((x,-depth,1545-h))*.001).astype('f').ravel())
        m.materials.clear()
        m.materials.append(steel)
        m.update()
    with (out/'sections.csv').open('w',newline='') as f:
        writer = csv.writer(f)
        writer.writerow(['mesh','row','left','right','rear','front'])
        writer.writerows(samples)
    render('Source')
    sys.exit(0)


sections = np.loadtxt(out/'sections.csv', delimiter=',', skiprows=1)
plates = []
trim = group('Gilt | rolled rims and filigree')
cos, sin, abs_ = np.cos, np.sin, np.abs


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-10)


def xyz(x, d, h):
    return np.stack(np.broadcast_arrays(x,d,h), axis=-1)


def world(p):
    return (np.asarray(p) * [1,-1,-1] + [0,0,1545]) * .001


def cubic(keys, t):
    a = np.asarray(keys, float)
    x, y = a[:,0], a[:,1:]
    slopes = np.gradient(y,x,axis=0)
    i = np.clip(np.searchsorted(x,t)-1,0,len(x)-2)
    length = x[i+1]-x[i]
    f = np.clip((t-x[i])/length,0,1)[...,None]
    return np.moveaxis(y[i]*(1-f)**2*(1+2*f)+y[i+1]*f*f*(3-2*f)
                       +length[...,None]*f*(1-f)*((1-f)*slopes[i]-f*slopes[i+1]),-1,0)


def bezier(a,b,c,d,t):
    t = t[...,None]
    return (1-t)**3*a + 3*t*(1-t)**2*b + 3*t*t*(1-t)*c + t**3*d


def stroke(name, paths, radius=1.65, closed=False):
    curve = bpy.data.curves.new(name,'CURVE')
    curve.dimensions = '3D'
    curve.bevel_depth = radius*.001
    curve.bevel_resolution = 2
    curve.use_fill_caps = True
    curve.materials.append(gold)
    for points in paths:
        p = world(points)
        spline = curve.splines.new('POLY')
        spline.points.add(len(p)-1)
        spline.points.foreach_set('co',np.column_stack((p,np.ones(len(p)))).astype('f').ravel())
        spline.use_cyclic_u = closed
    ob = bpy.data.objects.new(name,curve)
    trim.objects.link(ob)
    return ob


def point(p,u,v):
    x = np.clip(u,0,1)*(p.shape[1]-1)
    y = np.clip(v,0,1)*(p.shape[0]-1)
    i,j = np.minimum(x.astype(int),p.shape[1]-2),np.minimum(y.astype(int),p.shape[0]-2)
    a,b = (x-i)[...,None],(y-j)[...,None]
    return ((1-a)*p[j,i]+a*p[j,i+1])*(1-b) + ((1-a)*p[j+1,i]+a*p[j+1,i+1])*b


def shell(name,p,thick=2.6,edges='b',mat=steel,loop=False,normal=None,radius=1.75):
    if loop:
        assert np.allclose(p[:,0],p[:,-1],atol=1e-5),name
        p = p[:,:-1]
    h,w = p.shape[:2]
    du = np.roll(p,-1,1)-np.roll(p,1,1) if loop else np.gradient(p,axis=1)
    n = unit(np.cross(np.gradient(p,axis=0),du))
    direction = (p-p.mean(axis=1,keepdims=True))*[1,1,0] if normal is None else normal
    reverse = np.sum(n*direction)<0
    if reverse:
        n = -n
    assert np.min(np.linalg.norm(n,axis=2))>.9,name
    v = world(np.vstack([p.reshape(-1,3),(p-thick*n).reshape(-1,3)]))
    ids = np.arange(h*w).reshape(h,w)
    grid = np.column_stack((ids,ids[:,0])) if loop else ids
    faces = np.stack([grid[:-1,:-1],grid[1:,:-1],grid[1:,1:],grid[:-1,1:]],axis=2).reshape(-1,4)
    border = [grid[0,::-1],grid[-1]]
    if not loop:
        border.extend([grid[:,0],grid[::-1,-1]])
    rims = np.vstack([np.column_stack([e[1:],e[:-1],e[:-1]+h*w,e[1:]+h*w]) for e in border])
    quads = np.vstack([faces,faces[:,::-1]+h*w,rims])
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(v.tolist(),[],(quads[:,::-1] if reverse else quads).tolist())
    assert not mesh.validate(),name
    mesh.update()
    mesh.polygons.foreach_set('use_smooth',np.arange(len(quads))<2*len(faces))
    mesh.materials.append(mat)
    mesh.materials.append(gold)
    ob = bpy.data.objects.new(name,mesh)
    parts.objects.link(ob)
    plates.append(ob)
    ob['wall_mm'] = thick
    for key,row in [('t',0),('b',-1)]:
        if key in edges:
            stroke(name+'.'+key,[p[row]-.35*n[row]],radius,loop)
    if 's' in edges:
        stroke(name+'.return',[p[:,j]-.35*n[:,j] for j in [0,-1]],radius)
    return p if not loop else np.concatenate((p,p[:,0:1]),axis=1)


def loft(name,keys,*,warp=None,angle=pi,offset=0,ridge=0,ref=None,side=1,rows=29,cols=64,**kw):
    t = np.linspace(0,1,rows)[:,None]
    a = np.linspace(-angle,angle,cols+1)[None,:]+offset
    z = keys[0][0]+(keys[-1][0]-keys[0][0])*t
    x,d,w,r = cubic(keys,z)
    if ref is not None:
        samples = sections[sections[:,0]==ref]
        l,b,k,f = [np.interp(z,samples[:,1],c) for c in samples[:,2:].T]
        x += .25*np.clip((l+b)*.5-x,-10,10)
        d += .3*np.clip((k+f)*.5-d,-15,15)
        w += .2*np.clip((b-l)*.5-w,-10,10)
        r += .2*np.clip((f-k)*.5-r,-10,10)
    if name.startswith('Gorget'):
        d += 5
        r += 17
        w += 8
    if name.startswith('Waist'):
        r += 13
        w += 6
    if name.startswith('Upper sleeve'):
        w *= .7
        r *= .68
    if name.startswith('Rerebrace'):
        x -= 8
        d += 7
        w += 2
        r += 5
    if name.startswith('Shoe'):
        w *= .88
        r *= .86
        d -= 4
    if name.startswith('Lame'):
        d += 14
    if name.startswith('Palm'):
        w += 5
        r += 6
    if name.startswith('Cuisse'):
        w *= .92
        r *= .88
    if warp:
        z = z + warp(a,t)
    p = xyz(side*(x+w*sin(a)),d+(r+ridge*np.exp(-6*abs_(sin(a))))*cos(a),z)
    return shell(name,p,loop=angle==pi,**kw)


def jewel(name,center,radii,mat=gold):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=36,ring_count=20,location=world(center))
    ob = bpy.context.object
    ob.name = name
    ob.scale = np.asarray(radii)*.001
    ob.data.materials.append(mat)
    for c in list(ob.users_collection):
        c.objects.unlink(ob)
    parts.objects.link(ob)
    for face in ob.data.polygons:
        face.use_smooth = True
    return ob


parts = group('01 | Cuirass and gorget')
body = loft('Solar cuirass',[(258,0,-7,60,63),(301,0,-4,109,88),(361,0,4,131,116),
    (411,0,12,135,125),(458,0,16,120,109),(516,0,15,96,86),(568,0,13,92,82),
    (611,0,11,106,96)],ridge=6,rows=70,cols=128,thick=4,
    warp=lambda a,t:(1-t)**3*54*abs_(sin(a)) + t**3*(np.where(cos(a)>0,33,7)-np.where(cos(a)>0,76,40)*abs_(sin(a))))
sun = point(body,.5,.435)
jewel('Solar boss',sun,(6,4,6))
paths = []
s = np.linspace(0,1,80)
for sign in [-1,1]:
    for u,v in [(.035,.024),(.087,.04),(.14,.065),(.18,.15),(.205,.25),(.24,.35),(.247,.43),
                (.24,.525),(.22,.65),(.208,.79),(.193,.975),(.118,1),(.062,1)]:
        paths.append(point(body,.5+sign*u*s,.435+(v-.435)*s))
    for j in range(5):
        paths.append(point(body,(.5-sign*.5)+sign*(.025*(j+1)+.10*s**2),1-s*(.88-.12*j)))
paths.extend([body[:,64],body[:,0]])
stroke('Sun rays',paths,.99)
loft('Neck',[(164,0,-5,42,50),(230,0,-6,50,53),(300,0,-8,57,56)],edges='',mat=lining)
for j in range(2):
    loft('Gorget '+str(j+1),[(226+j*24,0,0,54+9*j,62+9*j),(257+j*24,0,0,65+13*j,72+15*j)],
         warp=lambda a,t:(33+9*j)*np.maximum(0,cos(a))*(1-abs_(sin(a)))+10*abs_(cos(a)),edges='tb',ridge=3)

parts = group('02 | Helm')
jewel('Face shadow',(0,8,153),(61,69,98),void)
u = np.linspace(0,1,89)[None,:]
t = np.linspace(0,1,53)[:,None]
h,x,d,w,r,center,ang = cubic([(0,12,1,-46,1.6,2,-47,.1),(.18,49,12,32,23,45,-9,.33),
    (.29,74,23,116,47,83,15,.7),(.42,106,45,91,60,90,17,.88),(.56,142,55,79,68,84,10,.94),
    (.72,176,45,79,65,77,6,.76),(.86,209,34,90,66,70,7,.56),(1,246,18,111,73,77,5,.28)],t)
a = ang+(2*pi-2*ang)*u
edge = abs_(2*u-1)
helmet = xyz(w*sin(a)+(x-w*sin(ang))*np.sign(.5-u)*edge**7,
             center+r*cos(a)+(d-center-r*cos(ang))*edge**5,
             h-t**4*(51*abs_(sin(a)) + 16*np.maximum(0,-cos(a))) - 16*sin(pi*t)*sin(pi*u))
shell('Flared open helm',helmet,1.45,'bs',radius=1.65)
stroke('Helm crest',[helmet[:,44],(helmet[:16,0]+helmet[:16,-1])/2],1.4)
for sign in [-1,1]:
    p = helmet[:16,0 if sign>0 else -1]
    mid = (helmet[:16,0]+helmet[:16,-1])*.5
    mid[:,1] += np.linspace(0,9,len(mid))
    strip = np.linspace(0,1,13)[None,:,None]
    shell('Brow '+str(sign),mid[:,None,:]*(1-strip)+p[:,None,:]*strip,1.1,'',normal=[0,1,0])

parts = group('03 | Waist and tassets')
loft('Hip lining',[(575,0,6,89,79),(667,0,0,128,100),(727,0,0,87,84),(764,0,0,25,45)],edges='',mat=lining)
for j in range(2):
    loft('Waist chevron '+str(j+1),[(548+j*43,0,10,97+12*j,91+9*j),(607+j*45,0,10,124+10*j,105+11*j)],
         warp=lambda a,t:np.where(cos(a)>0,39-47*abs_(sin(a)),17-30*abs_(sin(a))),ridge=4,edges='b',thick=4)
for j in range(3):
    loft('Rear fauld '+str(j+1),[(602+j*60,0,-5,125+10*j,94+9*j),(709+j*68,0,-7,153+7*j,124+6*j)],
         warp=lambda a,t:10-53*abs_(sin(a)),angle=1.16,offset=pi,edges='bs',normal=[0,-1,0],ridge=4)
loft('Plackart',[(634,0,10,121,104),(694,0,12,111,118)],angle=1.1,
     warp=lambda a,t:50-88*abs_(sin(a)),ridge=6,edges='bs',normal=[0,1,0])

for side, tag in [(1,'L'),(-1,'R')]:
    parts = bpy.data.collections['03 | Waist and tassets']
    for j,(end,width) in enumerate([(697,178),(788,211),(887,215),(959,181)]):
        a = np.linspace(-1,1,57)[None,:]
        t = np.linspace(0,1,33)[:,None]
        q = abs_(a)
        k = cos(a*pi*.5)
        tip = 620+(end-620)*(1-q**.68)**.8
        height = (575+10*j)*(1-t)+tip*t
        edge = 71+(width-71)*(1-q**.92)**.75
        x = (66+39*k)*(1-t)+edge*t+(12+6*j)*sin(pi*t)*k
        depth = -sin(a*pi*.5)*(102+39*t-5*j)+7
        shell('Tasset %d.%s'%(j+1,tag),xyz(side*x,depth,height),3.1,'b',normal=[side,0,0])
    parts = group('04 | Leg.'+tag)
    thigh = loft('Cuisse.'+tag,[(687,88,5,64,67),(785,92,8,85,94),(865,93,11,74,86),
        (936,95,14,57,71),(996,99,15,49,62)],warp=lambda a,t:t**3*(24*abs_(sin(a))-26*abs_(cos(a))),
        side=side,ref=1,ridge=3,rows=45)
    lines=[]
    for sign in [-1,1]:
        for j in range(3):
            lines.append(point(thigh,.5+sign*(.026+j*.066+.21*(1-s)**1.38),.22+j*.095+s*(.75-.095*j)))
    stroke('Thigh tracery.'+tag,lines,.85)
    jewel('Knee lining.'+tag,(side*102,3,1013),(49,57,74),lining)
    knee=loft('Poleyn.'+tag,[(953,98,19,40,63),(996,100,20,49,75),(1026,102,19,47,78),
        (1078,106,17,32,48)],angle=1.55,side=side,ridge=6,edges='tbs',
        warp=lambda a,t:(47-92*t)*abs_(sin(a)),normal=[0,1,0])
    shin = loft('Greave.'+tag,[(1065,107,5,54,62),(1100,110,-4,50,63),(1155,115,-16,62,71),
        (1200,118,-24,63,63),(1271,123,-25,44,47),(1334,130,-24,29,36),
        (1378,133,-22,32,38),(1422,135,-19,41,51)],side=side,ridge=5,rows=69,ref=1,
        warp=lambda a,t:(1-t)**5*(35-106*abs_(sin(a))**.74)+t**5*(32*abs_(sin(a))-20),edges='tb')
    lines = []
    for sign in [-1,1]:
        for j in range(4):
            lines.append(point(shin,.5+sign*(.012+j*.019+(.215-j*.012)*(1-s)**3),j*.129+s*(.96-j*.129)))
        for j in range(3):
            lines.append(point(shin,(1-sign)/2+sign*(.015+.21*(1-s)**3),j*.15+s*(.94-j*.15)))
    stroke('Greave flutes.'+tag,lines,1.02)
    parts = group('05 | Sabaton.'+tag)
    loft('Sole.'+tag,[(1527,144,33,49,120),(1534,144,33,50,121),(1544,144,33,50,121)],
         side=side,mat=lining,rows=4,edges='t')
    boot = loft('Shoe.'+tag,[(1390,135,-20,32,38),(1432,136,-15,39,60),
             (1477,140,1,42,81),(1507,144,27,47,112),(1530,144,33,49,121)],side=side,edges='b')
    for j in range(4):
        loft('Lame %d.%s'%(j+1,tag),[(1390+j*28,135+j*2,-16+j*7,35+j*2,49+j*13),
             (1432+j*26,137+2*j,-13+10*j,41+2*j,66+j*15)],side=side,angle=2.15,
             warp=lambda a,t:(14+3*j)*abs_(sin(a)),normal=[0,1,0],ridge=3,edges='b',rows=12)
    parts = group('06 | Arm.'+tag)
    loft('Upper sleeve.'+tag,[(319,137,-25,50,60),(396,159,-25,50,56),(519,197,-35,33,39)],
         side=side,mat=lining,edges='')
    for j in range(3):
        loft('Rerebrace %d.%s'%(j+1,tag),[(333+j*49,142+18*j,-31,50-5*j,60-6*j),
             (379+j*43,160+16*j,-32,47-4*j,58-6*j),(425+j*39,173+15*j,-34,54-5*j,64-7*j)],
             side=side,warp=lambda a,t:17*sin(a)+8*(1-cos(a)),rows=16)
    jewel('Elbow.'+tag,(side*201,-35,518),(35,39,43),lining)
    arm = loft('Vambrace.'+tag,[(535,213,-32,39,47),(568,224,-28,46,52),(605,236,-23,43,49),
        (668,261,-17,28,35),(716,276,-5,22,30)],warp=lambda a,t:-29*sin(a)*(1-t)**3,
        side=side,ridge=3,edges='tb',rows=37)
    stroke('Arm flutes.'+tag,[point(arm,.79-.42*s,.02+.56*s+j*.116) for j in range(4)],1.25)
    for j in range(2):
        loft('Elbow lame %d.%s'%(j+1,tag),[(539+j*31,210+12*j,-32,36,47),(574+j*31,222+12*j,-27,46,53)],
             side=side,angle=1.55,offset=-1.45,edges='t',warp=lambda a,t:17*cos(a),rows=10)
    loft('Cuff.'+tag,[(681,276,-7,27,31),(699,278,-3,25,29),(729,284,2,32,39)],
         side=side,warp=lambda a,t:(35*t-19)*sin(a),edges='tb')
    parts = group('07 | Gauntlet.'+tag)
    loft('Palm.'+tag,[(709,277,0,19,23),(756,293,9,26,37),(790,302,15,21,38),
        (802,302,17,14,32)],side=side,edges='b',warp=lambda a,t:6*sin(a))
    for j in range(5):
        length = [59,74,78,68,53][j]
        start = 752 if j==0 else 784+abs(j-2)*3
        for k in range(3):
            keys=[]
            for f,w in [(0,8.5),(.28,9.1),(1,7.5 if k<2 else 5.4)]:
                t = (k+f)/3
                x = 266-15*t+7*t*t if j==0 else 295+6*j+7*sin(t*pi)-23*t*t
                depth = 36+15*t if j==0 else 53-16*j+18*t*t
                keys.append((start+length*t,x,depth,w,w))
            loft('Digit %d.%d.%s'%(j,k,tag),keys,side=side,cols=16,rows=6,edges='b' if k<2 else '',radius=.78,thick=1)
            if k==2:
                jewel('Fingertip.'+tag,(side*x,depth,start+length),(5.6,5.6,5.7),steel)

parts = group('08 | Pauldrons')
a = np.linspace(-pi,pi,97)[None,:]
t = np.linspace(0,1,61)[:,None]
for tag,side,keys in [
    ('R',-1,[(0,86,157,-56,1.8,2),(.12,123,196,-83,16,31),(.28,185,217,-84,28,58),
             (.42,232,195,-68,52,79),(.59,273,154,-41,75,101),(.75,310,158,-30,72,111),
             (.87,335,169,-28,83,114),(1,350,174,-25,111,120)]),
    ('L',1,[(0,245,202,-69,1.6,2),(.25,269,190,-47,21,40),(.45,285,163,-36,45,68),
            (.65,299,145,-30,64,87),(.86,333,157,-28,65,95),(1,361,158,-27,78,101)])]:
    h,x,d,w,r = cubic(keys,t)
    if tag=='R':
        lip = -41*np.maximum(0,sin(a))**10-34*np.maximum(0,-sin(a))**3+13*abs_(cos(a))
        h = h + t**4*lip
        x = x+w*sin(a)+13*np.maximum(0,-sin(a))**4*sin(pi*t)
    else:
        h = h + t**3*(36*sin(a)-15+30*abs_(cos(a)))
        x = x+w*sin(a)
    horn = shell('Crescent' if tag=='R' else 'Dawn peak',xyz(side*x,d+r*cos(a),h),1.3,'b',loop=True,radius=2.4)
    if tag=='L':
        stroke('Peak fold',[point(horn,.25+.5*s,.72-.28*s**3)],1.35)
    else:
        inner = loft('Inner flame',[(181,146,14,1.3,1.4),(203,163,20,13,22),(241,150,19,36,47),
            (283,133,11,53,70),(321,123,6,64,73)],side=-1,thick=1.25,edges='',
            warp=lambda a,t:9*t**3*sin(a))
        for patch,count in [(horn,11),(inner,7)]:
            stroke('Crescent rays',[point(patch,.5+(i/(count-1)-.5)*(.64-.42*s),s) for i in range(count)],1.12)
        jewel('Shoulder sun',(-119,80,308),(19,10,15))

rig.hide_viewport = True
scene.camera = cams['Front']
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        space = area.spaces.active
        space.overlay.show_overlays = False
        space.shading.color_type = 'MATERIAL'
        space.shading.show_cavity = True
        space.shading.cavity_type = 'WORLD'
        space.region_3d.view_location = target
        space.region_3d.view_distance = 2.35
        space.region_3d.view_rotation = cams['Front'].rotation_euler.to_quaternion()
        space.region_3d.view_perspective = 'ORTHO'
for ob in plates:
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    assert all(e.is_manifold for e in bm.edges),ob.name
    assert bm.calc_volume(signed=True)>0,ob.name
    bm.free()
print('Closed shells',len(plates))
bpy.ops.object.select_all(action='DESELECT')
scene.render.use_persistent_data = False
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(out/'Ashen Dawn.blend'),compress=True)
render('Rebuild')

