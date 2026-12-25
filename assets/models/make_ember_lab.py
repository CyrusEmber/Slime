"""Build the reusable Ember laboratory kit in an empty background Blender.
Local coordinates below are Godot metres (+Y up, +Z facing the room).
The .blend is editable. Export reads evaluated meshes, not the recipe arrays.
"""
from pathlib import Path
from io import BytesIO
from math import cos, sin, pi, tau, atan2
from random import Random
import base64
import re
import struct
import sys

import bpy
import bmesh
from mathutils import Vector, Matrix

sys.path.insert(0, str(Path(__file__).resolve().parent))
from mesh_budget import arc_segments, check_triangles

# Evaluated V8 baselines, then the maximum for each game mesh.
GLASS_BUDGET = {'culture_bell': (5428, 2400), 'rolled_lip': (2464, 1250)}
# All remaining baselines are evaluated V9 counts. Budget individual variants
# so savings on a single crest cannot hide regressions on repeated blocks.
KIT_BUDGET = {
    **GLASS_BUDGET,
    'assay_head': (3472, 2770), 'backing': (12, 12), 'balance': (2316, 1740),
    'bar': (540, 240), 'bolt': (540, 240), 'box': (1112, 570),
    'brick0': (188, 80), 'brick1': (188, 80), 'brick2': (188, 80),
    'clamp': (800, 530), 'cloth': (756, 640), 'crag0': (198, 150),
    'crag1': (230, 160), 'crag2': (242, 170), 'crag3': (260, 180),
    'crest': (8172, 4570), 'culture_tray': (3836, 2670), 'fern0': (1540, 770),
    'fern1': (1540, 770), 'fern2': (1540, 770), 'flask': (1212, 800),
    'flask_stopper': (60, 40), 'floor0': (174, 80), 'floor1': (186, 80),
    'floor2': (186, 80), 'floor3': (160, 80), 'folio': (1620, 700),
    'hinge': (620, 410), 'impost': (432, 190), 'ivy0': (784, 420),
    'ivy1': (784, 420), 'ivy2': (784, 420), 'jar': (828, 490),
    'jar_stopper': (60, 60), 'mortar': (704, 550), 'oak_plank': (292, 180),
    'padlock': (1516, 950), 'phial': (956, 570), 'phial_stopper': (60, 40),
    'rear_seal': (586, 320), 'render': (1144, 530), 'retort_cage': (1348, 1250),
    'retort_glass': (252, 170), 'rim': (4732, 2500), 'roots0': (528, 420),
    'roots1': (528, 420), 'roots2': (528, 420), 'rubble0': (186, 110),
    'rubble1': (190, 120), 'rubble2': (216, 120), 'rubble3': (196, 120),
    'rubble4': (182, 110), 'socket': (2696, 1780), 'step0': (188, 80),
    'step1': (188, 80), 'step2': (188, 80), 'step3': (188, 80),
    'stone0': (188, 80), 'stone1': (188, 80), 'stone2': (188, 80),
    'stone3': (182, 80), 'stone4': (188, 80), 'strap': (1512, 1150),
    'trestle': (648, 280), 'vent': (208, 208), 'voussoir0': (108, 50),
    'voussoir1': (132, 70), 'voussoir2': (216, 100),
}

# Finish ids are the UV2.x contract with ember_lab.gdshader.
FINISH = {
    'ashlar': ('a39179', 0), 'chalk': ('c4ae8a', 0), 'flag': ('87796b', 0),
    'mortar': ('514941', 0), 'brick': ('975d42', 0), 'slate': ('635951', 0),
    'oak': ('835533', 1), 'darkwood': ('513523', 1), 'bark': ('473321', 1),
    'iron': ('494345', 2), 'rust': ('76452d', 2), 'black': ('241e1c', 2),
    'brass': ('d59b4e', 3), 'bronze': ('a36335', 3),
    'leather': ('592e21', 4), 'linen': ('c3ab82', 4), 'page': ('d6b987', 4),
    'moss': ('62602a', 5), 'leaf': ('8e933d', 5), 'shade': ('3d5127', 5),
    'glass': ('badbda', 6), 'olive': ('7d9148', 6), 'amber': ('b26832', 6),
    'ink': ('24332d', 4), 'clay': ('9c7050', 4),
}
rng = Random(1349)
V = Vector
UP = V((0, 1, 0))
RIGHT = V((1, 0, 0))
FRONT = V((0, 0, 1))


class Part:
    def __init__(self, name, category, bevel=0):
        self.name, self.category, self.bevel = name, category, bevel
        self.verts, self.faces, self.tags = [], [], []

    def add(self, points, faces, mat, smooth=False):
        start = len(self.verts)
        self.verts.extend((x, -z, y) for x, y, z in points)
        for f in faces:
            self.faces.append(tuple(start+i for i in f))
            self.tags.append((mat, smooth))

    def loft(self, rings, mat, smooth=False):
        n = len(rings[0])
        faces = [tuple(reversed(range(n)))]
        for j in range(len(rings)-1):
            for i in range(n):
                a, b = j*n+i, j*n+(i+1)%n
                faces.append((a,b,b+n,a+n))
        faces.append(tuple(range((len(rings)-1)*n,len(rings)*n)))
        self.add([p for ring in rings for p in ring],faces,mat,smooth)

    def panel(self, outline, z, depth, mat):
        self.loft([[(x,y,z+side*depth/2) for x,y in outline] for side in (-1,1)],mat)

    def box(self, center, size, mat, angle=0):
        rot = Matrix.Rotation(angle,3,'Z')
        extent = V(size)*0.5
        self.loft([[V(center)+rot @ V((i*extent.x,j*extent.y,k*extent.z))
                    for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]] for k in (-1,1)],mat)

    def turn(self, center, profile, mat, count=24, axis=UP):
        # Keep hand-authored flats (nuts etc.) and cap round parts by size.
        radius = max(r for _,r in profile)
        count = min(count, max(6,arc_segments(radius,tolerance=min(.0018,radius*.15),multiple=2)))
        axis = V(axis).normalized()
        u = axis.orthogonal().normalized()
        v = axis.cross(u)
        self.loft([[V(center)+h*axis+r*(cos(tau*i/count)*u+sin(tau*i/count)*v)
                    for i in range(count)] for h,r in profile],mat,True)

    def rod(self, a, b, radius, mat, end=None, count=10):
        d = V(b)-V(a)
        self.turn(a,[(0,radius),(d.length,end or radius)],mat,count,d)

    def tube(self, points, r, mat, n=10):
        n = min(n,max(6,arc_segments(r,tolerance=min(.0015,r*.15),multiple=2)))
        path = list(map(V,points))
        rings=[]
        prev = None
        for i,c in enumerate(path):
            axis=(path[min(i+1,len(path)-1)]-path[max(0,i-1)]).normalized()
            u = axis.orthogonal().normalized() if prev is None else (prev-axis*prev.dot(axis)).normalized()
            v = axis.cross(u)
            prev = u
            rings.append([c+r*(u*cos(j*tau/n)+v*sin(j*tau/n)) for j in range(n)])
        self.loft(rings,mat,True)

    def finish(self):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        if mesh.validate():
            raise ValueError(self.name)
        slots = list(dict.fromkeys(m for m,_ in self.tags))
        for name in slots:
            mesh.materials.append(bpy.data.materials[name])
        for p,(name,smooth) in zip(mesh.polygons,self.tags,strict=True):
            p.material_index = slots.index(name)
            p.use_smooth = smooth
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new(self.name,mesh)
        group = bpy.data.collections.get(self.category)
        if group is None:
            group = bpy.data.collections.new(self.category)
            bpy.context.scene.collection.children.link(group)
        obj.location = (len(group.objects)%7*4.3, len(bpy.context.scene.collection.children)*11
                        +len(group.objects)//7*3.2,0)
        group.objects.link(obj)
        if self.bevel:
            mod = obj.modifiers.new('Worn arrises','BEVEL')
            # A single chamfer keeps the wear highlight on instanced edges.
            mod.width,mod.segments,mod.angle_limit = self.bevel, 1, 0.80
            mod.harden_normals = True
        return obj


def masonry():
    # Irregular sawn cores, separately clipped corners and worn arrises.
    for kind,w,h,d,mat,n in [('stone',.82,.4,.42,'ashlar',5),('floor',1.06,.07,.68,'flag',4),
                             ('step',1.64,.26,.60,'chalk',4),('brick',.34,.115,.15,'brick',3),
                             ('rubble',.44,.33,.38,'slate',5)]:
        for j in range(n):
            p=Part(kind+str(j),'01 Masonry',min(.012,h*.14))
            corners=[]
            for x,z in [(-1,-1),(-1,1),(1,1),(1,-1)]:
                cut = rng.uniform(.02,.11) if kind!='rubble' else rng.uniform(.12,.37)
                if kind=='step' and z==1 and j>1 and x==1:
                    cut=.31
                pts=[(x*(.5-cut)*w,z*.5*d),(x*.5*w,z*(.5-cut)*d)]
                corners.extend(pts if x*z==1 else reversed(pts))
            rings=[]
            for y in [-.5,.32,.5]:
                ring=[]
                for x,z in corners:
                    k=rng.uniform(.71,1.03) if kind=='rubble' else rng.uniform(.977,1.006)
                    if y==.5:
                        k*=.98 if kind!='step' else .987
                    ring.append((x*k,y*h,z*k))
                rings.append(ring)
            # The intermediate course carries the broken rubble silhouette.
            # Sample all three rings to preserve the seeded neighbouring parts.
            p.loft(rings if kind=='rubble' else rings[::2],mat)
            p.finish()
    p=Part('backing','01 Masonry')
    p.box((0,0,0),(1,1,1),'mortar')
    p.finish()
    for i in range(3):
        p=Part('voussoir'+str(i),'01 Masonry',.023)
        outline=[(-.25,-.21),(.245,-.21),(.194,.21),(-.20,.21)]
        if i==1:
            outline=[(-.25,-.22),(.22,-.22),(.19,.09),(.11,.16),(.065,.21),(-.20,.21)]
        p.panel(outline,0,.65,'chalk')
        if i==2:
            p.panel([(-.23,-.25),(.23,-.25),(.16,.29),(-.16,.29)],.32,.19,'ashlar')
        p.finish()
    p=Part('impost','01 Masonry',.012)
    for y,w,h,d in [(-.14,.53,.08,.59),(-.08,.61,.065,.66),(0,.66,.11,.72),(.09,.76,.07,.8)]:
        p.box((0,y,0),(w,h,d),'chalk')
    p.finish()
    # Plaster is a skin over running bond. Negative space exposes the bricks.
    p=Part('render','01 Masonry',.006)
    crack=[(.44,1.5),(.39,1.24),(.30,1.18),(.26,.94),(.16,.91),(.18,.85),
           (.02,.64),(.045,.51),(-.12,.31),(-.08,.2),(-.14,.055),(-.3,-.12),(-.32,-.31)]
    p.panel([(-2,-1.5),(-2,1.5)]+crack+[(-.61,-.38),(-.63,-.54),(-.88,-.59),
             (-.97,-.92),(-1.27,-1.01),(-1.32,-1.29),(-1.45,-1.5)],0,.055,'chalk')
    p.panel([(x+.016+rng.random()*.016,y) for x,y in crack[:10]]+
            [(.08,.17),(.1,.11),(.44,.04),(.42,-.16),(.71,-.18),(.68,-.48),
             (1.14,-.49),(1.1,-.72),(1.8,-.73),(1.78,-1.5),(2,-1.5),(2,1.5)],0,.06,'ashlar')
    p.finish()

def gate():
    p=Part('bar','02 Ironwork',.006)
    p.box((0,0,0),(.09,2.64,.11),'iron')
    for sign in [-1,1]:
        for off,width,h in [(1.14,.123,.08),(1.056,.111,.04)]:
            p.box((0,sign*off,0),(width,h,width+.01),'rust')
    p.finish()
    p=Part('strap','02 Ironwork',.009)
    p.box((0,0,0),(2.48,.18,.15),'iron')
    for j in range(-4,5):
        p.turn((.26*j,0,.073),[(0,.041),(.009,.044),(.02,.036),(.032,.019)],'rust',10,FRONT)
    p.finish()
    p=Part('hinge','02 Ironwork',.005)
    p.rod((0,-.18,0),(0,.18,0),.075,'iron',count=16)
    for i in [-1,1]:
        p.turn((0,i*.123,0),[(-.03,.081),(.03,.081)],'rust',14)
    p.panel([(0,-.058),(.38,-.044),(.46,0),(.38,.044),(0,.058)],0,.042,'rust')
    p.finish()
    p=Part('bolt','02 Ironwork',.006)
    p.box((0,0,0),(.94,.074,.085),'iron')
    for x in [-.37,.18,.36]:
        p.box((x,0,0),(.06,.15,.144),'rust')
    p.box((-.23,.06,0),(.048,.16,.05),'bronze')
    p.finish()
    p=Part('padlock','02 Ironwork',.0015)
    p.tube([(.105*cos(pi*i/16),.03+.127*sin(pi*i/16),0) for i in range(17)],.023,'rust',12)
    p.panel([(-.175,.054),(.175,.054),(.175,-.176),(.14,-.24),(.095,-.264),
             (-.095,-.264),(-.14,-.24),(-.175,-.176)],0,.115,'bronze')
    p.box((0,.037,0),(.36,.041,.129),'brass')
    for x in [-.135,.135]:
        for y in [-.015,-.19]:
            p.rod((x,y,.054),(x,y,.069),.012,'brass')
    p.turn((0,-.08,.057),[(0,.037),(.008,.037)],'black',18,FRONT)
    p.panel([(-.014,-.09),(.014,-.09),(.029,-.181),(-.029,-.181)],.061,.009,'black')
    p.finish()


def joinery():
    p=Part('trestle','03 Joinery',.008)
    for s in [-1,1]:
        p.box((s*.08,.437,0),(.137,.875,.147),'darkwood',s*.155)
        p.box((s*.14,.1,0),(.143,.08,.158),'iron',s*.155)
    p.box((0,.234,0),(.51,.084,.168),'oak')
    p.box((0,.85,0),(.78,.123,.154),'oak')
    p.finish()
    p=Part('oak_plank','03 Joinery',.009)
    p.box((0,0,0),(3.18,.086,.232),'oak')
    for x in [-1.27,1.27]:
        p.turn((x,.043,0),[(0,.018),(.004,.016)],'iron',8)
    p.finish()
    p=Part('box','03 Joinery',.004)
    for i in range(3):
        p.box((0,.085+i*.155,0),(.72,.15,.5),'darkwood' if i==2 else 'oak')
    for x in [-.286,.286]:
        p.box((x,.246,0),(.056,.477,.512),'iron')
        for y in [.048,.42]:
            p.rod((x,y,.25),(x,y,.268),.012,'bronze')
    p.box((0,.30,.26),(.10,.15,.026),'rust')
    p.finish()
    p=Part('folio','03 Joinery',.003)
    for y in [.008,.095]:
        p.box((0,y,0),(.383,.016,.284),'leather')
        for x in [-.166,.166]:
            p.box((x,y,.119),(.056,.021,.048),'bronze')
    for j in range(4):
        p.box((0,.025+j*.018,0),(.365,.017,.262-rng.random()*.008),'page')
    p.box((0,.05,.139),(.387,.094,.026),'leather')
    for x in [-.166,-.112,.112,.166]:
        p.box((x,.05,.152),(.012,.095,.014),'brass')
    p.finish()
    # A folded linen runner draped over the front edge.
    p=Part('cloth','03 Joinery')
    path=[(-.32,.018),(.26,.018),(.34,.01),(.361,-.015),
          (.365,-.09),(.37,-.20),(.382,-.31),(.395,-.41)]
    rings=[]
    for i in range(19):
        wave=.012*sin(i*1.59)+.005*cos(i*.73)
        ring=[]
        for s in [1,-1]:
            for j in (range(len(path)) if s==1 else reversed(range(len(path)))):
                z,y=path[j]
                ring.append((.023*(i-9), y+(.005*s+wave if j<3 else 0)+(.034*sin(i*.39) if j==7 else 0),
                             z+(.005*s+wave*(j-2)*.55 if j>=3 else 0)))
        rings.append(ring)
    p.loft(rings,'linen',True)
    p.finish()


def instruments():
    p=Part('balance','04 Instruments')
    p.turn((0,0,0),[(0,.15),(.03,.15),(.045,.126),(.058,.08),(.087,.063),(.121,.036),
                      (.17,.031),(.20,.04),(.22,.025),(.59,.016),(.601,.036),(.635,.042),
                      (.684,.025),(.706,.035),(.733,.011)],'brass',32)
    p.panel([(-.435,.601),(-.41,.633),(-.19,.628),(0,.657),(.19,.628),(.41,.633),
             (.435,.601),(.35,.61),(.11,.596),(0,.571),(-.11,.596),(-.35,.61)],.04,.026,'bronze')
    p.rod((0,.621,.045),(0,.621,.077),.033,'brass')
    p.panel([(-.014,.611),(.014,.611),(0,.38)],.067,.006,'brass')
    for s in [-1,1]:
        c=V((s*.389,.162,.04))
        p.turn(c,[(0,.047),(.028,.125),(.061,.173),(.072,.175),(.073,.16),(.052,.14),
                  (.023,.085),(.015,.037)],'brass',32)
        for j in range(3):
            a=tau*j/3
            hook=c+V((.164*cos(a),.062,.164*sin(a)))
            p.rod(hook,c+UP*.46,.0043,'bronze',count=6)
        p.turn(c+UP*.448,[(0,.012),(.022,.017),(.034,.009)],'brass',12)
    p.finish()
    p=Part('mortar','04 Instruments')
    p.turn((0,0,0),[(0,.12),(.032,.128),(.059,.108),(.196,.178),(.229,.19),(.242,.156),
                    (.18,.133),(.085,.057)],'flag',32)
    p.turn((.04,.14,0),[(0,.05),(.04,.054),(.12,.031),(.34,.037),(.37,.028)],
           'chalk',20,(.46,1,.2))
    p.finish()
    p=Part('clamp','04 Instruments',.002)
    p.box((0,.02,0),(.246,.04,.156),'darkwood')
    p.rod((-.065,.04,0),(-.065,.56,0),.015,'bronze')
    p.box((-.065,.35,0),(.064,.064,.067),'brass')
    p.rod((-.17,.35,0),(.124,.35,0),.012,'iron')
    for s in [-1,1]:
        p.tube([(.18+.062*cos(t),.35+s*.06*sin(t),0) for t in [pi,2.7,2.25,1.7,1.24]],.009,'bronze')
    p.finish()
    for name,mat,profile in [
        ('phial','olive',[(0,.08),(.02,.098),(.21,.098),(.251,.091),(.29,.042),(.396,.033)]),
        ('flask','glass',[(0,.07),(.01,.09),(.062,.122),(.129,.129),(.197,.118),(.263,.074),(.29,.037),(.44,.034)]),
        ('jar','amber',[(0,.092),(.018,.102),(.22,.102),(.237,.079),(.277,.065)])]:
        h,r=profile[-1]
        p=Part(name,'04 Instruments')
        wall=profile+[(h+.005,r+.009),(h+.026,r+.009),(h+.028,r-.007)]
        wall.extend((max(.013,y),x-.008) for y,x in reversed(profile))
        p.turn((0,0,0),wall,mat,32)
        p.finish()
        p=Part(name+'_stopper','04 Instruments')
        p.turn((0,h,0),[(-.014,r-.011),(.059,r-.004)],'oak',16)
        p.finish()

def culture_apparatus():
    """The split seal, pressure head and failed reagent circuit share a tray datum."""
    group='06 Culture apparatus'
    origin=V((0,0,0))

    def arc(part,profile,start,end,mat,segments):
        part.loft([[(r*cos(a),y,r*sin(a)) for r,y in profile]
                   for a in (start+(end-start)*i/segments for i in range(segments+1))],mat)

    p=Part('culture_tray',group)
    p.turn(origin,[(-.064,1.26),(-.014,1.26),(.006,1.23),(.011,1.12),
                   (.008,1.05),(.003,.94)],'iron',72)
    for j in range(8):
        a=j*tau/8
        for r,w in [(.54,.014),(.87,.009),(1.065,.028)]:
            spans=arc_segments(r+w,pi/4-.034,tolerance=.002)
            arc(p,[(r,0),(r+w,0),(r+w,.016),(r,.016)],a+.017,a+pi/4-.017,'brass',spans)
        for i in range(6):
            b=a+i*pi/24
            d=V((cos(b),0,sin(b)))
            p.rod(.90*d+.012*UP,(1.04 if not i else .972)*d+.012*UP,
                  .009 if not i else .005,'bronze',count=4)
    p.finish()

    p=Part('rim',group)
    arc(p,[(1.08,-.03),(1.43,-.03),(1.43,.063),(1.37,.131),
           (1.30,.148),(1.13,.148),(1.08,.098)],-.86,.86,'iron',32)
    arc(p,[(1.11,.117),(1.32,.117),(1.32,.17),(1.27,.19),(1.11,.19)],
        -.85,.85,'bronze',32)
    for r,h in [(1.105,.168),(1.39,.10),(1.226,.193)]:
        spans=arc_segments(r,1.70,tolerance=.002,multiple=2)
        p.tube([(r*cos(a),h,r*sin(a)) for a in
                (-.85+i*1.70/spans for i in range(spans+1))],.014,'brass')
    for j in range(-4,5):
        a=j*.194
        foot=V((1.165*cos(a),.184,1.165*sin(a)))
        p.turn(foot,[(0,.036),(.009,.036),(.012,.031)],'black',12)
        p.turn(foot,[(.012,.027),(.033,.027),(.038,.02)],'brass',6)
    p.finish()

    # A continuous horseshoe gasket closes the rear of the two bolted shoes.
    arc(p:=Part('rear_seal',group),[(1.10,-.025),(1.4,-.025),(1.4,.08),
        (1.32,.15),(1.12,.15)],.86,pi-.86,'iron',16)
    arc(p,[(1.12,.14),(1.32,.14),(1.32,.185),(1.12,.185)],.85,pi-.85,'bronze',16)
    p.finish()

    # Sweep a single thick shell around the intact back. Only the stair-facing
    # edges vary with height. The upper shoulder rejoins a complete rolled lip.
    p=Part('culture_bell',group)
    levels=[(.17,.84,.84),(.225,.88,.80),(.285,.67,.75),(.34,.72,.55),
            (.435,.46,.62),(.51,.54,.37),(.62,.33,.45),(.73,.43,.30),
            (.815,.36,.56),(.94,.63,.58),(1.025,.58,.81),(1.10,.88,.78),
            (1.18,1.01,1.19),(1.215,1.22,1.28)]
    edges=[rng.uniform(-.038,.038) for _ in range(2*len(levels)-1)]
    rows=[]
    for i,(y,a,b) in enumerate(levels):
        left=a+edges[2*i]
        right=b+edges[(2*i+1)%len(edges)]
        radius=1.253-.085*max(0,(y-1.025)/.19)**2
        rows.append((y,radius,left,right))
    # Keep every fracture sample. Use the widest arc for all courses to
    # preserve the shared seams of the inner and outer skins.
    steps=arc_segments(1.267,max(pi+a+b for _,_,a,b in rows),tolerance=.0033,multiple=4)
    points=[]
    faces=[]
    for y,r,a,b in rows:
        for j in range(steps+1):
            angle=-a+(pi+a+b)*j/steps
            for offset in (-.014,.014):
                points.append(((r+offset)*cos(angle),y,(r+offset)*sin(angle)))
    stride=2*(steps+1)
    for i in range(len(rows)-1):
        for j in range(steps):
            k=i*stride+2*j
            for side in (k,k+1):
                faces.append((side,side+2,side+stride+2,side+stride))
        for k in (i*stride,i*stride+2*steps):
            faces.append((k,k+1,k+stride+1,k+stride))
    for i in (0,len(rows)-1):
        for j in range(steps):
            k=i*stride+2*j
            faces.append((k,k+1,k+3,k+2))
    p.add(points,faces,'glass',True)
    p.finish()

    p=Part('rolled_lip',group)
    profile=[(1.151,1.21),(1.185,1.21),(1.15,1.268),(1.102,1.313),
             (1.098,1.36),(1.122,1.374),(1.12,1.401),(1.085,1.414),
             (1.055,1.397),(1.062,1.296),(1.114,1.255)]
    n=len(profile)
    segments=arc_segments(max(r for r,_ in profile),tolerance=.002,multiple=4)
    points=[(r*cos(i*tau/segments),y,r*sin(i*tau/segments)) for i in range(segments) for r,y in profile]
    faces=[(i*n+j,i*n+(j+1)%n,((i+1)%segments)*n+(j+1)%n,((i+1)%segments)*n+j)
           for i in range(segments) for j in range(n)]
    p.add(points,faces,'glass',True)
    p.finish()

    p=Part('socket',group,.004)
    p.turn(origin,[(-.026,.238),(.071,.238),(.118,.197),(.23,.16),(.248,.165),
                   (.282,.165),(.315,.134),(.352,.134)],'iron',24)
    for h,r in [(.059,.24),(.258,.175),(.341,.147)]:
        p.turn(origin,[(h-.014,r-.012),(h,r),(h+.022,r),(h+.029,r-.012)],'brass')
    for j in range(6):
        a=j*pi/3
        p.rod((.21*cos(a),.073,.21*sin(a)),(.21*cos(a),.112,.21*sin(a)),.025,'bronze',count=6)
    p.finish()

    p=Part('assay_head',group)
    p.turn(origin,[(.32,.106),(.40,.105),(.44,.075),(.95,.075),(1.02,.105)],'bronze')
    for h in [.45,.49,.78,.85]:
        p.turn(origin,[(h,.08),(h+.01,.094),(h+.039,.094),(h+.047,.08)],'brass')
    # Dial in a stepped brass bezel. Zero is at the snapped end of the arm.
    c=V((0,1.07,.065))
    p.turn(c,[(-.174,.218),(-.16,.261),(-.126,.283),(.04,.283),(.05,.267)],'iron',48,FRONT)
    p.turn(c,[(.04,.275),(.058,.294),(.089,.294),(.11,.278),(.11,.247),(.083,.237)],'brass',48,FRONT)
    p.turn(c,[(.081,.236),(.089,.236)],'page',48,FRONT)
    for i in range(-12,13):
        a=i*pi/16
        d=V((sin(a),cos(a),0))
        p.rod(c+FRONT*.092+d*(.157 if i%4==0 else .19),c+FRONT*.092+d*.22,
              .008 if i%4==0 else .004,'rust' if i>7 else 'ink',count=6)
    p.panel([(-.053,1.007),(.012,1.086),(.135,1.192),(-.012,1.058)],
            .169,.012,'black')
    p.rod(c+FRONT*.09,c+FRONT*.137,.036,'bronze',count=16)
    # Parallel links, pinned elbows and an empty sampling jaw.
    for z in [-.09,.045]:
        p.rod((0,.66,z),(.35,.87,z),.039,'bronze')
        p.rod((.35,.87,z),(.575,.855,z),.031,'brass')
    for x,y in [(0,.66),(.35,.87),(.575,.855)]:
        p.rod((x,y,-.14),(x,y,.10),.069,'iron',count=16)
        p.rod((x,y,.10),(x,y,.129),.044,'brass',count=8)
    for s in [-1,1]:
        p.tube([(.575,.84,0),(.575+.085*s,.772,0),(.575+.096*s,.68,0),
                (.575+.055*s,.63,0)],.017,'bronze')
    p.tube([(0,.57,-.04),(-.19,.57,-.04),(-.29,.47,-.04),(-.30,.24,-.04),
            (-.23,.15,-.035),(-.12,.15,-.035)],.034,'bronze')
    p.finish()

    # The other socket has sheared off. A skewed graduated ampoule retains
    # a little dark reagent; two separated pipe stubs expose the break.
    p=Part('retort_cage',group)
    for h in [0,.56]:
        p.turn(origin,[(h,.12),(h+.017,.169),(h+.061,.169),(h+.08,.13)],'bronze')
        p.turn(origin,[(h+.02,.174),(h+.041,.174)],'brass')
    for i in range(4):
        a=i*pi/2+pi/4
        d=V((.15*cos(a),0,.15*sin(a)))
        p.rod(d+UP*.06,d+UP*.58,.016,'brass')
    p.turn(origin,[(.63,.115),(.685,.085),(.71,.043),(.78,.043)],'iron')
    p.tube([(0,.75,0),(0,.84,0),(-.04,.89,0),(-.13,.91,0),(-.22,.89,0),
            (-.32,.79,.04),(-.33,.69,.12)],.033,'bronze')
    p.rod((-.33,.72,.096),(-.33,.68,.128),.057,'brass')
    p.rod((-.33,.68,.128),(-.33,.676,.131),.036,'black')
    p.turn(origin,[(.073,.106),(.229,.106),(.238,.10)],'ink')
    for i in range(9):
        p.box((0,.115+.049*i,.133),(.092 if i%4==0 else .049,.008,.007),'brass')
    p.finish()
    p=Part('retort_glass',group)
    p.turn(origin,[(.064,.123),(.083,.13),(.55,.13),(.575,.123)],'glass',32)
    p.finish()
    p=Part('vent',group)
    p.tube([(0,.22,0),(0,.22,.32),(-.06,.24,.46),(-.20,.29,.55),(-.35,.38,.54),
            (-.41,.51,.47),(-.40,.56,.39)],.046,'bronze')
    p.rod((-.405,.53,.44),(-.4,.57,.38),.069,'brass')
    p.rod((-.4,.57,.38),(-.399,.574,.374),.044,'black')
    p.finish()


def relics():
    for i in range(3):
        p=Part('roots'+str(i),'05 Remains')
        def branch(start,drift,size,count):
            a=V(start)
            for j in range(count):
                b=a+V(drift)+V((rng.uniform(-.067,.067),0,rng.uniform(-.04,.04)))
                p.rod(a,b,size,'bark',size*.78,5 if size<.025 else 7)
                if j%3==1 and size>.017:
                    branch(b,(rng.uniform(-.13,.13),-.113,.02),size*.4,4)
                size*=.8
                a=b
        branch((0,0,0),(.034,-.175,.014),.067,10)
        p.finish()
    for i in range(3):
        p=Part('fern'+str(i),'05 Remains')
        for j in range(7):
            a=j*2.4
            axis=V((cos(a),0,sin(a)))
            side=axis.cross(UP)
            length=rng.uniform(.21,.43)
            start=V((0,0,0))
            stem=[start]
            for k in range(5):
                t=(k+1)*.2
                end=length*(axis*t+UP*(1.51*t-.98*t*t))
                stem.append(end)
                for s in [-1,1]:
                    base=start.lerp(end,.34)
                    tip=base+length*(side*s*(.26-.156*t)+axis*.14+UP*.048)
                    w=length*(.047-.022*t)
                    # Closed folded leaf with two pointed ends and a midrib.
                    mid=base.lerp(tip,.48)
                    p.add([base,mid+axis*w,mid+UP*.013,mid-axis*w,tip],
                          [(0,1,2),(0,2,3),(0,3,1),(4,2,1),(4,3,2),(4,1,3)],
                          'leaf' if j%2 else 'shade')
                start=end
            p.tube(stem,.004,'moss',4)
        p.finish()


def crest():
    """Extrude the approved A silhouette. Keep its missing quadrant and both flames."""
    source = Path(__file__).resolve().parents[2] / 'data/ember/standard_crest.tres'
    arrays = re.findall(r'PackedByteArray\("([^"]+)"\)', source.read_text())
    indices, vertices = (base64.b64decode(s) for s in arrays)
    boundary = set()
    for tri in struct.iter_unpack('<HHH', indices):
        for a, b in zip(tri, tri[1:]+tri[:1]):
            if (b,a) in boundary:
                boundary.remove((b,a))
            else:
                boundary.add((a,b))
    edges = dict(boundary)
    if len(edges) != len(boundary):
        raise ValueError('Crest outline must be closed')
    p = Part('crest','02 Ironwork',.004)
    while edges:
        start = index = min(edges)
        contour = []
        while True:
            contour.append(V(struct.unpack_from('<ff', vertices, index*12)))
            index = edges.pop(index)
            if index == start:
                break
        # Remove sub-pixel stair stepping before beveling the cast metal.
        while len(contour)>3:
            errors=[]
            for i,b in enumerate(contour):
                a,c=contour[i-1],contour[(i+1)%len(contour)]
                errors.append(abs((c-a).cross(b-a))/max((c-a).length,1e-9))
            if min(errors)>.0028:
                break
            contour.pop(errors.index(min(errors)))
        p.panel(contour,0,.058,'brass')
    p.finish()


def weathering():
    # Almost planar split rock faces, local Y along the strata.
    for i in range(4):
        p=Part('crag'+str(i),'05 Remains',.009)
        bearings=[j*tau/9+rng.uniform(-.15,.15) for j in range(9)]
        outline=[(cos(a)*rng.uniform(.39,.63),sin(a)*rng.uniform(.41,.61)) for a in bearings]
        rings=[]
        for y,k in [(-.5,.59),(-.33,1),(.19,.98),(.43,.79),(.5,.39)]:
            rings.append([(x*k+rng.uniform(-.05,.05),y+(.09*x),z*k+rng.uniform(-.04,.04))
                          for x,z in outline])
        p.loft(rings,'slate' if i%2 else 'flag')
        p.finish()
    for i in range(3):
        p=Part('ivy'+str(i),'05 Remains')
        c=V((0,0,0))
        stem=[c]
        for j in range(14):
            nxt=c+V((rng.uniform(-.064,.042),-.099,rng.uniform(-.014,.029)))
            stem.append(nxt)
            a=(-1)**j*rng.uniform(.35,1.14)
            stalk=V((sin(a),-cos(a),.37)).normalized()
            cross=V((cos(a),sin(a),0))
            size=rng.uniform(.078,.16)*(1-j*.035)
            outline=[c+(stalk*d+cross*w)*size for d,w in
                     [(0,0),(-.09,.34),(.21,.43),(.34,.61),(.51,.31),(1,0),
                      (.51,-.31),(.34,-.61),(.21,-.43),(-.09,-.34)]]
            mid=c+stalk*size*.32
            p.add(outline+[mid+FRONT*.002,mid-FRONT*.002],
                  [(k,(k+1)%10,side) for side in (10,11) for k in range(10)],
                  ['shade','leaf','moss'][(i+j)%3])
            c=nxt
        p.tube(stem,.006,'bark',4)
        p.finish()


def export(path):
    """Packed triangle stream for tools/bake_ember_lab.gd. Inspect all solids before writing."""
    deps=bpy.context.evaluated_depsgraph_get()
    meshes=sorted((o for o in bpy.context.scene.objects if o.type=='MESH'),key=lambda o:o.name)
    total=0
    counts={}
    with BytesIO() as f:
        f.write(struct.pack('<4sI',b'EL01',len(meshes)))
        for obj in meshes:
            evaluated=obj.evaluated_get(deps)
            mesh=evaluated.to_mesh()
            bm=bmesh.new()
            bm.from_mesh(mesh)
            if not all(e.is_manifold and e.is_contiguous for e in bm.edges) or bm.calc_volume(signed=True)<=0:
                raise ValueError(obj.name+' has open or reversed geometry')
            bm.free()
            mesh.calc_loop_triangles()
            name=obj.name.encode('ascii')
            f.write(struct.pack('<II',len(name),len(mesh.loop_triangles)))
            f.write(name)
            layer=mesh.uv_layers['MaterialMetres']
            for tri in mesh.loop_triangles:
                if tri.area<1e-12:
                    raise ValueError(f'{obj.name} degenerate face {tri.index}')
                mat=mesh.materials[tri.material_index]
                rgb=mat.diffuse_color[:3]
                finish=FINISH[mat.name][1]
                for i in reversed(tri.loops):
                    x,y,z=mesh.vertices[mesh.loops[i].vertex_index].co
                    nx,ny,nz=mesh.corner_normals[i].vector
                    u,v=layer.data[i].uv
                    f.write(struct.pack('<12f',x,z,-y,nx,nz,-ny,u,v,finish,*rgb))
            total+=len(mesh.loop_triangles)
            counts[obj.name]=len(mesh.loop_triangles)
            evaluated.to_mesh_clear()
        if counts.keys() != KIT_BUDGET.keys():
            raise ValueError(f'Update component budgets: {counts.keys() ^ KIT_BUDGET.keys()}')
        check_triangles(counts,KIT_BUDGET)
        path.write_bytes(f.getbuffer())
    print(f'EMBER_KIT {len(meshes)} modules, {total} triangles')


def build(draft):
    if draft.exists():
        raise FileExistsError(draft)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name,(hex_color,kind) in FINISH.items():
        mat=bpy.data.materials.new(name)
        mat.diffuse_color=[(int(hex_color[i:i+2],16)/255)**2.2 for i in (0,2,4)]+[.23 if kind==6 else 1]
        mat.roughness=.12 if kind==6 else .38 if kind in (2,3) else .78
        mat.metallic=.74 if kind in (2,3) else 0
    masonry()
    gate()
    joinery()
    instruments()
    culture_apparatus()
    relics()
    weathering()
    crest()
    for obj in bpy.context.scene.objects:
        m=obj.data
        uv=m.uv_layers.new(name='MaterialMetres')
        # Keep each face in metres. World-space weathering crosses UV seams.
        for face in m.polygons:
            n=face.normal
            u=(V((1,0,0)) if abs(n.x)<.88 else V((0,1,0)))
            v=n.cross(u).normalized()
            u=v.cross(n)
            for idx in face.loop_indices:
                q=m.vertices[m.loops[idx].vertex_index].co
                uv.data[idx].uv=(q.dot(u),q.dot(v))
        for edge in m.edges:
            edge.use_seam=True
    draft.parent.mkdir(parents=True,exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(draft),compress=True)


if __name__=='__main__':
    args=sys.argv[sys.argv.index('--')+1:]
    if len(args)==2:
        build(Path(args[0]).resolve())
    export(Path(args[-1]).resolve())
