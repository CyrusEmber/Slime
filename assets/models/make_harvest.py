"""Build the four harvest studies in an isolated Blender 5.x scene.

Rebuild production/models/harvest/model.blend from the repository root with
blender --factory-startup -b --python-exit-code 1 -P assets/models/make_harvest.py
Run build(label) through Blender MCP to keep the existing file open and write
a review library plus triangle counts under screenshots/harvest.
"""
import json
from math import pi, sin, cos, tau
from pathlib import Path
from random import Random
import bpy
import numpy as np
from mathutils import Vector as V

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / "screenshots" / "harvest"
Z = V((0, 0, 1))
X = V((1, 0, 0))
Y = V((0, 1, 0))


def radial(a):
    return X*cos(a) + Y*sin(a)


def tint(h):
    return V(tuple((i/255)**2.2 for i in bytes.fromhex(h)))


def blend(a, b, t):
    return a + t*(b-a)


def bez(p, q, r, t):
    return blend(blend(p, q, t), blend(q, r, t), t)


def surface(name, rough, scale, strength, stretch, glow=0):
    mat = bpy.data.materials.new("Harvest / " + name)
    mat.use_nodes = True
    tree = mat.node_tree
    shader = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
    shader.inputs["Roughness"].default_value = rough
    def node(kind, x, y):
        n = tree.nodes.new("ShaderNode" + kind)
        n.location = (x, y)
        return n
    link = tree.links.new
    paint = node("VertexColor", -620, 410)
    paint.layer_name = "Pigment"
    coord = node("TexCoord", -1190, 0)
    vec = node("VectorMath", -990, 0)
    vec.operation = "MULTIPLY"
    vec.inputs[1].default_value = (stretch, stretch, 1)
    link(coord.outputs["Object"], vec.inputs[0])
    noise = node("TexNoise", -770, 0)
    link(vec.outputs[0], noise.inputs[0])
    noise.inputs["Scale"].default_value = scale
    noise.inputs["Detail"].default_value = 4
    noise.inputs["Roughness"].default_value = .66
    ramp = node("MapRange", -540, 0)
    link(noise.outputs["Fac"], ramp.inputs[0])
    for i, v in enumerate((.24, .76, 1-strength, 1+strength), 1):
        ramp.inputs[i].default_value = v
    mix = node("MixRGB", -280, 350)
    mix.blend_type = "MULTIPLY"
    mix.inputs[0].default_value = 1
    link(paint.outputs[0], mix.inputs[1])
    link(ramp.outputs[0], mix.inputs[2])
    link(mix.outputs[0], shader.inputs["Base Color"])
    if glow:
        link(mix.outputs[0], shader.inputs["Emission Color"])
        shader.inputs["Emission Strength"].default_value = glow
    bump = node("Bump", -265, 0)
    bump.inputs["Distance"].default_value = .012
    bump.inputs["Strength"].default_value = strength*.48
    link(noise.outputs[0], bump.inputs["Height"])
    link(bump.outputs[0], shader.inputs["Normal"])
    return mat


class Brush:
    def __init__(self):
        self.points, self.faces, self.colors, self.slots = [], [], [], []

    def grid(self, rows, mat, wrap=False, feature=None):
        first = len(self.points)
        count = len(rows[0])
        for j, row in enumerate(rows):
            for i, (p, color) in enumerate(row):
                self.points.append(p)
                self.colors.append((*color, 1))
                if j and (i or wrap):
                    b = first + j*count + i
                    a = b-1 if i else b+count-1
                    self.faces.append((a-count, b-count, b, a))
                    self.slots.append(mat)

    def finish(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.points, [], self.faces)
        ids = list(dict.fromkeys(self.slots))
        for mid in ids:
            mesh.materials.append(materials[mid])
        mesh.polygons.foreach_set("material_index", np.array([ids.index(m) for m in self.slots], np.int32))
        mesh.polygons.foreach_set("use_smooth", np.ones(len(self.faces), bool))
        attr = mesh.color_attributes.new(name="Pigment", type='FLOAT_COLOR', domain='POINT')
        attr.data.foreach_set("color", np.asarray(self.colors, np.float32).ravel())
        mesh.update()
        assert not mesh.validate(verbose=True), name
        self.__init__()
        return mesh


def tube(path, sizes, color, mat='plant', n=7, flute=0, feature="tube"):
    rows = []
    u = X if abs((path[1]-path[0]).normalized().x) < .9 else Y
    for i, p in enumerate(path):
        d = (path[min(i+1, len(path)-1)]-path[max(i-1, 0)]).normalized()
        v = d.cross(u).normalized()
        u = v.cross(d)
        c = color[i] if isinstance(color, list) else color
        row = []
        for k in range(n):
            a = tau*k/n
            f = flute*sin(5*a + i*.36)
            row.append((p+(u*cos(a)+v*sin(a))*sizes[i]*(1+f), c*(1+2*f)))
        rows.append(row)
    brush.grid(rows, mat, True, feature)


def drop(a, b, w, c, mat='plant', n=7, m=6, thin=1, sharp=.15):
    d = (b-a).normalized()
    u = d.orthogonal().normalized()
    v = d.cross(u)
    rows = []
    for i in range(m+1):
        t = .001+.998*i/m
        r = w*sin(pi*t)**.68*(1+sharp*(1-2*t))
        p = blend(a, b, t)
        rows.append([(p+r*(u*cos(tau*k/n)+thin*v*sin(tau*k/n)), c*(.61+.58*t)) for k in range(n)])
    brush.grid(rows, mat, True, "drop")


def leaf(p, d, length, width, rise, bend, c, kind='chia', roll=0):
    # A folded lamina with a raised midrib and a scalloped edge.
    side = Z.cross(d)*cos(roll) + Z*sin(roll)
    lobed = kind == 'berry'
    simple = kind == 'small'
    m = 8 if simple else 32
    def at(t, s):
        r = sin(pi*t)**(.68 if simple else .55)
        w = r*(1.19-.59*t)
        if lobed:
            w *= 1-.39*sin(3*pi*t)**8
        if not simple:
            w *= 1-.158*((t*8)%1)**1.7
        h = t*rise+4*t*(1-t)*bend
        h += width*r*(.20*abs(s)-.38*s*s+.057*cos(tau*5*(t-.22*abs(s))))
        return p+d*(length*t + width*.26*w*s*s)+side*(s*width*w)+Z*h
    rows, rib = [], []
    for j in range(m+1):
        t = .002+.996*j/m
        rib.append(at(t, 0)+Z*.002)
        row = []
        for s in ([-1,0,1] if simple else [-1,-.72,-.34,-.08,0,.08,.34,.72,1]):
            k = .61+.57*t+.16*s*s+.17*cos(5*tau*(t-.22*abs(s)))
            row.append((at(t,s), c*k))
        rows.append(row)
    brush.grid(rows[::-1], 'plant', feature=kind)
    if not simple:
        tube(rib[::2], [width*(.038-.033*i/(m//2)) for i in range(m//2+1)],
             c*1.65+tint('484008'), n=4, feature="vein")
        if kind == 'chia':
            for v in range(1,6):
                start = v*.139
                for sign in (-1,1):
                    path = [at(start+.192*(i/6)**1.36,sign*.93*i/6)+Z*.0017 for i in range(7)]
                    tube(path, [.0041-.00059*i for i in range(7)], c*1.44+tint('342a00'),
                         n=4, feature="vein")


def place(name, mesh, origin, size=1, tilt=0, spin=0):
    o = bpy.data.objects.new(name, mesh)
    group.objects.link(o)
    o.parent = root
    o.location = origin
    o.scale = (size,)*3
    o.rotation_euler = (0, tilt, spin)
    return o


def finish(label):
    place(label, brush.finish(label), V())


def sunberry():
    rows = []
    for j in range(25):
        t = .002+.996*j/24
        r = .15*sin(pi*t)**.91
        row = []
        for k in range(64):
            a = tau*k/64
            rib = (.5+.5*cos(8*a))**5
            color = blend(tint('ff7001'), tint('ffaf08'), t**4+.22*abs(sin(tau*t)))
            p = radial(a)*r*(1-.083*rib)+Z*(-.161*cos(pi*t))
            row.append((p, color*(1+.99*rib)))
        rows.append(row)
    brush.grid(rows, 'fruit', True)
    for i in range(6):
        leaf(Z*.168, radial(i*tau/6), .144, .042, -.076, .017, tint('89a027'), 'small')
    for i in range(8):
        path = [radial(i*tau/8)*(.139*sin(pi*j/24)**.91)-Z*(.161*cos(pi*j/24)) for j in range(1,24)]
        tube(path,[.0022]*23,tint('ffc125'),'fruit',4)
    for i in range(4):
        drop(-Z*.145,-Z*.2+radial(i*pi/2)*.017,.011,tint('854321'))
    return brush.finish("item_berry")


def bush(detail=None):
    fruit = detail.sunberry() if detail else sunberry()
    branch = detail.stem if detail else tube
    foliage = detail.leaf if detail else leaf
    wood = tint('795034')
    # Each fruiting branch grows from a fork via a shoulder to its crown.
    limbs = [
        ((-.23,0,.23),(-.84,.12,.43),(-1.24,.09,.98)),
        ((-.16,.02,.27),(-.61,.06,.97),(-.88,.10,1.51)),
        ((.15,.02,.52),(-.12,.07,1.06),(-.06,.12,1.78)),
        ((.12,.00,.53),(.59,.1,1.02),(.72,.05,1.52)),
        ((.1,.05,.25),(.93,.12,.52),(1.31,.11,1.10)),
        ((0,.06,.27),(-.31,.54,.77),(-.54,.63,1.41)),
        ((.1,.02,.37),(.53,.48,.61),(.96,.57,1.12))]
    paths = []
    for i, (start, mid, end) in enumerate(limbs):
        a,b,c = map(V, (start, mid, end))
        for q in (a,b,c):
            q.x *= .866
        path = [V((0,0,-.04)), a*.45+X*(.062*(-1)**i), a, blend(a,b,.45)+Z*.033,b,blend(b,c,.46)-X*.045,c]
        branch(path,[.104,.086,.066,.048,.037,.021,.006],wood,'bark',16,.11)
        paths.append(path)
        for j in range(3,7):
            for k in range(2):
                angle = rng.uniform(-.6,.6)+k*pi
                direction = radial(angle)
                pt = path[j]+direction*rng.uniform(.068,.168)+Z*rng.uniform(.067,.174)
                branch([path[j],pt],[.015,.006],wood,'bark')
                for h in (-1.5,-.5,.5,1.5):
                    col = tint(rng.choice(['628322','799820','52762c','829728']))*(.72+.07*(j-3))
                    foliage(pt,radial(angle+h*.99),rng.uniform(.298,.411),rng.uniform(.137,.195),
                         .11*(j-5)+rng.uniform(-.206,.085),.084,col,'berry',rng.uniform(-.74,.74))
    finish("Sunberry • boughs and leaves")
    for i, (limb, joint, scale) in enumerate([(1,5,.94),(1,4,.99),(2,4,1.05),(2,6,.95),(3,5,1.06),(4,4,.97),(4,6,1.0)]):
        a = paths[limb][joint]
        b = a+V((.23*(i-3)/3-.049*(-1)**i,-.52+.061*sin(1.7*i),.113+.074*cos(i*1.42)))
        tip = b-Z*.107
        branch([bez(a,2*b-blend(a,tip,.5),tip,t/8) for t in range(9)],
             [.019-.0013*t for t in range(9)],tint('76622a'))
        for k in range(3):
            foliage(bez(a,2*b-blend(a,tip,.5),tip,.25),radial(k*tau/3+i),.214,.095,-.052,.065,tint('759229'),'small')
        place("Sunberry %02d"%(i+1),fruit,tip-Z*(.156*scale),scale,rng.uniform(-.15,.15),rng.random()*pi)
    finish("Sunberry • pedicels")


def blade(p, d, reach, h, sag, w, c):
    side = Z.cross(d)
    rows = []
    for i in range(17):
        t = i/16
        q = p + d*reach*t**1.45 + Z*(h*t - sag*t**2.65)
        rad = w*(.03+sin(pi*(.17+.83*t))**.7)
        roll = 1.3*sin(t*3+d.x)
        across = side*cos(roll)+Z*sin(roll)
        rows.append([(q+rad*(s*across+.25*Z*abs(s)), c*(.47+.84*t+.25*(s==0))) for s in [1,.16,0,-.16,-1]])
    brush.grid(rows, 'plant', feature="blade")


def wheat(detail=None):
    stalk = detail.stem if detail else tube
    grass = detail.blade if detail else blade
    straw, corn = tint('ca8421'), tint('ffad1d')
    # Basal spread, shoulder height and ear curvature in the radial plane.
    for i,(x,y,h,extend,lift,sag) in enumerate([
            (-.25,.16,1.62,.78,.83,.76),(.06,.21,1.43,.65,.86,.26),
            (.43,.31,1.36,.77,.79,.94),(-.38,-.1,1.34,.76,.57,.79),
            (.24,-.06,1.06,.85,.74,.91),(-.34,-.32,.94,.57,.61,.78),
            (.04,-.36,1.02,.34,.56,.11),(.42,-.28,.83,.57,.48,.24),
            (-.02,.48,1.19,.27,.64,.22),(-.23,-.49,.67,.24,.56,.51)]):
        d = V((x,y*.54,0)).normalized()
        side = Z.cross(d)
        a = V((x*.54,y*.57,-.018))
        b = V((x,y,h))
        stalk([bez(a,a+Z*h*.76,b,t/9) for t in range(10)],
             [.022-j*.00088 for j in range(10)], [blend(tint('948126'),straw,j/9) for j in range(10)])
        def curve(t):
            return b+d*(.54*t+.46*t*t)*extend+Z*(lift*t-sag*t*t)
        if detail:
            detail.ear(curve, corn)
        else:
            tube([curve(j/14) for j in range(15)], [.016]*14+[.001],straw)
        for j in range(10):
            for k in range(3):
                t = (j+k*.24)*.095
                aim = (curve(t+.02)-curve(t)).normalized()
                out = side*cos(tau*k/3+.24)+aim.cross(side)*sin(tau*k/3+.24)
                end = curve(t)+aim*.125+out*(.077-.044*t)
                color = corn*rng.uniform(.71,1.16)
                hair = aim*rng.uniform(.14,.24) + out*.099
                if detail:
                    detail.grain(curve(t)-aim*.018, end, .035*(1-.29*t*t), color, hair, k)
                    continue
                drop(curve(t)-aim*.018,end,.035*(1-.29*t*t),color,'grain',9,8,.85)
                tube([bez(end-aim*.019,end+hair*.56+Z*.058,end+hair-Z*.052,u/6) for u in range(7)],
                     [.0047-.00073*u for u in range(7)],tint('ffbf37'), 'grain',4)
    finish("Wheat • golden ears")
    for i in range(33):
        d = radial(i*2.4)
        grass(d*(.16+.093*sin(i)),d,.15+.19*(1+cos(i*1.8)),1.69+.5*sin(i*2.11),
              .73+.37*cos(i*.93),.031,tint('c19222'))
    for i in range(61):
        d = radial(i*2.4)
        reach = rng.uniform(.18,.91)
        h = (1.57-reach)*rng.uniform(.96,1.77)
        grass(d*rng.uniform(.02,.38), d, reach, h, h*rng.uniform(.39,.93),
              rng.uniform(.026,.054),tint(rng.choice(['af9d20','898722','cb8a1c','7b8128','cf9c27'])))
    finish("Wheat • flag leaves")


def chia(detail=None):
    stalk = detail.stem if detail else tube
    foliage = detail.leaf if detail else leaf
    shoots = [(-.68,-.07,1.54,.73),(.04,-.15,1.86,.81),(.60,-.23,1.47,.74),
              (.35,.28,1.97,.52),(.52,.3,1.68,.5),(1.02,.14,1.15,.49),
              (-.36,.34,1.73,0),(-.96,.24,1.12,0),(-.28,-.52,.91,0),(.21,-.4,1.18,0)]
    for i,(x,y,h,spike) in enumerate(shoots):
        a = V((x*.27,y*.37,-.03))
        b = V((x,y,h))
        def stem(t):
            return bez(a,blend(a,b,.53)+Z*.12,b,t)
        stalk([stem(j/8) for j in range(9)], [.026-.0016*j for j in range(9)],tint('86903b'))
        for j in range(4):
            p = stem(.24+.218*j)
            angle = (j*pi/2 + i*2.4)
            for k in range(2):
                d = radial(angle+k*pi)
                q = p+d*.14+Z*.09
                stalk([p,q],[.013,.008],tint('77942d'))
                l = rng.uniform(.53,.724)*(1-.27*(j==3))
                c = tint(rng.choice(['799528','608629','668d30','86a533']))*(.62+.12*j)
                foliage(q,d,l,.429*l,rng.uniform(-.365,-.025)+j*.052,.147,c,'chia',rng.uniform(-.58,.58))
        if not spike:
            for k in range(3):
                foliage(b,radial(i+k*tau/3),.21,.076,.099,.063,tint('89a42e'),'small')
            continue
        dry = i>=3
        axis = V((x*.32,y*.39,1)).normalized()
        if detail:
            detail.spike(b, axis, spike, dry)
            finish(("Chia • seed spike " if dry else "Chia • bloom ")+str(i+1))
            continue
        drop(b+axis*(spike-.079),b+axis*(spike+.013),.022,
             tint('c98932' if dry else 'bd91ff'))
        tube([b,b+axis*(spike-.021)],[.021,.009],tint('91631e' if dry else '6c7e2c'))
        for j in range(11 if dry else 9):
            t = j/(11 if dry else 9)
            f = (1-.61*t**2)*(.78 if dry else 1)
            center = b+axis*(t*spike)
            for k in range(5):
                d = radial(tau*k/5+j*2.4)
                tip = center+(d*.081+axis*(.083 if dry else .056))*f
                color = tint('c78032' if dry else '72549f')
                drop(center,tip,.029*f,color,'plant',6,5)
                if dry or t>.8:
                    drop(tip-d*.018,tip+d*.021+Z*.045,.014*f,tint('dda64c' if dry else 'be8be6'))
                    continue
                drop(tip-d*.04,tip+d*.028,.022*f,tint('59268d'))
                for m in range(5):
                    theta = tau*m/5
                    out = Z*cos(theta)+Z.cross(d)*sin(theta)
                    c = tint(['bf90ff','a574f3','8342cc','ac6bed','cea6ff'][m])
                    drop(tip, tip+(out*.057+d*.058)*f,.024*f,c,'plant',6,5,.78)
                drop(tip+d*.021,tip+d*.062,.011*f,tint('ffdf98'))
        finish(("Chia • seed spike " if dry else "Chia • bloom ")+str(i+1))
    finish("Chia • basal leaves")


def bolete(detail=None):
    # A continuous revolved profile from foot to crown.
    profile = [
        (.025,.01,'835b33'),(.31,.023,'966430'),(.414,.12,'bd894c'),(.467,.29,'dfb278'),
        (.469,.5,'f7dab0'),(.427,.77,'ffe4be'),(.342,1.03,'f4d2a2'),(.296,1.24,'dab180'),
        (.319,1.35,'c09554'),(.53,1.342,'d8a160'),(.72,1.333,'f6c582'),
        (.834,1.31,'fcdc9f'),(.88,1.347,'ffd180'),(.89,1.41,'d3771c'),
        (.858,1.56,'ba5319'),(.78,1.723,'a44112'),(.646,1.86,'86300f'),
        (.45,1.972,'74290c'),(.231,2.022,'672610'),(.10,2.037,'5e230e'),(.004,2.04,'56210c')]
    rows = []
    for j,(r,h,hue) in enumerate(profile):
        row = []
        for k in range(192):
            a = tau*k/192
            rib = cos(48*a) if 8<=j<=11 else 0
            wave = .018*sin(5*a+h)+.009*sin(11*a-h)+.004*sin(23*a)
            p = radial(a)*r*(1+wave)+X*(.046*h*h-.038*h)
            p.z = h+r*min(1,r*1.78)*(wave+.021*rib+.036*sin(3*a+.3)-.144*cos(a)-.355*sin(a)*min(1,h**4)*min(1,r*1.6))*min(1,h*2)
            c = tint(hue)*(1+.26*rib+wave*4+.11*sin(a*37+h*8))
            row.append((p,c))
        rows.append(row)
    if detail:
        return detail.mushroom(rows)
    brush.grid(rows[:9], 'stem', True)
    brush.grid(rows[8:12], 'gill', True)
    brush.grid(rows[11:], 'cap', True)
    return brush.finish("item_mushroom")


def fungi(detail=None):
    shroom = bolete(detail)
    for i,(x,y,scale,tilt,spin) in enumerate([(.006,.21,1,.012,0),(-.745,-.41,.65,-.16,.74),(.55,-.66,.44,.06,-.34)]):
        place("Bolete %02d"%(i+1),shroom,V((x,y,.013)),scale,tilt,spin)


def habitat(index):
    wide = index == 3
    radius = [1.11,.85,.93,1.27][index]
    rows = []
    for j in range(10):
        r = .001+.999*j/9
        row = []
        for k in range(72):
            d = radial(k*tau/72)
            d.y *= .78
            h = (1-r**1.4)*(.203 if wide else .087)
            p = d*(r*radius*(1+.08*sin(5*k*tau/72)+rng.uniform(-.053,.053)))
            p.z = h*rng.uniform(.76,1.24)-.009
            row.append((p,tint('72452c')*rng.uniform(.62,1.44)))
        rows.append(row)
    brush.grid(rows[::-1], 'soil', True)
    for j in range(106):
        d = radial(j*2.4)
        d.y *= .78
        r = rng.uniform(.62,1.17)
        size = rng.uniform(.012,.038)*(2.39 if j%13==1 else 1)
        p = d*(radius*r)
        p.z = max(0,(1-r**1.4)*(.18 if wide else .065))
        drop(p-Z*.68*size,p+Z*size,size*1.26,tint(rng.choice(['987152','be946a','916547','684332'])),'soil',7,4,.83)
    for j in range(38 if wide else 15):
        d = radial(j*2.4)
        d.y *= .75
        p = d*radius*rng.uniform(.6,.99)
        p.z = rng.uniform(.013,.06)
        for k in range(6):
            leaf(p,radial(k*2.4),rng.uniform(.054,.155),.036,rng.uniform(.014,.152),.04,
                 tint(rng.choice(['7b9224','a3a831','5d761e'])),'small')
    # Moss cushions and a spreading mycelial network around the stipes.
    for j in range(23 if wide else 7):
        d = radial(j*2.4)
        d.y *= .78
        r = rng.uniform(.59,.95)
        p = d*radius*r+Z*((1-r**1.4)*(.201 if wide else .082)-.015)
        w = rng.uniform(.081,.158)
        drop(p-Z*.058,p+Z*w*.65,w,tint('637421'),'soil',10,6)
        for k in range(29):
            axis = radial(k*2.4)
            u = rng.uniform(.14,1)
            q = p+axis*(w*u)
            top = q+Z*(w*(1-u*u)**.5*rng.uniform(.65,.98))
            drop(q-Z*.015,top+axis*.027,.016,tint(rng.choice(['94a820','b1bf26','748a23'])),'plant',4,3)
    if wide:
        for j in range(14):
            angle = tau*j/14
            def strand(t, drift):
                q = radial(angle+.055*sin(t*16)+drift)
                q.y *= .78
                q *= radius*t
                q.z = .201*(1-t**1.4)+.009*sin(t*33)
                return q
            thread = tint('efd2a5')
            tube([strand(.25+.04*i,0) for i in range(20)],[.016-.0008*i for i in range(20)],thread,n=5)
            for t in (.47,.58,.73,.82):
                sign = rng.choice([-1,1])
                tube([strand(t+.022*i,sign*.017*i) for i in range(8)],[.006-.00077*i for i in range(8)],thread,n=4)
    finish("Forest floor • "+group.name)


def studio(scene):
    rig = bpy.data.collections.new("Harvest • lighting")
    scene.collection.children.link(rig)
    def add(name, data, position):
        obj = bpy.data.objects.new(name, data)
        rig.objects.link(obj)
        obj.location = position
        return obj
    world = scene.world = bpy.data.worlds.new("Harvest • daylight")
    world.use_nodes = True
    sky = next(n for n in world.node_tree.nodes if n.type == 'BACKGROUND')
    sky.inputs[0].default_value = (.55,.71,1,1)
    sky.inputs[1].default_value = .63
    for name, direction, power, angle, color in [
            ("Honey",(-1,.32,-.89),4.7,.19,(1,.75,.48)),
            ("Edge",(-.64,-.77,-.54),7.55,.163,(1,.74,.39)),
            ("Sky",(.55,.67,-.94),1.04,.46,(.7,.81,1))]:
        light = bpy.data.lights.new("Harvest • "+name, 'SUN')
        light.energy, light.angle, light.color = power, angle, color
        o = add(light.name,light,(0,0,5))
        o.rotation_euler = V(direction).to_track_quat('-Z','Y').to_euler()
    floor = bpy.data.meshes.new("Harvest • parchment")
    floor.from_pydata([(-80,-80,0),(80,-80,0),(80,80,0),(-80,80,0)],[],[(0,1,2,3)])
    mat = bpy.data.materials.new("Harvest / Sand")
    mat.use_nodes = True
    bs = next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
    bs.inputs["Base Color"].default_value = (.69,.51,.388,1)
    floor.materials.append(mat)
    add(floor.name,floor,(0,0,-.004))
    camera = bpy.data.cameras.new("Harvest • plate")
    camera.type = 'ORTHO'
    camera.ortho_scale = 6.94
    cam = scene.camera = add(camera.name,camera,(0,-30,(30+9.65)*sin(.19)/cos(.19)))
    cam.rotation_euler = (pi/2-.19,0,0)
    render = scene.render
    try:
        render.engine = 'CYCLES'
    except TypeError as error:
        raise RuntimeError(str(error))
    scene.cycles.samples = 24
    scene.cycles.max_bounces = 4
    scene.cycles.use_denoising = True
    render.resolution_x, render.resolution_y = 1600,1440
    render.resolution_percentage = 100
    scene.view_settings.look = 'AgX - Punchy'
    scene.view_settings.exposure = -.41
    return rig


def palette():
    return {k:surface(k,*vals) for k,vals in {
        "plant":(.51,59,.35,1,.057), "bark":(.74,9,.62,4),
        "fruit":(.218,52,.177,1,.19), "grain":(.345,38,.24,2,.073),
        "cap":(.406,8,.68,3.2), "gill":(.61,38,.22,1), "stem":(.6,11,.63,6),
        "soil":(.76,17,.68,1)}.items()}


def build(label):
    global brush, rng, materials, group, root
    OUT.mkdir(parents=True, exist_ok=True)
    scene = bpy.data.scenes.new("Harvest • "+label)
    materials = palette()
    brush = Brush()
    stats = {}
    for i,(name,builder) in enumerate(zip(['plant_berry_bush','plant_wheat','plant_chia','plant_fungi'],[bush,wheat,chia,fungi])):
        group = bpy.data.collections.new(name)
        scene.collection.children.link(group)
        root = bpy.data.objects.new(name,None)
        root.empty_display_size = .18
        group.objects.link(root)
        root.location = (-1.69 if i%2==0 else 1.69,12.92 if i<2 else -3.2,0)
        rng = Random(1849+i)
        builder()
        rng = Random(22+i)
        habitat(i)
        scene.view_layers[0].update()
        meshes = [o for o in group.objects if o.data]
        pts = np.array([o.matrix_local@V(corner) for o in meshes for corner in o.bound_box])
        stats[name] = dict(triangles=sum(len(o.data.loop_triangles) for o in meshes),
                           dimensions=(pts.max(axis=0)-pts.min(axis=0)).astype(float).round(3).tolist())
    studio(scene)
    (OUT/(label+".json")).write_text(json.dumps(stats,indent=2))
    bpy.data.libraries.write(str(OUT/(label+".blend")), {scene}, compress=True)
    print(stats)
    return scene


def prepare(scene):
    """Set ground-contact origins for collection instances and frame the sheet."""
    scene.name = 'Harvest • Botanical studies'
    for coll in scene.collection.children:
        if coll.name.startswith('plant_'):
            anchor = coll.objects[coll.name]
            coll.instance_offset = anchor.location.copy()
            coll.asset_mark()
            coll.asset_data.description = "Harvest study, rooted at soil level"
        else:
            for obj in coll.objects:
                obj.hide_set(True, view_layer=scene.view_layers[0])
    for obj in scene.objects:
        if obj.type == 'MESH' and 'Pigment' in obj.data.color_attributes:
            obj.data.color_attributes.active_color = obj.data.color_attributes['Pigment']
    for area in bpy.context.screen.areas:
        if area.type == 'VIEW_3D':
            view = area.spaces.active
            view.camera = scene.camera
            view.region_3d.view_perspective = 'CAMERA'
            view.region_3d.view_camera_zoom = 1
            view.overlay.show_overlays = False
            view.shading.color_type = 'VERTEX'
            view.shading.show_cavity = True
    scene.render.filepath = '//harvest_'
    scene.render.use_file_extension = True


def package():
    """Open the generated library in background Blender and save a standalone file."""
    assert bpy.app.background and len(bpy.data.scenes) == 1
    assert Path(bpy.data.filepath).resolve() == OUT / 'harvest.blend'
    prepare(bpy.context.scene)
    target = HERE.parents[1] / "production/models/harvest/model.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(target), compress=True)


if __name__ == "__main__":
    build("harvest")
    if bpy.app.background:
        bpy.ops.wm.open_mainfile(filepath=str(OUT / "harvest.blend"))
        package()
