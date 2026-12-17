"""Run Python with --register, background Blender with -P, then Python for matched views."""
from pathlib import Path
import sys
import numpy as np

root = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(root/'tools'))
import ashen_dawn_greave as g

out = root/'assets/models/production/ashen_dawn/work/ashen_dawn_04'
base = root/'assets/models/production/ashen_dawn/work/ashen_dawn_03/Ashen Dawn - Left Leg.blend'
views = {'Front': (0,-1,0), 'Left': (1,0,0), 'Back': (0,1,0), 'Right': (-1,0,0), 'Oblique': (1,-1,0)}


def reference_sections():
    import json
    import struct
    with g.source.open('rb') as f:
        f.seek(12)
        length,kind = struct.unpack('<II',f.read(8))
        assert kind==0x4e4f534a
        doc = json.loads(f.read(length))
        origin = f.tell()+8
        node = next(o for o in doc['nodes'] if o['name']=='tripo_part_1')
        mesh = doc['meshes'][node['mesh']]['primitives'][0]
        def read(i,dtype,cols):
            acc = doc['accessors'][i]
            view = doc['bufferViews'][acc['bufferView']]
            assert 'byteStride' not in view and acc['componentType']=={'<f4':5126,'<u4':5125}[dtype]
            f.seek(origin+view.get('byteOffset',0)+acc.get('byteOffset',0))
            return np.fromfile(f,dtype,acc['count']*(3 if acc['type']=='VEC3' else 1)).reshape(-1,cols)
        x,y,z = ((read(mesh['attributes']['POSITION'],'<f4',3)+node['translation'])*1564).T
        faces = read(mesh['indices'],'<u4',3)
    points = np.stack([-z,-x,778-y],axis=1)
    a,b = points[faces],points[np.roll(faces,-1,axis=1)]
    rows,areas = [],[]
    for h in range(1030,1446,5):
        above = a[...,2]>h
        crossing = above!=(b[...,2]>h)
        keep = crossing.any(axis=1)
        def intersect(mask):
            lo,hi = a[mask],b[mask]
            return lo[:,:2]+(hi-lo)[:,:2]*((h-lo[:,2:])/(hi-lo)[:,2:])
        up = intersect(crossing & ~above)
        down = intersect(crossing & above)
        assert len(up)==len(down)==keep.sum()
        bounds = np.stack([up.min(0),up.max(0)])
        rows.append([h,*bounds.mean(0),*np.ptp(bounds,axis=0)])
        cross = up[:,0]*down[:,1]-up[:,1]*down[:,0]
        centroid = ((up+down)*cross[:,None]).sum(0)/(3*cross.sum())
        areas.append([h,abs(cross.sum())/2,*centroid])
    areas = np.array(areas)
    segment = areas[(areas[:,0]>=1125)&(areas[:,0]<=1380)]
    print('GLB 1125-1380 cm3',np.trapezoid(segment[:,1],segment[:,0])/1000)
    np.savetxt(out/'Source-area.csv',areas,delimiter=',',fmt='%.3f',header='h,area_mm2,centroid_x,centroid_depth')
    return np.array(rows)


def references():
    from PIL import Image
    art = root/'ref/art-direction/传奇/Ashen Pilgrim/Tripo-v5-final-HD'
    for name,file,cx,top,sole in [('Front','01-front',625,52,1581),('Left','02-left',505,54,1590),
                                  ('Back','04-back',318,51,1598),('Right','03-right',437,41,1645)]:
        scale = (sole-top)/1545
        im = Image.open(art/(file+'.png')).convert('RGB')
        yield name,im.resize((480,960),Image.Resampling.LANCZOS,
                             box=(cx-120*scale,top+980*scale,cx+120*scale,top+1460*scale))


def register():
    from PIL import Image
    out.mkdir(parents=True,exist_ok=True)
    glb = reference_sections()
    h = glb[:,0]
    mid = (h>=1125)&(h<=1375)
    centers,widths = [],[]
    for name,im in references():
        mask = np.array(im).mean(2)<205
        span = [np.flatnonzero(row) for row in mask[(2*(h-980)).astype(int)]]
        center = np.array([(v[0]+v[-1]-479)/4 for v in span])
        width = np.array([(v[-1]-v[0]+1)/2 for v in span])
        axis,sign = {'Front':(1,1),'Left':(2,-1),'Back':(1,-1),'Right':(2,1)}[name]
        offset = np.mean(glb[mid,axis]*sign-center[mid])
        centers.append((center+offset)*sign)
        widths.append(width)
        origin = 120 if axis==1 else -18
        aligned = Image.new('RGB',im.size,'#f5f3f5')
        aligned.paste(im,(round(2*(offset-sign*origin)),0))
        aligned.save(out/f'Art-{name}.png')
    target = np.stack([h,*[(a+b)/2 for a,b in zip(centers[:2],centers[2:])],
                         *[(a+b)/2 for a,b in zip(widths[:2],widths[2:])]],axis=1)
    np.savetxt(out/'Registration.csv',np.c_[glb,target[:,1:]],delimiter=',',fmt='%.3f',
               header='h,glb_x,glb_depth,glb_width,glb_span,v5_x,v5_depth,v5_width,v5_span')
    print(np.c_[glb,target[:,1:]][::4].round(1))


def fit():
    reg = np.loadtxt(out/'Registration.csv',delimiter=',')
    h = np.array([1030,1055,1080,1105,1125,1145,1170,1190,1210,1235,1260,1290,1325,1350,1370,1390,1410,1430,1445])
    raw = reg[np.searchsorted(reg[:,0],h)]
    center = raw[:,1:3]+.88*(raw[:,5:7]-raw[:,1:3])
    size = raw[:,3:5]+.94*(raw[:,7:9]-raw[:,3:5])
    size[:,1] = np.interp(h,np.r_[1080,h[(h>=1105)&(h<=1390)],1445],
                          np.r_[135,size[(h>=1105)&(h<=1390),1],132])
    center[:,1] = np.interp(h,np.r_[1055,h[(h>=1105)&(h<=1390)],1445],
                            np.r_[3,center[(h>=1105)&(h<=1390),1],-16])
    return np.c_[h,center[:,0],center[:,1]-2.9,(size[:,0]-6.8)/2,(size[:,1]-8)/2]


def bezier(t,a,b,c,d):
    return (1-t)**3*a+3*(1-t)**2*t*b+3*(1-t)*t*t*c+t**3*d


def guides(s,h):
    x,d,w,r = np.moveaxis(g.cubic(keys,h),-1,0)
    q = np.abs(s)
    t = np.clip(q,0,1)
    u = np.clip(q-1,0,1)
    v = np.clip(q-2,0,1)
    lateral = (bezier(t,0,.24,.5,.70)+bezier(u,0,.20,.30,.30)
               +bezier(v,0,0,-.37,-1))
    depth = (bezier(t,1,.94,.83,.66)+bezier(u,0,-.17,-.45,-.76)
             +bezier(v,0,-.31,-.84,-.90))
    rounded = np.sqrt(q*q+.0625)-.25
    depth += .18*(q-rounded)*np.maximum(1-q,0)**3
    depth += .18*(np.sqrt((3-q)**2+.0225)-.15-(3-q))*np.maximum(q-2,0)**3
    crest = np.maximum(1-rounded,0)**3
    tip = 5.5*crest-6*crest*np.exp(-((h-1080)/24)**2)
    return np.stack([x+w*np.sign(s)*lateral+crest*2.2,d+r*depth+tip,h],axis=-1)


def seam(h):
    return g.cubic(np.array([[1030,1.24],[1065,1.54],[1100,1.98],[1150,2.53],
                             [1190,2.48],[1260,2.22],[1330,2.18],[1450,2.25]]),h)[...,0]


def patch(part,u,h):
    if part=='Shin':
        s = u*(.88+.13*np.exp(-((h-1145)/54)**2))
        lift = 5.1*np.sin(np.pi*u/2)**2
    elif part=='Calf':
        s = np.where(u<0,-1,1)*(3-np.abs(u)*(3.10-seam(h)))
        lift = -1.7*u**4
    else:
        s = (1 if part=='Outer' else -1)*(.81+(seam(h)-.81)*u)
        lift = 4.1*np.sin(np.pi*u/2)**2
    p = guides(s,h)
    tangent = guides(s+.001,h)-guides(s-.001,h)
    p[...,:2] += g.unit(np.stack([-tangent[...,1],tangent[...,0]],axis=-1))*np.asarray(lift)[...,None]
    return p


def limits(part,u):
    if part=='Shin':
        return 1087-29*np.abs(u)**1.2,1395+25*np.abs(u)**1.15
    if part=='Calf':
        return 1068-16*u*u,1402+40*np.abs(u)**1.15
    return 1058-2*np.sin(u*np.pi)-3*u,1412+34*u-6*u**2


def plate(part):
    u = np.linspace(0 if part in ('Outer','Inner') else -1,1,97)[None,:]
    top,hem = limits(part,u)
    h = np.linspace(top[0],hem[0],361)
    p = patch(part,u,h)
    across = g.unit(np.gradient(p,axis=1))
    ds = np.linalg.norm(np.cross(np.diff(p,axis=0),across[:-1]),axis=-1)
    length = np.vstack([np.zeros_like(u),np.cumsum(ds,axis=0)])
    distances = np.vstack([np.array([0,.8,4.2,5.1])[:,None]+0*u,
                           np.linspace(7,length[-1]-13,119),
                           length[-1]-np.array([10,9.2,8.2,1.7,.7,0])[:,None]])
    h = np.array([np.interp(a,b,c) for a,b,c in zip(distances.T,length.T,h.T)]).T
    h[4:-6] = np.linspace(h[3]+1.8,h[-6]-2.5,119)
    p = patch(part,u,h)
    du = patch(part,u+.0001,h)-patch(part,u-.0001,h)
    dh = patch(part,u,h+.01)-patch(part,u,h-.01)
    n = g.unit(np.cross(dh,du))
    if part in ('Inner','Calf'):
        n *= -1
    rise = np.zeros_like(h)
    rise[:4] = np.array([.1,1,1,0])[:,None]
    rise[-6:] = np.array([0,.8,1.6,1.6,1,.1])[:,None]
    grid = np.stack([p+n*rise[...,None],p-2.1*n])
    rows,cols = h.shape
    ix = np.arange(h.size).reshape(h.shape)
    outer = np.stack([ix[:-1,:-1],ix[1:,:-1],ix[1:,1:],ix[:-1,1:]],axis=-1).reshape(-1,4)
    edge = np.r_[ix[0,:-1],ix[:-1,-1],ix[-1,:0:-1],ix[:0:-1,0]]
    end = np.roll(edge,-1)
    walls = np.stack([edge,end,end+h.size,edge+h.size],axis=1)
    faces = np.vstack([outer,outer[:,::-1]+h.size,walls])
    ob = g.mesh_object('Dawn | '+part+'.L',grid,faces.tolist(),steel)
    ob.data.materials.append(gold)
    for face in ob.data.polygons:
        i = face.index
        row = i//(cols-1)
        face.use_smooth = i<2*len(outer)
        face.material_index = int((i<len(outer) and (row<3 or row>=rows-6)) or
                                  (i>=2*len(outer) and edge[i-2*len(outer)]//cols in (0,rows-1)))
    ob['wall_mm'] = 2.1
    return ob


def ornament(part,ctrl,width,height,fade=True):
    g.skin = trees[part]
    name = f'Dawn | {part} relief {len(g.group.objects)}.L'
    ob = g.sweep(name,ctrl,width,height,fade,sample=lambda u,h:patch(part,np.degrees(u),h))
    trees[name] = g.tree(ob,True)
    owners[name] = part


def assemble():
    for part in ('Shin','Calf','Inner','Outer'):
        ob = plate(part)
        trees[part] = g.tree(ob,True)
    ornament('Shin',[(0,1095),(0,1160),(0,1300),(0,1381)],3.8,1.3,False)
    ornament('Calf',[(0,1076),(0,1110),(0,1300),(0,1388)],3.7,1.1,False)
    for sign,part in [(-1,'Inner'),(1,'Outer')]:
        for track in [[(.54,1081),(.40,1122),(.12,1135),(.09,1208)],
                      [(.91,1091),(.63,1129),(.18,1146),(.15,1245)],
                      [(.94,1125),(.34,1166),(.32,1209),(.30,1294)],
                      [(.93,1160),(.44,1204),(.60,1294),(.61,1388)]]:
            ornament('Shin',[(sign*a,b) for a,b in track],2.15,.85)
        ornament(part,[(.91,1061),(.96,1110),(.96,1141),(.94,1189)],5.2,1.35)
        ornament(part,[(.89,1149),(.35,1200),(.43,1245),(.50,1410)],2.1,.9)
        ornament(part,[(.92,1191),(.61,1247),(.74,1322),(.76,1414)],1.75,.75)
    checks = {}
    issues = []
    for ob,(name,bvh) in zip(g.group.objects,trees.items(),strict=True):
        for label,other in checks.items():
            if label==owners.get(name):
                continue
            hits = bvh.overlap(other)
            if hits:
                points = np.array([ob.data.loop_triangles[i].center for i,j in hits])*[1000,-1000,-1000]+[0,0,1545]
                issues.append((name,label,len(hits),points.min(0).round(1).tolist(),points.max(0).round(1).tolist()))
        checks[name] = bvh
    print('Greave BVH',len(checks),'parts',issues,flush=True)
    assert not issues


def build():
    global keys,steel,gold,trees,owners,scene
    assert bpy.app.background
    out.mkdir(parents=True,exist_ok=True)
    bpy.ops.wm.open_mainfile(filepath=str(base))
    scene = bpy.context.scene
    keys = fit()
    g.group = bpy.data.collections.new('11 | Ashen Dawn - Greave plates.L')
    scene.collection.children.link(g.group)
    steel,gold = [bpy.data.materials[k] for k in ('Pearl silver','Dawn gold')]
    g.gold = gold
    trees,owners = {},{}
    assemble()
    if '--check' in sys.argv:
        return
    old = [o for o in bpy.data.collections['09 | Ashen Dawn - Greave.L'].objects if 'insert' not in o.name]
    visible = [o for o in scene.objects if o.type in ('CURVE','MESH') and not o.hide_render]
    for o in visible:
        o.hide_render = o not in old and not o.name.startswith('Dawn |')
    settings = scene.render
    settings.resolution_x,settings.resolution_y = 480,960
    scene.cycles.samples = 8
    focus = Vector((.120,.018,.325))
    for view,direction in views.items():
        cam = bpy.data.objects['Detail.Front'].copy()
        cam.data = cam.data.copy()
        cam.name = 'Shin.'+view
        bpy.data.collections['Studio'].objects.link(cam)
        cam.location = focus+Vector(direction)
        cam.rotation_euler = (focus-cam.location).to_track_quat('-Z','Y').to_euler()
        cam.data.ortho_scale = .48
        scene.camera = cam
        for version in ('03','04'):
            g.group.hide_render = version=='03'
            for ob in old:
                ob.hide_render = version=='04'
            settings.filepath = str(out/f'{version}-{view}.png')
            bpy.ops.render.render(write_still=True)
    for o in scene.objects:
        if o.type in ('MESH','CURVE') and o.name not in g.group.objects:
            o.hide_viewport = o.hide_render = True
    scene.camera = bpy.data.objects['Shin.Front']
    settings.filepath = '//Greave.png'
    bpy.ops.wm.save_as_mainfile(filepath=str(out/'Ashen Dawn - Greave Plates.L.blend'),compress=True)


def visible_region(view):
    return {
        'Front': [(76,156),(125,202),(180,248),(215,280),(251,235),(290,176),(312,137),
                  (463,137),(463,960),(368,960),(377,928),(369,901),(332,865),(283,837),
                  (240,869),(192,925),(186,960),(0,960),(0,135)],
        'Left': [(0,285),(88,285),(143,206),(180,168),(224,139),(261,81),(343,136),
                 (480,136),(480,960),(365,960),(363,883),(320,934),(278,960),(229,898),
                 (180,846),(135,818),(0,818)],
        'Right': [(0,146),(149,146),(240,112),(261,165),(331,211),(380,309),(480,309),
                  (480,834),(351,834),(286,896),(220,957),(168,932),(114,883),(0,883)],
        'Back': [(0,161),(187,161),(203,94),(243,122),(298,134),(355,121),(393,95),
                 (408,146),(480,146),(480,960),(327,960),(317,918),(269,878),(219,855),
                 (170,889),(116,950),(116,960),(0,960)]
    }[view]


def review():
    from PIL import Image,ImageDraw,ImageFont
    global keys
    keys = fit()
    reg = np.loadtxt(out/'Registration.csv',delimiter=',')
    core = reg[(reg[:,0]>=1125)&(reg[:,0]<=1380)]
    u = np.linspace(0,1,301)[None,:]
    h = core[:,:1]+0*u
    points = np.concatenate([patch(part,2*u-1 if part in ('Shin','Calf') else u,h)
                             for part in ('Shin','Calf','Inner','Outer')],axis=1)[...,:2]
    center = (points.max(1)+points.min(1))/2
    np.savetxt(out/'Body-check.csv',np.c_[core,center,np.ptp(points,axis=1)],delimiter=',',fmt='%.3f',
               header='h,glb_x,glb_depth,glb_width,glb_span,v5_x,v5_depth,v5_width,v5_span,plate_x,plate_depth,plate_width,plate_span')
    sheet = Image.new('RGB',(1120,4*550),'#22252a')
    font = ImageFont.truetype('C:/Windows/Fonts/msyh.ttc',17)
    metrics = []
    for i,(view,title) in enumerate([('Front','正面'),('Left','左侧'),('Back','背面'),('Right','右侧参考')]):
        art = Image.open(out/f'Art-{view}.png').convert('RGB')
        visible = visible_region(view)
        region = Image.new('L',art.size)
        ImageDraw.Draw(region).polygon(visible,fill=255)
        art = Image.composite(art,Image.new('RGB',art.size,'#f5f3f5'),region)
        panels = [art]
        masks = [np.array(art).mean(2)<205]
        for version in ('03','04'):
            img = Image.open(out/f'{version}-{view}.png').convert('RGBA')
            masks.append(np.array(img.getchannel('A'))>127)
            bg = Image.new('RGB',art.size,'#f5f3f5')
            bg.paste(img,mask=img.getchannel('A'))
            panels.append(bg)
        overlay = Image.blend(art,panels[-1],.44)
        draw = ImageDraw.Draw(overlay)
        for y in range(2,958):
            row = np.flatnonzero(masks[-1][y])
            if row.size:
                for x in (int(row[0]),int(row[-1])):
                    draw.line((x-1,y,x+1,y),fill='#137e8e')
        panels.append(overlay)
        for h in range(1140 if view=='Right' else 1125,1381,5):
            spans = [np.flatnonzero(mask[2*(h-980)]) for mask in masks]
            bounds = np.array([[x[0],x[-1]] for x in spans])/2
            metrics.append([view,h,*np.abs(bounds[1:]-bounds[0]).mean(1),*np.ptp(bounds,axis=1)])
        for j,(im,label) in enumerate(zip(panels,[f'V5 · {title}','03 · 旧版','04 · 分片','V5 + 04 轮廓'])):
            ImageDraw.Draw(sheet).text((280*j+13,550*i+5),label,font=font,fill='#ffe0ac')
            sheet.paste(im.crop((0,60,480,940)).resize((280,514),Image.Resampling.LANCZOS),(280*j,550*i+36))
    sheet.save(out/'Review.png')
    sheet.crop((0,0,1120,1100)).save(out/'Front-Left.png')
    np.savetxt(out/'Silhouette.csv',metrics,delimiter=',',fmt='%s',header='view,h,old_edge_mae,new_edge_mae,ref_width,old_width,new_width')
    errors = np.array([m[2:4] for m in metrics])
    for view in ('Front','Left','Back','Right'):
        print(view,errors[[m[0]==view for m in metrics]].mean(0))
    print('Edge MAE mm',errors.mean(0))


if __name__=='__main__' and 'bpy' not in sys.modules:
    register() if '--register' in sys.argv else review()

if __name__=='__main__' and 'bpy' in sys.modules:
    import bpy,bmesh
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    g.bpy,g.bmesh,g.Vector,g.BVHTree = bpy,bmesh,Vector,BVHTree
    build()
