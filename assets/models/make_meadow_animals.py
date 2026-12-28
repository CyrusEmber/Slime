"""Build the editable meadow library and export local-space parts for bake_meadow_animals.gd."""
import json
import sys
from math import cos, pi, sin, sqrt, tau
from pathlib import Path
from random import Random

import bpy
from mathutils import Vector as V

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE))
import make_harvest as h
from make_harvest_lods import godot, pack, strip

CREAM, HONEY, RUST, COPPER, SOOT, INK, PINK = map(h.tint, (
    "fff4da", "e3ae76", "ad5231", "e77b39", "533b38", "302d36", "ebae92"))
X, Z = h.X, h.Z


def p(x, forward, up):
    return V((x, -forward, up))


def loft(profile, paint, sides=28, steps=3, upright=False):
    """Catmull-Rom along the spine. Keep cross sections vertical on bent profiles."""
    rows = []
    for i in range((len(profile)-1)*steps+1):
        k = min(i//steps, len(profile)-2)
        u = i/steps-k
        a, b, c, d = [profile[min(max(k+j, 0), len(profile)-1)] for j in (-1, 0, 1, 2)]
        x, f, z, w, r = [.5*(2*B+(C-A)*u+(2*A-5*B+4*C-D)*u*u
                         +(3*B-A-3*C+D)*u**3) for A,B,C,D in zip(a,b,c,d)]
        row = []
        for j in range(sides if 0 < i < (len(profile)-1)*steps else 1):
            angle = tau*j/sides
            s, t = cos(angle), sin(angle)
            point = p(x+w*s, f-r*t, z) if upright else p(x+w*s, f, z+r*t)
            color = paint(k+u, s, t) if callable(paint) else paint
            row.append((point, color))
        rows.append(row)
    strip(rows, "fur", True)


def oval(center, radii, color, n=20, tilt=0.0, yaw=0.0):
    x, f, z = center
    w, depth, height = radii
    rows = []
    for i in range(n//2+1):
        b = pi*(2*i/n-.5)
        ring = []
        for j in range(n if 0 < i < n//2 else 1):
            a = tau*j/n
            dx, dz = cos(a)*cos(b)*w, sin(b)*height
            lateral, normal = dx*cos(tilt)-dz*sin(tilt), -sin(a)*cos(b)*depth
            ring.append((p(x+lateral*cos(yaw)+normal*sin(yaw), f+normal*cos(yaw)-lateral*sin(yaw),
                           z+dx*sin(tilt)+dz*cos(tilt)), color*(.94+.06*sin(b))))
        rows.append(ring)
    strip(rows, "fur", True)


def tuft(start, end, width, colors, n=9):
    axis = (end-start).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    rows = []
    for t, radius, col in zip((0, .22, .66, .81, 1), (0, 1, .74, .51, 0), colors):
        center = start.lerp(end, t)
        rows.append([(center+width*radius*(u*cos(tau*j/n)+v*sin(tau*j/n)), col)
                     for j in range(n if radius else 1)])
    strip(rows, "fur", True)


def face(x, f, z, size):
    for side in (-1, 1):
        oval((side*x, f, z), (size, .78*size, 1.17*size), INK, yaw=side*.52)
        oval((side*(x+.33*size)-.21*size, f+.63*size, z+.4*size), (size*.25,)*3, CREAM, 12)


def fox(shape, finish):
    def coat(t, a, b):
        if b < -.67+.095*cos(t*2.2) or (t > 5 and b < .48):
            return CREAM
        return COPPER*(.79+.17*b+.06*sin(t*3+a))
    loft([(0,-.44,.45,0,0), (0,-.385,.444,.116,.138), (0,-.275,.441,.171,.196),
          (0,-.09,.454,.145,.161), (0,.115,.445,.166,.196), (0,.265,.476,.179,.215),
          (0,.362,.511,.137,.186), (0,.414,.54,0,0)], coat, 44, 5)
    for s in (-1, 1):
        for j in range(0 if s == 1 else 1, 5):
            tuft(p(s*(.028*j),.345,.568), p(s*(.033*j),.359-j*.008,.263+j*.023),
                 .052, (HONEY, CREAM, CREAM, CREAM, HONEY))
    finish("body")
    loft([(0,.189,.666,0,0), (0,.258,.666,.161,.153), (0,.375,.666,.224,.202),
          (0,.474,.657,.219,.186), (0,.548,.639,.169,.144),
          (0,.605,.608,.103,.088), (0,.676,.602,.062,.05), (0,.708,.6,0,0)],
         lambda t,a,b: CREAM if b < -.31+.22*abs(a)-.21*cos(3*a) or t > 5.25 and b < .1
         else COPPER*(.99-.13*abs(a)), 52, 6)
    for s in (-1, 1):
        # Dark rim and a recessed peach inner ear.
        ear = shape["ear"]
        for inner in (False, True):
            profile = []
            for t,w in [(0,0),(.17,.104),(.43,.085),(.77,.046),(1,0)]:
                height = .215+.605*t if inner else t
                inset = .066-.043*t if inner else 0
                profile.append((s*(.116+.086*height), .369-.059*height+inset, .71+height*.32*ear,
                                w*(.58 if inner else 1), w*(.175 if inner else .68)))
            loft(profile, PINK if inner else lambda t,a,b: INK if t>2.78 else RUST if b>0 else COPPER,
                 24, 4, True)
        for i in range(3):
            tuft(p(s*.118,.442,.655-i*.026), p(s*(.287-i*.023),.333,.635-i*.057),
                 .066, (HONEY,CREAM,CREAM,CREAM,HONEY))
        oval((s*.119,.532,.733),(.042,.014,.014), HONEY, 20, -.18*s, .55*s)
        oval((s*.048,.642,.582),(.057,.055,.036), CREAM)
        for j in range(3):
            oval((s*(.05+.014*j),.695-.008*j,.588-.008*(j%2)),(.0037,)*3, SOOT, 10)
    face(.113,.564,.67,.035)
    oval((0,.697,.617),(.044,.031,.03), INK)
    oval((-.012,.721,.63),(.014,.005,.005), HONEY, 12)
    finish("head", p(0,.284,.563))
    length = shape["tail"]
    loft([(0,-.36-length*f,z,r,r*1.11) for f,z,r in [
        (.82,.342,0),(.70,.304,.085),(.55,.246,.138),(.376,.24,.151),
        (.235,.309,.131),(.127,.41,.097),(.042,.464,.066),(-.065,.475,0)]],
        lambda t,a,b: CREAM if t < 1.68+.18*sin(7*a) else COPPER*(.87+.13*b), 40, 5)
    finish("tail", p(0,-.344,.475))
    for s in (-1, 1):
        for rear in (True, False):
            z = -.268 if rear else .235
            x = s*.11
            loft([(x,z+f,y,w,d) for y,f,w,d in [
                (.009,.012,0,0), (.054,.006,.043,.05), (.132,-.024,.037,.041),
                (.215,-.047 if rear else -.01,.047,.049), (.31,.023 if rear else -.02,.069,.082),
                (.422,.0,.089,.13 if rear else .083), (.537,0,0,0)]],
                lambda t,a,b: SOOT if t < 3.07+.19*b else RUST if t<3.65 else COPPER, 24, 4, True)
            oval((x,z+.028,.047), (.057,.082,.047), SOOT)
            for j in (-1,0,1):
                oval((x+.027*j,z+.09,.032),(.021,.029,.026), INK, 12)
            finish(("back" if rear else "front")+("_l" if s<0 else "_r"), p(x,z,.412))


def hedgehog(shape, finish):
    oval((0,-.035,.196), (.202,.269,.167), HONEY, 36)
    finish("body")
    oval((0,-.054,.235), (.231,.291,.193), SOOT, 40)
    rng = Random(shape["quills"])
    count = shape["quills"]
    for i in range(count):
        # Golden-angle distribution across the mantle, swept towards the rump.
        up = -.45+1.45*(i+.5)/count
        a = i*pi*(3-sqrt(5))
        x, f = sqrt(1-up*up)*cos(a), sqrt(1-up*up)*sin(a)
        if f>.64 and up<.48:
            continue
        base = p(.217*x,-.054+.277*f,.235+.18*up)
        axis = p(x*.74, f*.69-.53, up+.08).normalized()
        light = rng.uniform(.70,1.1)
        tuft(base, base+axis*rng.uniform(.063,.101), rng.uniform(.013,.021),
             (INK, SOOT*light, HONEY*light, SOOT, CREAM*light), 8)
    finish("mantle", p(0,-.054,.175))
    loft([(0,.04,.2,0,0),(0,.134,.214,.138,.118),(0,.215,.207,.154,.139),
          (0,.299,.183,.11,.099),(0,.37,.152,.069,.055),(0,.426,.15,0,0)],
         lambda t,a,b: CREAM if b<-.38 or t>3.45 else HONEY, 40, 5)
    for s in (-1,1):
        oval((s*.133,.205,.307), (.056,.038,.067), SOOT, 24, -.47*s)
        oval((s*.136,.227,.311), (.039,.024,.049), PINK, 20, -.47*s)
        oval((s*.083,.294,.222), (.053,.017,.053), HONEY*.58, yaw=s*.69)
        oval((s*.085,.311,.178), (.03,.011,.015), PINK, yaw=s*.69)
    face(.081,.309,.226,.029)
    oval((0,.413,.166),(.034,.026,.027),INK)
    oval((-.009,.434,.176),(.009,.005,.005),CREAM,12)
    finish("head", p(0,.107,.2))
    for s in (-1,1):
        for rear in (True,False):
            x, f = .115*s, -.155 if rear else .123
            oval((x,f,.087),(.046,.053,.079), SOOT)
            oval((x,f+.02,.032),(.048,.064,.032), RUST)
            for j in (-1,0,1):
                oval((x+j*.021,f+.065,.026),(.014,.022,.016),HONEY,12)
            finish(("back" if rear else "front")+("_l" if s<0 else "_r"), p(x,f,.137))


# Narrow curved pinnae share a hollow front and a continuous contrasting rim.
def pinna(base, tip, width, coat, lining, point=0.0):
    axis = (tip-base).normalized()
    side = p(axis.z, 0, -axis.x).normalized()
    back = axis.cross(side)
    rows = []
    for i in range(33):
        t = i / 32
        radius = width * sin(pi*t)**(.56+point) * (.7+.55*t)
        row = []
        for j in range(36 if 0 < i < 32 else 1):
            s, b = cos(tau*j/36), sin(tau*j/36)
            middle = max(0, -b)**4
            pos = base.lerp(tip, t) + side*(radius*s)
            pos += back * (radius*(.5*b+.38*middle) + .015*t*t)
            inner = b < -.67 and .14 < t < .92
            pigment = lining*(.8+.22*t) if inner else coat
            row.append((pos, pigment))
        rows.append(row)
    strip(rows, "fur", True)


def rabbit(shape, finish):
    oat = CREAM.lerp(HONEY, .38)
    loft([(0,-.34,.234,0,0), (0,-.26,.242,.16,.165), (0,-.14,.254,.209,.211),
          (0,-.012,.247,.192,.195), (0,.114,.261,.148,.157),(0,.18,.29,0,0)],
         lambda t,a,b: oat if t < 2.65+.19*a and b > .46 else CREAM, 44, 6)
    finish("body")
    oval((0,-.336,.301),(.099,.105,.103),CREAM,28)
    finish("tail", p(0,-.292,.26))
    loft([(0,-.033,.405,0,0),(0,.052,.427,.16,.157),(0,.162,.424,.204,.192),
          (0,.246,.407,.187,.155),(0,.312,.389,.126,.093),(0,.36,.374,0,0)],
         lambda t,a,b: oat if b > .36 and abs(a) > .34+.12*b else CREAM, 48, 6)
    for s in (-1, 1):
        oval((s*.05,.313,.361),(.071,.052,.047),CREAM,24)
        oval((s*.139,.289,.392),(.036,.013,.018),PINK,20,0,s*.75)
        oval((s*.119,.29,.455),(.038,.012,.044),oat,24,0,s*.65)
        for j in range(3):
            oval((s*(.047+j*.016),.365-.004*j,.356+.008*(j%2)),(.003,)*3,HONEY,10)
    face(.119,.297,.453,.033)
    oval((0,.361,.389),(.026,.017,.017),PINK*.83,24)
    oval((0,.353,.357),(.004,.006,.02),RUST,12)
    finish("head", p(0,.084,.33))
    for s, suffix in [(-1,"_l"), (1,"_r")]:
        base = p(.084*s,.116,.548)
        pinna(base, base+p(.097*s,-.103,.398*shape["ear"]), .078, oat, PINK)
        finish("ear"+suffix, base)
        oval((s*.142,-.126,.204),(.104,.143,.167),oat,28)
        oval((s*.159,-.102,.056),(.082,.166,.056),CREAM,24)
        for j in (-1,0,1):
            oval((s*.159+.031*j,.026,.046),(.026,.041,.032),CREAM,16)
        finish("back"+suffix, p(s*.142,-.13,.248))
        oval((s*.082,.131,.153),(.058,.061,.122),CREAM,24)
        oval((s*.082,.17,.045),(.057,.09,.045),CREAM,24)
        for j in (-1,0,1):
            oval((s*.082+.025*j,.235,.035),(.02,.03,.025),CREAM,14)
        finish("front"+suffix, p(s*.082,.107,.241))


def fawn(shape, finish):
    chestnut = RUST.lerp(HONEY,.36)
    spots = [(1.54+.68*i+.29*(j%2), .72-.36*j+.065*sin(1.8*i+j), 1+.16*cos(i+3*j))
             for j in range(shape["spots"]) for i in range(6-j)]
    def hide(t, a, b):
        if b < -.65 or (t < 1.08 and b < .38):
            return CREAM
        tone = chestnut * (1.03-.21*b)
        distance = min((((t-x)/.18)**2+((b-y)/.12)**2)/size for x,y,size in spots)
        return tone.lerp(CREAM, max(0,min(1,1.87-1.41*distance)))
    loft([(0,-.523,.669,0,0), (0,-.434,.684,.129,.146), (0,-.309,.693,.187,.19),
          (0,-.162,.684,.162,.17), (0,-.034,.653,.163,.192),
          (0,.103,.647,.181,.21), (0,.252,.65,.157,.205),(0,.365,.682,0,0)],
         hide, 128, 20)
    finish("body")
    loft([(0,-.602,.653,0,0),(0,-.551,.715,.06,.078),(0,-.483,.769,.07,.064),
          (0,-.41,.78,0,0)], lambda t,a,b: CREAM if b < .34 else SOOT,24,5)
    finish("tail", p(0,-.426,.745))
    loft([(0,.191,.546,0,0),(0,.21,.665,.142,.137),(0,.256,.781,.136,.146),
          (0,.327,.92,.101,.118),(0,.384,1.05,.087,.113),(0,.424,1.133,0,0)],
         lambda t,a,b: CREAM if b<-.68 else chestnut*(.92+.08*t),32,6,True)
    finish("neck", p(0,.213,.682))
    loft([(0,.255,1.103,0,0),(0,.319,1.109,.122,.134),(0,.422,1.111,.172,.17),
          (0,.524,1.084,.15,.139),(0,.603,1.046,.092,.089),
          (0,.691,1.011,.078,.061),(0,.736,1.019,0,0)],
         lambda t,a,b: CREAM if b<-.54 or (t>4.4 and b<-.04) else chestnut*(1.04-.12*b),48,6)
    for s in (-1,1):
        base = p(.105*s,.36,1.184)
        pinna(base,base+p(s*.249*shape["ear"],-.048,.164),.085,chestnut,CREAM*.79,.26)
        oval((s*.117,.537,1.114),(.061,.022,.057),HONEY,24,0,s*.67)
        oval((s*.096,.529,1.176),(.039,.013,.012),CREAM,16,-.22*s,s*.49)
        oval((s*.032,.711,1.015),(.013,.02,.011),SOOT,16)
    face(.114,.555,1.113,.041)
    oval((0,.724,1.034),(.055,.033,.033), INK,24)
    oval((-.015,.751,1.045),(.012,.006,.006), HONEY,14)
    finish("head",p(0,.389,1.062))
    for s in (-1,1):
        for rear in (True,False):
            x, f = s*.115, -.324 if rear else .207
            profile = [(0,0,.029,0,0),(0,.0,.087,.034,.043),
                       (0,-.027,.156,.033,.033),(0,-.063 if rear else -.012,.313,.032,.034),
                       (0,-.055 if rear else .0,.377,.049,.046),
                       (0,.04 if rear else -.016,.5,.064,.077),
                       (0,.018,.625,.078,.134 if rear else .086),(0,0,.767,0,0)]
            loft([(x,f+df,z,w,d) for _,df,z,w,d in profile],
                 lambda t,a,b: SOOT if t < 1.3 else HONEY if t < 3.1 else chestnut,24,4,True)
            for j in (-1,1):
                hoof = [(x+j*.022,f+offset,z,width,depth) for offset,z,width,depth in [
                    (.025,0,0,0),(.025,.002,.023,.061),(.022,.017,.024,.067),
                    (.006,.065,.02,.042),(-.004,.081,0,0)]]
                loft(hoof, INK, 20, 1, True)
            finish(("back" if rear else "front")+("_l" if s<0 else "_r"), p(x,f,.646))


def squirrel(shape, finish):
    chestnut = RUST.lerp(COPPER, .48)
    loft([(0,-.277,.184,0,0),(0,-.196,.216,.133,.141),(0,-.083,.226,.149,.155),
          (0,.012,.231,.122,.134),(0,.116,.26,.107,.125),(0,.178,.294,0,0)],
         lambda t,a,b: CREAM if b<-.33 else chestnut*(1-.18*b),36,5)
    finish("body")
    # Flute the entire plume along a continuous curling centre line.
    rows = []
    for i in range(53):
        t = i/52
        a = 1.7*pi*t
        f = -.19-.328*sin(.74*a)-.138*t
        z = .211+.277*(1-cos(.74*a))
        center = p(0,f,z)
        direction = p(0,-.328*cos(.74*a)-.138/(.74*1.7*pi),.277*sin(.74*a)).normalized()
        v = direction.cross(X)
        radius = shape["plume"] * sin(pi*t)**.65 * (.111+.099*t)
        row = []
        for j in range(80 if i not in (0,52) else 1):
            b = j*tau/80
            normal = X*cos(b)+v*sin(b)
            wave = sin(11*b+4*sin(t*5)+.8*sin(3*b))
            color = HONEY if t>.806+.034*wave else COPPER*(.82+.09*sin(b))
            point = center+normal*radius*(1+.037*wave)
            row.append((point,color*(.95+.09*wave)))
        rows.append(row)
    strip(rows,"fur",True)
    finish("tail",p(0,-.179,.233))
    loft([(0,.047,.347,0,0),(0,.115,.365,.124,.122),(0,.203,.363,.157,.15),
          (0,.29,.345,.126,.11),(0,.342,.315,.08,.054),(0,.388,.322,0,0)],
         lambda t,a,b: CREAM if b<-.35 else COPPER*(1-.13*b),40,6)
    for s in (-1,1):
        base = p(.093*s,.167,.447)
        pinna(base,base+p(.049*s,-.034,.146),.047,chestnut,PINK,.18)
        for j in range(4):
            tuft(base+p(s*.037,-.02,.092),base+p(s*(.025+j*.017),-.062,.208-.015*j),
                 .014,(chestnut,RUST,SOOT,SOOT,SOOT))
        oval((s*.102,.286,.37),(.047,.018,.049),HONEY,24,0,s*.68)
        oval((s*.075,.312,.307),(.054,.038,.04),CREAM,24)
    face(.102,.297,.371,.036)
    oval((0,.378,.334),(.026,.017,.016),SOOT,20)
    finish("head",p(0,.139,.307))
    for s,suffix in [(-1,"_l"),(1,"_r")]:
        for rear in (True,False):
            x,f = s*(.109 if rear else .074), -.149 if rear else .116
            oval((x,f,.15),(.067 if rear else .04,.1 if rear else .047,.119),chestnut,26)
            oval((x,f+.024,.037),(.042,.092 if rear else .067,.037),RUST,24)
            for j in (-1,0,1):
                oval((x+j*.019,f+(.098 if rear else .076),.027),(.014,.029,.018),SOOT,14)
            finish(("back" if rear else "front")+suffix,p(x,f,.231))


def hen(shape, finish):
    straw = HONEY.lerp(CREAM, .52)
    loft([(0,-.297,.345,0,0),(0,-.217,.314,.128,.111),(0,-.093,.285,.184,.165),
          (0,.047,.278,.175,.163),(0,.171,.303,.139,.145),(0,.25,.328,0,0)],
         lambda t,a,b: straw if b < -.53 else COPPER*(.84+.12*b), 40, 6)
    finish("body")
    # Fan the tail quills out from one root, with shorter pale-edged coverts.
    for j in range(-2, 3):
        loft([(j*.046*t, -.168-.242*t, .32+(.26-.024*j*j)*t, w, d)
              for t,w,d in [(1,0,0),(.91,.034,.038),(.68,.046,.056),
                            (.36,.041,.051),(0,0,0)]],
             lambda t,a,b: straw if t<.9 else SOOT if t<2.6 else RUST, 18, 4)
    finish("tail",p(0,-.19,.335))
    loft([(0,.065,.275,0,0),(0,.122,.337,.124,.116),(0,.167,.417,.101,.104),
          (0,.202,.503,.136,.134),(0,.199,.583,.105,.111),(0,.185,.637,0,0)],
         lambda t,a,b: HONEY if t<1.6+.14*cos(10*a) else CREAM, 36, 5, True)
    for j in range(-1,2):
        oval((0,.188+.055*j,.626-.015*j*j),
             (.032,.047,(.078-.017*j*j)*shape["comb"]),RUST,22)
    for s in (-1,1):
        oval((s*.021,.315,.431),(.026,.028,.049),RUST,20,.18*s)
        oval((s*.114,.272,.472),(.028,.012,.017),PINK,16,0,.83*s)
    face(.093,.292,.529,.028)
    loft([(0,.298,.494,0,0),(0,.32,.495,.063,.033),(0,.364,.483,.043,.021),
          (0,.404,.468,0,0)],lambda t,a,b: HONEY if b>-.13 else COPPER,24,5)
    finish("head",p(0,.118,.305))
    for s,suffix in [(-1,"_l"),(1,"_r")]:
        for j in range(4):
            f = -.273+.044*j
            z = .351-.044*j
            loft([(s*x,y,h,w,r) for x,y,h,w,r in [
                (.155,f,z,0,0),(.18,f+.043,z,.031,.039),(.188,f+.116,z+.009,.039,.048),
                (.159,.058,.327-.019*j,.028,.052),(.129,.105,.33,0,0)]],
                lambda t,a,b: CREAM if t<1.0 else RUST if t<1.56 else HONEY, 20, 4)
        oval((s*.177,.017,.314),(.051,.126,.091),COPPER,26)
        for j in range(3):
            oval((s*.224,.055-.047*j,.313+.019*(j%2)),(.006,.018,.012),straw,14)
        finish("wing"+suffix,p(s*.141,.074,.36))
        x = s*.082
        loft([(x,f,z,w,d) for f,z,w,d in [(.005,.009,0,0),(-.012,.041,.021,.022),
              (-.029,.098,.019,.019),(-.022,.145,.042,.046),(.004,.216,0,0)]],
             lambda t,a,b: COPPER if t<2.5 else straw,18,4,True)
        oval((x,.006,.023),(.037,.053,.023),COPPER,16)
        for j in (-1,0,1):
            oval((x+.026*j,.058-.011*j*j,.016),(.014,.068,.016),HONEY,16,0,.45*j)
        finish("back"+suffix,p(x,-.006,.197))


def tortoise(shape, finish):
    sand = HONEY.lerp(CREAM,.28)
    umber = SOOT.lerp(RUST,.32)
    # A continuous shell with recessed seams between the central and marginal scutes.
    rows = []
    for radius,z,col in [(0,.072,HONEY),(.72,.078,sand),(.92,.115,sand),
                         (1,.142,umber),(1.023,.157,HONEY),(1.01,.171,HONEY)]:
        rows.append([(p(.257*radius*cos(tau*j/144),-.02-.331*radius*sin(tau*j/144),z),col)
                     for j in range(144 if radius else 1)])
    for i in range(50):
        angle = pi*.5*i/49
        r = cos(angle)
        row = []
        for j in range(144 if i<49 else 1):
            a = tau*j/144
            # Offset the adjacent courses and scallop the shared boundaries.
            u = i + 1.55*cos(8*a)
            count = 16 if u<12 else 8
            seam = min(abs(u-12), abs(u-30), i+1)
            if u<30:
                seam = min(seam, abs(sin(count*a*.5+(.0 if u<12 else pi*.5)))*4)
            relief = min(1,seam*.47)
            z = .173+.243*shape["dome"]*sin(angle)
            normal = p(cos(a)*r,-sin(a)*r,sin(angle))
            point = p(.251*r*cos(a),-.02-.322*r*sin(a),z)+normal*(.009*relief)
            color = umber.lerp(HONEY,.48 if u<12 else .23+.11*cos(8*a)*r)
            row.append((point,SOOT.lerp(color,relief)))
        rows.append(row)
    strip(rows,"fur",True)
    finish("body")
    loft([(0,.115,.15,0,0),(0,.216,.142,.084,.078),(0,.316,.168,.072,.068),
          (0,.398,.21,.127,.111),(0,.485,.201,.102,.081),(0,.543,.182,0,0)],
         lambda t,a,b: sand if b<-.36 else HONEY*(.87+.1*b),36,6)
    for s in (-1,1):
        oval((s*.098,.454,.227),(.046,.021,.048),sand,22,0,s*.84)
        oval((s*.099,.462,.182),(.027,.011,.012),PINK,16,0,s*.84)
        oval((s*.026,.535,.198),(.007,.007,.005),SOOT,12)
    face(.097,.466,.23,.031)
    finish("head",p(0,.216,.145))
    tuft(p(0,-.23,.145),p(0,-.411,.105),.046,(HONEY,HONEY,HONEY,sand,sand),16)
    finish("tail",p(0,-.27,.14))
    for s,suffix in [(-1,"_l"),(1,"_r")]:
        for rear in (False,True):
            x, f = .183*s, -.216 if rear else .167
            direction = -1 if rear else 1
            loft([(x+s*dx,f+df*direction,z,w,d) for z,dx,df,w,d in [
                (.006,.032,.045,0,0),(.034,.035,.041,.071,.081),(.102,.027,.025,.064,.072),
                (.15,-.033,-.012,.057,.065),(.194,-.081,-.073,0,0)]],HONEY,22,4,True)
            oval((x+s*.035,f+.045*direction,.034),(.073,.085,.034),HONEY,20)
            for j in (-1,0,1):
                oval((x+s*.035+.034*j,f+.045*direction+.072-.009*j*j,.024),(.016,.029,.017),sand,14)
                oval((x+s*.088,f+.026*direction+.024*j,.084+.019*(j%2)),(.01,.014,.013),sand,12)
            finish(("back" if rear else "front")+suffix,p(x-s*.047,f,.15))


def raccoon(shape, finish):
    ash = INK.lerp(CREAM,.23)
    silver = ash.lerp(CREAM,.36)
    loft([(0,-.419,.312,0,0),(0,-.348,.319,.164,.192),(0,-.207,.349,.219,.222),
          (0,-.045,.339,.195,.197),(0,.112,.338,.166,.181),(0,.235,.375,.156,.154),
          (0,.302,.409,0,0)],lambda t,a,b: silver if b<-.64 else ash*(.88+.16*b),36,5)
    finish("body")
    def rings(t,a,b):
        wave = cos((t-1.62)*tau*(shape["bands"]-1)/4.5+.16*a)
        return INK.lerp(ash*1.28,max(0,min(1,.5-2.2*wave,(t-.9)*7)))
    loft([(0,-1.04,.222,0,0),(0,-.967,.207,.087,.092),(0,-.81,.169,.111,.114),
          (0,-.632,.192,.118,.115),(0,-.487,.284,.103,.096),(0,-.362,.374,.069,.069),
          (0,-.277,.377,0,0)],
         rings,32,12)
    finish("tail",p(0,-.32,.356))
    def mask(t,a,b):
        if t>4.64 or b<-.51:
            return CREAM
        brow = .18-.16*abs(t-3.7)
        edge = min(.4,.31*(t-1.43),.34*(4.88-t))-abs(b-brow)
        stripe = min(edge,abs(a)-.23-.1*b)
        base = silver if abs(a)>.27 and b<.61 else ash
        return base.lerp(INK,max(0,min(1,.5+stripe*7)))
    loft([(0,.073,.495,0,0),(0,.142,.52,.153,.167),(0,.241,.519,.221,.208),
          (0,.346,.512,.218,.184),(0,.431,.483,.159,.129),(0,.493,.438,.092,.065),
          (0,.547,.436,0,0)],mask,72,12)
    for s in (-1,1):
        oval((s*.161,.206,.658),(.092,.061,.111),silver,26,-.48*s)
        oval((s*.166,.243,.664),(.069,.038,.086),INK,24,-.48*s)
        oval((s*.17,.269,.655),(.039,.016,.05),SOOT,20,-.48*s)
        oval((s*.128,.409,.513),(.094,.036,.059),INK,28,.12*s,.68*s)
        oval((s*.115,.438,.519),(.044,.019,.045),ash*.59,20,0,.69*s)
        oval((s*.111,.407,.583),(.059,.02,.017),CREAM,22,.1*s,.61*s)
        oval((s*.048,.482,.433),(.071,.058,.047),CREAM,22)
        for j in range(3):
            oval((s*(.049+.017*j),.539-.005*j,.432+.007*(j%2)),(.004,)*3,SOOT,10)
    face(.112,.449,.522,.035)
    oval((0,.533,.464),(.045,.031,.027),INK,22)
    oval((-.011,.557,.476),(.012,.005,.005),silver,14)
    finish("head",p(0,.204,.431))
    for s,suffix in [(-1,"_l"),(1,"_r")]:
        for rear in (True,False):
            x,f = s*(.149 if rear else .106), -.223 if rear else .18
            loft([(x,f+df,z,w,d) for df,z,w,d in [
                (0,.016,0,0),(-.006,.063,.054,.061),(-.04,.148,.048,.057),
                (-.024,.224,.063,.067),(.0,.311,.099 if rear else .076,.134 if rear else .079),
                (.0,.441,0,0)]],lambda t,a,b: INK if t<2.76+.21*b else ash,22,4,True)
            oval((x,f+.017,.045),(.061,.078,.045),INK,20)
            for j in range(-2,3):
                oval((x+.024*j,f+.084-.005*j*j,.03),(.015,.044,.022),SOOT,14,0,.1*j)
            finish(("back" if rear else "front")+suffix,p(x,f,.323))


def build():
    assert bpy.app.background
    out = Path(sys.argv[sys.argv.index("--")+1])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    h.brush = h.Brush()
    h.materials = {"fur": h.surface("fur", .78, 84, .09, 1.8)}
    recipes = json.loads((ROOT/"data/meadow_animals.json").read_text())
    result = {}
    builders = {"red_fox": fox, "hedgehog": hedgehog, "rabbit": rabbit,
                "sika_deer": fawn, "red_squirrel": squirrel, "hen": hen,
                "tortoise": tortoise, "raccoon": raccoon}
    assert builders.keys() == recipes.keys()
    for index, (species, builder) in enumerate(builders.items()):
        group = bpy.data.collections.new(species)
        bpy.context.scene.collection.children.link(group)
        parts = result[species] = {}

        def finish(name, pivot=V()):
            mesh = h.brush.finish(species+"_"+name)
            for vertex in mesh.vertices:
                vertex.co -= pivot
            mesh.update()
            obj = bpy.data.objects.new(mesh.name, mesh)
            group.objects.link(obj)
            obj.location = pivot+X*(index*1.3)
            parts[name] = dict(pivot=godot(pivot), mesh=pack([obj], ("fur",)))

        builder(recipes[species]["shape"], finish)
        print(species, sum(len(part["mesh"]["indices"])//3 for part in parts.values()), "triangles")
    source = ROOT/"production/models/meadow_animals/model.blend"
    source.parent.mkdir(parents=True, exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(source), compress=True)
    (out/"animals.json").write_text(json.dumps(result, separators=(",", ":")))


if __name__ == "__main__":
    build()
