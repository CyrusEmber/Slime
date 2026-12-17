"""Run from repo root using Blender -b -P tools/hero1_cuirass.py."""
from pathlib import Path
from math import pi,sin,cos
import sys
import bpy
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

root=Path(__file__).resolve().parents[1]
out=root/'assets/models/production/hero1/work/hero1_cuirass_v3'
out.mkdir(parents=True,exist_ok=True)
sys.path.insert(0, str(root / "tools"))
from hero1_source import open_armor
scene = open_armor(root, 'cuirass')
ref,knee,shin,boot=[bpy.data.collections[k] for k in ('01 | GLB','02 | Left knee','04 | Greave.L','05 | Boot.L')]
thigh=bpy.data.collections['06 | Cuisse.L']
fauld=bpy.data.collections['07 | Fauld']
proxy=bpy.data.collections['08 | Fit preview.R']
group=bpy.data.collections.new('09 | Cuirass')
scene.collection.children.link(group)
mats=[bpy.data.materials[k] for k in ('Smoked steel','Satin border','Recess','Edge glint')]

mats[0]=mats[0].copy()
mats[0].name='Cuirass | brushed steel'
shader=mats[0].node_tree.nodes.get('Principled BSDF')
shader.inputs['Base Color'].default_value=(.146,.113,.092,1)
shader.inputs['Roughness'].default_value=.405
nodes=mats[0].node_tree.nodes
links=mats[0].node_tree.links
noise=nodes.new('ShaderNodeTexNoise')
noise.inputs['Scale'].default_value=220
noise.inputs['Detail'].default_value=3
bump=nodes.new('ShaderNodeBump')
bump.inputs['Strength'].default_value=.15
bump.inputs['Distance'].default_value=.00008
links.new(noise.outputs['Fac'],bump.inputs['Height'])
links.new(bump.outputs['Normal'],shader.inputs['Normal'])

def mesh(name,verts,faces,colors,sharp=()):
    m=bpy.data.meshes.new(name)
    m.from_pydata((np.asarray(verts)*.001).tolist(),[],faces)
    assert not m.validate()
    m.update()
    ob=bpy.data.objects.new(name,m)
    group.objects.link(ob)
    for mat in mats:
        m.materials.append(mat)
    for f,i in zip(m.polygons,colors):
        f.material_index=i
        f.use_smooth=True
    edges={tuple(sorted(e)) for e in sharp}
    for e in m.edges:
        e.use_edge_sharp=tuple(sorted(e.vertices)) in edges
    return ob

def cubic(tab,t):
    x=tab[:,0]
    m=np.gradient(tab[:,1:],x,axis=0)
    i=np.clip(np.searchsorted(x,t)-1,0,len(x)-2)
    h=x[i+1]-x[i]
    f=(t-x[i])/h
    return (tab[i,1:]*(1+2*f)*(1-f)**2+tab[i+1,1:]*(3-2*f)*f*f+
            h*f*(1-f)*((1-f)*m[i]-f*m[i+1]))


def unit(a):
    return a/np.linalg.norm(a)
def tree(o,mat=Matrix.Identity(4)):
    m=o.data
    m.calc_loop_triangles()
    ids=[tuple(t.vertices) for t in m.loop_triangles]
    return BVHTree.FromPolygons([mat@v.co for v in m.vertices],ids,all_triangles=True),ids

plates=[]
def stud(name,p,n,r=1.34):
    x=unit(np.cross(n,[0,0,1]))
    y=np.cross(n,x)
    verts=[p+r*(z*n+d*(cos(a)*x+sin(a)*y)) for d,z in
        [(1,-.32),(1,.08),(.8,.4),(.4,.62),(.12,.68)] for a in np.arange(16)*pi/8]
    faces=[(i*16+j,i*16+(j+1)%16,(i+1)*16+(j+1)%16,(i+1)*16+j) for i in range(4) for j in range(16)]
    mesh(name,verts,faces+[tuple(range(64,80))],[2]*16+[1]*16+[3]*16+[1]*17)


# World mm, sampled waist to shoulder: half breadth, centre front, centre back.
profile=np.array([[710,92,-105,80],[730,92,-103,77],[755,92,-101,71],
    [780,99,-101,68],[815,116,-106,73],[850,131,-112,84],
    [875,135,-113,90],[900,135,-107,91],[925,133,-88,86],
    [940,128,-71,77],[960,121,-50,66]],float)
U=np.linspace(-1,1,161)
def normalize(x):
    return x/np.linalg.norm(x,axis=-1,keepdims=True)
# Read the actual upper rim of the accepted skirt in world millimetres.
def waist_curve(name):
    ob=fauld.objects[name+'.Chevron.2']
    return np.array([v.co[:] for v in ob.data.vertices[48*129:49*129]])*1000
waist=[waist_curve('Rear'),waist_curve('Front')]
def edge_height(x,front):
    r=waist[int(front)]
    return np.interp(x,r[:,0],r[:,2])

def sector(u,b,front):
    # Chevrons blend out below the ribs. The sides part around the arm socket.
    s=abs(sin(pi*u/2))
    # Let the breastplate rise above the lames as it turns toward the flanks.
    wrap=np.clip((s-.15)/.76,0,1) if front else 1.
    low=edge_height(92*s,front)+16+15*wrap*wrap*(3-2*wrap)
    top=(930 if front else 941)+(18 if front else 7)*s
    z=low*(1-b)+top*b-9*b**5*abs(u)**4

    w,y1,y2=cubic(profile,z)
    t=np.clip((b-.305)/.695,0,1)
    cut=.525*sin(pi*t)**.59
    a=u*(pi/2-cut*abs(u)**1.65)
    x=w*sin(a)
    c=cos(a)
    mid=-8+14*b
    depth=(mid-y1 if front else y2-mid)
    depth=depth*c*(1+.23*sin(a)**2)-abs(sin(a))*c**3*(17 if front else 10)
    y=mid+(-1 if front else 1)*depth
    # Front and rear agree at the underarm seam.
    return np.array([x,y,z])

def plate(name,g,sign,style):
    rows,cols=g.shape[:2]
    n=normalize(np.cross(np.gradient(g,axis=1),np.gradient(g,axis=0))*sign)
    i,j=np.indices((rows,cols))
    d=i.astype(float)
    if style=='body':
        edge=np.minimum(j,cols-1-j)
        d=np.minimum(d,np.where((i>32)&(i<103),edge*1.12,200))
    if style=='neck':
        d=np.minimum(d,rows-1-i)
    h=np.interp(d,[0,1,2,3,4,5],[.05,1.12,1.22,1.12,-.27,0])
    ridge=abs(g[:,:,0])
    h+=np.maximum(0,1-ridge/3)*.78
    # Keep the seams just inside their own half of the shell.
    outer=g+h[:,:,None]*n
    inner=g-2.1*n
    if style=='body':
        for k in (0,-1):
            mask=np.ones(rows,bool)
            mask[32:102]=False
            for arr in (outer,inner):
                arr[mask,k,1]=g[mask,k,1]+(-.46 if sign==1 else .46)
    verts=np.vstack([outer.reshape(-1,3),inner.reshape(-1,3)])
    faces=[]
    colors=[]
    sharp=[]
    k=rows*cols
    for i in range(rows-1):
        for j in range(cols-1):
            a=i*cols+j
            f=(a,a+1,a+1+cols,a+cols)
            faces.extend([f,tuple(x+k for x in reversed(f))])
            v=(d[i,j]+d[i+1,j+1])*.5
            col=3 if v<1 else 1 if v<3.5 else 2 if v<4 else 0
            if j in (79,80): col=1
            colors.extend([col,2])
            if j==80: sharp.append((a,a+cols))
    loop=list(range(cols))+list(range(2*cols-1,k,cols))+list(range(k-2,k-cols-1,-1))+list(range(k-2*cols,0,-cols))
    for a,b in zip(loop,loop[1:]+loop[:1]):
        faces.append((b,a,a+k,b+k))
        colors.append(1 if d[a//cols,a%cols]<4 else 2)
        sharp.extend([(a,b),(a+k,b+k)])
    if sign<0: faces=[tuple(reversed(face)) for face in faces]
    ob=mesh(name,verts,faces,colors,sharp)
    plates.append(ob)
    return outer,n

def ribbon(name,grid,norm,ctrl,width,project=False):
    ctrl=np.array(ctrl,float)
    t=np.linspace(0,1,105)
    pts=[]
    ns=[]
    for f in t:
        j,i=cubic(ctrl,f)
        a=int(i)
        if project:
            axis=grid[a,:,0]*(1-i+a)+grid[a+1,:,0]*(i-a)
            j=np.interp(j,axis,np.arange(161))
        b=int(j)
        def interp(v):
            return sum(v[a+r,b+s]*(1-abs(i-a-r))*(1-abs(j-b-s)) for r in (0,1) for s in (0,1))
        pts.append(interp(grid))
        ns.append(unit(interp(norm)))
    verts=[]
    for p,n,tan,f in zip(pts,ns,np.gradient(pts,axis=0),t):
        x=unit(np.cross(tan,n))
        w=width*(.23+.77*sin(pi*f)**.57)
        verts.extend([p+x*a*w+n*b for a,b in [(-.57,-.12),(-.46,.21),(0,.42),(.46,.21),(.57,-.12)]])
    faces=[(i,i+1,i+6,i+5) for k in range(len(pts)-1) for i in range(k*5,k*5+4)]
    mesh(name,verts,faces,[2,1,1,2]*(len(pts)-1))

for front in (True,False):
    label='Breast' if front else 'Back'
    sign=1 if front else -1
    g=np.array([[sector(u,b,front) for u in U] for b in np.linspace(0,1,103)])
    # Sloping shoulder deck returns to the neck opening.
    ring=np.array([[49*sin(u*pi/2),6-sign*54*cos(u*pi/2),959+4*abs(u)] for u in U])
    g=np.concatenate((g,np.array([(1-t)*g[-1]+t*ring+[0,0,3*sin(pi*t)] for t in np.linspace(0,1,21)[1:]])))
    shell,n=plate(label+'.Shell',g,sign,'body')
    for j in (53,68,92,107):
        stud(label+'.Pin',shell[6,j],n[6,j],1.13)
    # Curves in row/column space stay on the same shell as its silhouette changes.
    for side in (-1,1):
        for i,(start,end,z,width) in enumerate([
            (49,17,108,1.13),(39,30,105,1.47),(31,45,101,1.75),
            (25,57,93,1.21),(20,68,81,1.42),(15,73,70,.94),(10,76,57,.96)]):
            if not front:
                start+=6
                end*=.94
            path=[(0,2.6,start),(.23,.12*end,start+(z-start)*.31),
                  (.53,.40*end,start+(z-start)*.65),(.78,.72*end,start+(z-start)*.86),(1,end,z)]
            if i<3:
                # Continue across the shoulder fold at a consistent lateral position.
                end=(27,47,69)[i]
                endrow=(109,111,113)[i]
                ctrl=[(f,side*(4+(end-4)*f**1.52),start+(endrow-start)*f) for f in np.linspace(0,1,8)]
                ribbon(label+'.Ray',shell,n,ctrl,width*1.32,True)
            else:
                ribbon(label+'.Ray',shell,n,[(f,80+side*x,y) for f,x,y in path],width*1.32)
        for k,finish in enumerate((87,108)):
            start=(35,29)[k] if front else (39,32)[k]
            ctrl=[(t,side*(6+(finish-6)*t**1.74),start+(101-start)*t) for t in np.linspace(0,1,9)]
            ribbon(label+'.Sweep',shell,n,ctrl,1.46 if k else 1.88,True)
        for path,w in [
           ([(0,4,6),(.32,18,13),(.7,43,21),(1,79,23)],1.28),
           ([(0,20,4),(.35,23,9),(.7,28,15),(1,38,20)],.78),
           ([(0,13,45),(.42,26,56),(.75,49,64),(1,73,71)],1.85)]:
            ribbon(label+'.Branch',shell,n,[(f,80+side*x,y) for f,x,y in path],w*1.32)
        for j,i in [(20,56),(34,59),(12,18)]:
            stud(label+'.InlayPin',shell[i,80+side*j],n[i,80+side*j],.79)
    # Two nested gorget lames follow the neck and shoulder slope.
    body_tree=tree(plates[-1])[0]
    for layer in (0,1):
        rows=[]
        for f in np.linspace(0,1,22):
            row=[]
            for u in U:
                a=u*pi/2
                s,c=sin(a),cos(a)
                w=(78-18*f if not layer else 66-13*f)
                r=((97.5 if front else 89)-23*f if not layer else (84 if front else 78)-16*f)
                z=((922 if front else 935)+(36.5 if front else 24)*abs(s)**.85)*(1-f)+(960+8*abs(s))*f
                z+=5-2*f
                if layer: z=960+14*abs(s)+(21-11*abs(s))*f
                row.append([w*s,6-sign*(r*c+.55),z])
            rows.append(row)
        rows=np.array(rows)
        if layer==0:
            # Seat the rim against the breast/shoulder instead of a free ellipse.
            offsets=[]
            for p in rows[0]:
                q,_,_,dist=body_tree.find_nearest(Vector(p*.001))
                delta=np.array(q)*1000-p
                offsets.append(delta*max(0,1-3.65/(dist*1000)))
            shift=np.array(offsets)
            for _ in range(12):
                shift[1:-1]+=.25*(shift[2:]+shift[:-2]-2*shift[1:-1])
            if front:
                for j,u in enumerate(U):
                    weight=np.clip((.56-abs(u))/.32,0,1)
                    z=919+41*abs(sin(u*pi/2))
                    x=rows[0,j,0]
                    q,n_hit,_,_=body_tree.ray_cast(Vector((x*.001,-.18,z*.001)),Vector((0,1,0)))
                    if q is not None and weight>0:
                        goal=np.array([x,q.y*1000-3.85/max(.45,abs(n_hit.y)),z])
                        shift[j]+=weight*(goal-rows[0,j]-shift[j])
                for _ in range(12):
                    shift[1:-1]+=.24*(shift[2:]+shift[:-2]-2*shift[1:-1])
                shift[80]=[0,-5.6,-8]
            shift[:,1]*=np.minimum(1,abs(np.cos(U*pi/2))*5)
            for i,f in enumerate(np.linspace(0,1,22)):
                rows[i]+=shift*(1-.72*f)
        else:
            for i,f in enumerate(np.linspace(0,1,22)):
                rows[i]+=shift*(.28-.2*f)
                rows[i,:,2]-=1.0
        neck,nn=plate(label+'.Gorget.'+str(layer),rows,sign,'neck')
        # Recessed leather return closes the line of sight beneath the metal lip.
        lip=neck[0]-nn[0]*1.6
        rows=[lip]
        for f in (.45,1):
            row=lip.copy()
            row[:,0]*=1-.12*f
            row[:,1]=6+(row[:,1]-6)*(1-.18*f)
            row[:,2]-=f*8*(1-.67*abs(np.cos(U*pi/2)))
            rows.append(row)
        faces=[(i+j,i+j+1,i+j+162,i+j+161) for i in (0,161) for j in range(160)]
        if front: faces=[tuple(reversed(face)) for face in faces]
        pad=mesh(label+'.Lip',np.array(rows).reshape(-1,3),faces,[2]*len(faces))
        pad.data.materials[2]=bpy.data.materials['Cuisse | dark lining']
        for j in (43,117):
            stud(label+'.Rivet',neck[10,j],nn[10,j],1.25)

# Dark flexible joins occupy the underarm, waist and the space below the gorget.
material=bpy.data.materials['Cuisse | dark lining']
def insert(name,sections):
    N=144
    verts=[]
    for z,x,y,cy,fall in sections:
        for a in np.arange(N)*2*pi/N:
            s,c=sin(a),cos(a)
            if name=='Cuirass.Waist.Lining':
                z0=edge_height(x*s,c>=0)+fall
                verts.append([x*s,cy-y*c+1.5*max(-c,0)**3-3*max(c,0)**4,z0])
            else:
                verts.append([x*s,cy-y*c,z-fall*(1-abs(s))**1.45])
    faces=[(i*N+j,i*N+(j+1)%N,(i+1)*N+(j+1)%N,(i+1)*N+j)
           for i in range(len(sections)-1) for j in range(N)]
    o=mesh(name,verts,faces,[2]*len(faces))
    o.data.materials[2]=material
insert('Cuirass.Waist.Lining',[(0,84,86,-11,-9),(0,85,86,-11,2),
       (0,84,85,-11,11),(0,83,77,-9,16),(0,80,70,-8,30),(0,88,69,-7,64)])
insert('Cuirass.Doublet',[(783,92,69,-6,0),(811,108,74,-5,0),
       (855,116,80,-3,0),(888,119,80,0,0),(920,114,70,3,0),(944,80,55,5,2)])
insert('Gorget.Padding',[(939,58,54,6,16),(958,60,56,6,13),(965,57,59,6,8),
        (978,50,59,6,3),(979,47,54,6,3),(948,45,51,6,8),(923,42,49,6,5)])

rows=[]
for f in np.linspace(0,1,28):
    row=[]
    for u in U:
        # One continuous piece around both sides. Its ends tuck behind the front V.
        a=u*2.96
        s,c=sin(a),cos(a)
        x=(88-2*f)*s
        tuck=np.clip((abs(a)-2.67)/.28,0,1)
        z=edge_height(x,c<0)+16+27*f+10*tuck*tuck*(3-2*tuck)*(1-f)
        radius=(83 if c>=0 else 87)-7*f
        row.append([x,-8+radius*c-5*abs(s)*c**3,z])
    rows.append(row)
rear,rn=plate('Lumbar.Lame',np.array(rows),-1,'lumbar')
for j in (16,36,62,98,124,144):
    stud('Lumbar.Pin',rear[7,j],rn[7,j],1.1)

trees=[(o.name,tree(o)[0]) for o in fauld.objects if 'Chevron' in o.name or '.High' in o.name and len(o.data.vertices)>1000]
for o in plates:
    t,idx=tree(o)
    hits=[(i,j) for i,j in t.overlap(t) if not set(idx[i])&set(idx[j])]
    assert not hits,(o.name,len(hits))
    for name,other in trees:
        hits=t.overlap(other)
        if hits:
            pts=np.array([o.data.vertices[idx[i][0]].co for i,j in hits])*1000
            print('CONTACT',np.unique([idx[i][0]//161 for i,j in hits])[[0,-1]],o.name,name,len(hits),pts.min(0).round(),pts.max(0).round())
            raise AssertionError((o.name,name,len(hits)))
    trees.append((o.name,t))
print('CHECK collision-free',len(plates))
target=Vector((0,-.006,.839))
cams={}
for name,d in [('Front',(0,-1,0)),('Left',(1,0,0)),('Back',(0,1,0)),('Oblique',(.65,-1,.1))]:
    cam=cams[name]=bpy.data.objects[name]
    cam.location=target+Vector(d)
    cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.ortho_scale=.375
for o in scene.objects:
    if o.type=='LIGHT':
        o.location+=target-Vector((0,-.01,.625))
        o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler()
def render(prefix,views):
    for view in views:
        scene.camera=cams[view]
        scene.render.filepath=str(out/(prefix+'-'+view+'.png'))
        bpy.ops.render.render(write_still=True)
scene.render.resolution_x=475
scene.render.resolution_y=475
scene.cycles.samples=5
if '--draft' in sys.argv:
    render('Draft',cams)
    sys.exit(0)
scene.camera=cams['Oblique']
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            reg=area.spaces.active.region_3d
            reg.view_location=target
            reg.view_distance=.48
            reg.view_rotation=scene.camera.rotation_euler.to_quaternion()
            reg.view_perspective='ORTHO'
scene.render.resolution_x=1300
scene.render.resolution_y=1300
scene.cycles.samples=24
proxy.hide_viewport=True
proxy.hide_render=True
bpy.ops.wm.save_as_mainfile(filepath=str(out/'Hero1-Cuirass-v3.blend'),compress=True)
proxy.hide_viewport=False
proxy.hide_render=False
render('Study',cams)
for c in cams.values():
    c.location.z-=.090
    c.data.ortho_scale=.456
scene.render.resolution_x=990
scene.render.resolution_y=1230
render('Fit',['Front','Oblique'])
page="""<!doctype html><html lang="zh"><meta charset="utf-8"><title>Hero1 胸甲</title>
<style>body{margin:auto;padding:20px;background:#191c21;color:white;font:16px system-ui;max-width:1200px}
section{display:grid;grid-template-columns:1fr 1fr;gap:2px;margin:18px auto}
figure{background:#fbf9f8;margin:0}figcaption{padding:11px 16px;background:#30353a;color:#ffedd6}
img,svg{display:block;width:100%}</style><h2>Hero1　/　胸甲</h2>
<p>V5 原画与新版。右大腿仅作镜像预览。本轮只制作胸背甲、领甲和腰部衔接，未加肩甲、头盔与手臂。</p>"""
art='../../../../../../ref/art-direction/传奇/Ashen%20Pilgrim/Tripo-v5-final-HD/'
if all((out.parent/'hero1_cuirass_v2'/f'Study-{v}.png').is_file() for v in ('Front', 'Left', 'Back')):
    page+='<section id="Waist">'
    for path,label in [('../hero1_cuirass_v2/','修改前'),('','修改后')]:
        page+=f'<figure><figcaption>{label}　/　侧腰</figcaption><svg viewBox="236 815 820 392"><image href="{path}Study-Left.png" width="1300" height="1300"/></svg></figure>'
    page+='</section>'
    for v,title in [('Front','正面'),('Left','侧面'),('Back','背面')]:
        page+=f'<section id="Delta{v}">'
        for path,label in [('../hero1_cuirass_v2/','修改前'),('','修改后')]:
            page+=f'<figure><figcaption>{label}　/　{title}</figcaption><img src="{path}Study-{v}.png"></figure>'
        page+='</section>'
else:
    page += '<p>缺少 V2 历史视图，仅展示原画和当前装配。</p>'
for v,label,file,w,h,box in [('Front','正面','01-front',941,1672,'233 202 475 475'),
    ('Left','左侧','02-left',933,1686,'237 202 475 475'),('Back','背面','04-back',933,1686,'230 202 475 475')]:
    page+=f'<section id="{v}"><figure><figcaption>V5 原画　/　{label}</figcaption><svg viewBox="{box}"><image href="{art}{file}.png" width="{w}" height="{h}"/></svg></figure>'
    page+=f'<figure><figcaption>胸甲　/　{label}</figcaption><a href="Study-{v}.png"><img src="Study-{v}.png"></a></figure></section>'
page+='<section id="Whole">'
for v,title in [('Front','正面'),('Oblique','左前方')]:
    page+=f'<figure><figcaption>胸甲与裙甲　/　{title}</figcaption><a href="Fit-{v}.png"><img src="Fit-{v}.png"></a></figure>'
(out/'review.html').write_text(page+'</section>',encoding='utf8')
