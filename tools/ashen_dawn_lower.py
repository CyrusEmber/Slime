"""Rework the selected leg and greave pair in the Silver-HD A pose."""
from math import pi

import numpy as np
from numpy import cos, exp, sin

from ashen_dawn_form import ease, grid, guides, mix, normal, sample, xyz


def greaves(armor):
    armor.begin('09   Greave', 'L')
    names = ['Dawn | '+part+'.L' for part in ('Shin', 'Outer', 'Inner', 'Calf')]
    original = guides('greave_l', names)
    fine = armor.fine
    t = np.linspace(0, 1, 126)
    for name, data in original.items():
        part = name.split()[-1][:-2]
        p, inner = data.reshape(2, 129, 97, 3)
        # One deformation for all four leaves retains their original overlap.
        for layer in p, inner:
            x, d, h = np.moveaxis(layer, -1, 0)
            center = 104 + (h-1040)*.081
            heel = ease((h-1335)/105)
            bulge = np.exp(-((h-1175)/109)**2)
            x[:] = center+(x-center)*(1-.085*heel-(.055 if fine else .033)*bulge)
            d += 3*bulge
            relief = ease((-d-3)/53)*ease((1162-h)/96)
            h += (19+3*exp(-((x-center)/22)**2))*relief
            # Lift the two wings, retaining clearance behind the bent knee.
            reach = ease((1100-h)/86)*(1 if fine else .5)
            outside = ease((x-124)/29)
            inside = ease((65-x)/27)
            x += (21*outside+3*inside)*reach
            d -= (2.7*outside+2*inside)*reach
            h -= ((8 if part == 'Calf' else 32)*outside+34*inside)*reach
            if fine:
                # Continue the V into both side returns at the ankle.
                if part == 'Shin':
                    h -= 10.5*np.abs(np.linspace(-1, 1, 97))**1.06*ease((h-1355)/57)
                elif part in ('Outer', 'Inner'):
                    skirt = np.linspace(0, 1, 97)
                    lip = 5.3*(1-skirt)**2+21*skirt**2.87-5.4*exp(-abs(skirt-.719)/.131)
                    h -= lip*ease((h-1347)/70)
                elif part == 'Calf':
                    h -= 23*np.abs(np.linspace(-1, 1, 97))**2.22*ease((h-1347)/70)
                # Relax changes in curvature without pulling seams away from the shell.
                v, u = grid(129, 97)
                mask = (ease(v*8)*ease((1-v)*8)*ease(u*9)*ease((1-u)*9))[..., None]
                for _ in range(9):
                    layer += .21*mask*(np.roll(layer, 1, 0)+np.roll(layer, -1, 0)
                                       +np.roll(layer, 1, 1)+np.roll(layer, -1, 1)-4*layer)
        # Retain the rolled returns. Shade the lip and recessed seat separately.
        slots = np.zeros((128, 96), int)
        slots[:3] = 1
        slots[-5:] = 1
        if fine:
            slots[[0, -2]] = 2
            slots[-5:-3] = 7
            slots[[2, -3]] = 3
            slots[-1] = 1
        edges = np.tile(np.r_[np.full(96, 1), np.full(128, 4)], 2)
        skin = armor.plate(part, p, 2.1, wrap=False, reverse=part in ('Inner', 'Calf'),
                           inner=inner, face=slots, edge=edges)
        if part in ('Shin', 'Calf'):
            armor.line(skin, part+' keel', .5, .044+t*.893, 2.85 if fine else 2.5,
                       height=1.24, fade=.036)
        if part == 'Shin':
            for side in (-1, 1):
                for j, (hi, lo, end) in enumerate([(.095, .415, .062), (.181, .704, .127),
                                                   (.349, .893, .258)]):
                    u = .5 + side*mix(.468, end, 1-(1-t)**2.10)
                    armor.line(skin, f'Flute {side} {j}', u, mix(hi, lo, t),
                               2.12 if fine else 1.85, fade=.082)
        elif part in ('Inner', 'Outer'):
            for j, (hi, lo, end) in enumerate([(.103, .371, .27), (.226, .6, .29),
                                               (.362, .821, .33), (.494, .9, .58)]):
                u = mix(.935, end, 1-(1-t)**2.1)
                armor.line(skin, f'{part} leaf {j}', u, mix(hi, lo, t), 2.02, fade=.09)
        elif fine:
            for side in (-1, 1):
                for j in range(3):
                    v = mix(.072+.15*j, .44+.21*j, t)
                    u = .5+side*(.054+j*.034+(.35-j*.034)*(1-t)**1.68)
                    armor.line(skin, f'Calf sweep {side} {j}', u, v, 1.85, fade=.114)
    armor.mirror()


def cuisses(armor):
    armor.begin('07   Cuisse', 'L')
    source = guides('leg_l', ['Ashen | Cuisse.L'])['Ashen | Cuisse.L']
    p = source.reshape(214, 160, 3)[5:102].copy()
    t, u = grid(97, 160, True)
    a = (u-.5)*2*pi
    p[..., 2] += mix(-8, 8, t)
    root = ease((.41-t)/.41)
    p[..., 2] -= root*(43-24*np.maximum(sin(a), 0)**2)
    p[..., 0] -= root*10*np.maximum(sin(a), 0)**1.5
    inner = np.maximum(-sin(a), 0)
    p[..., 2] -= 58*root*inner**.68*ease(cos(a)/.53)
    p[..., 0] -= 3.8*inner**3*ease((.6-t)/.45)
    rear = np.maximum(-cos(a), 0)
    p[..., 2] += (24 if armor.fine else 9)*rear**1.3*ease((t-.56)/.44)
    p[..., 1] += (2 if armor.fine else 0)*rear**1.4*ease((t-.52)/.48)
    p[..., 2] += 6*np.maximum(cos(a), 0)**4*ease((t-.7)/.3)
    p[..., 0] -= 2.5*sin(a)*sin(t*pi)**2
    # The sweeps turn around the side rather than converging to one point.
    lines = [(.173, .019, -.03, .979), (.239, .056, .092, 1.04),
             (.298, .110, .205, 1.16), (.327, .164, .45, 1.22)]
    if armor.fine:
        folds = 0
        for start, end, top, bottom in lines:
            k = (t-top)/(bottom-top)
            distance = (np.abs(u-.5)-mix(start, end, k+.048*sin(k*pi)))*408
            folds += 1.14*np.exp(-((distance-7)/12)**2)-.48*np.exp(-((distance+2)/7)**2)
        p += normal(p, True) * (folds*ease(t*7)*ease((1-t)*9))[..., None]
    plate = armor.plate('Thigh shell', p, 2.6)
    armor.edge(plate, 'Hip return', 0, 2.6)
    armor.edge(plate, 'Knee arch', 1, 3.8 if armor.fine else 3.4)
    v = np.linspace(.012, .99, 98)
    for sign in (-1, 1):
        for j, (start, end, top, bottom) in enumerate(lines):
            y = mix(max(.016, top), min(bottom, .963 if armor.fine else .981), v)
            k = (y-top)/(bottom-top)
            x = .5+sign*mix(start, end, k+.048*sin(k*pi))
            armor.line(plate, f'Thigh sweep {sign} {j}', x, y, 1.78 if armor.fine else 1.5, fade=.083)
        for j in range(3 if armor.fine else 2):
            y = mix(.088+.088*j, .964-.043*j, v)
            x = sign*(.028+.046*j+.104*v**1.34)
            armor.line(plate, f'Rear sweep {sign} {j}', x, y, 1.65, fade=.08)
    if armor.fine:
        armor.edge(plate, 'Knee arch chase', .972, 1.05, metal=7)
    t, u = grid(40, 80, True)
    a = 2*pi*u
    h = 666+161*t
    x, w, d = sample([(666, 58, 53, 56), (687, 63, 54, 57),
                      (709, 67, 53, 60), (738, 77, 56, 65), (827, 92, 55, 66)], h)
    armor.solid('Thigh lining', xyz(x+w*sin(a), 8+d*cos(a), h), 5)
    armor.mirror()


def knees(armor):
    armor.begin('08   Knee', 'L')
    source = guides('leg_l', ['Ashen | Poleyn.L', 'Ashen | Lower lame.L'])
    t, u = grid(81, 97)
    q = 2*u-1
    r = (np.sqrt(q*q+.0016)-.04)/.9608
    # Retain both V tips and the original patella pivot. Return the corners forward.
    for lower, name in enumerate(source):
        old = source[name].reshape(2, 101, 97, 3)[0]
        top, bottom = old[[0, -1], :, 2]
        if lower:
            h = mix(top+3, bottom-1, t)
            w = 42+3*t
            d = 23+(50-10*t)*cos(1.48*q)+2.2*(1-r)**4
            if armor.fine:
                overlap = exp(-((q+.334)/.306)**2)*ease((t-.23)/.77)
                h += 8.5*overlap
                d += 6.7*overlap
            piece = 'Lame'
        else:
            h = mix(top-11*(1-r), bottom, t)
            bow = sin(pi*t)**1.41
            w = 49+4*bow-2*t
            d = 22+(57+14*bow)*cos(q*1.42)+4.3*(1-r)**6
            d -= 13*(1-t)**6*cos(q*1.4)
            # Turn the central brow under the thigh's V for the first degrees of flexion.
            tuck = (1-t)**3*cos(q*pi/2)**4
            h += 2.6*tuck
            d -= 6.8*tuck
            w -= 8*(1-t)**6
            if armor.fine:
                d += 2.8*sin(pi*t)*cos(q*1.42)**3 - 1.65*sin(pi*r)**2*(1-bow)
            piece = 'Kneecap'
        p = xyz(101+.049*(h-977)+w*sin(1.54*q), d, h)
        shell = armor.plate(piece, p, 2.15, wrap=False)
        armor.edge(shell, piece+' brow', 0, 2.85)
        armor.edge(shell, piece+' point', 1, 3.28)
        if not lower:
            v = np.linspace(.029, .97, 85)
            armor.line(shell, 'Knee ridge', .5, v, 1.94, metal=7, fade=.08)
            if armor.fine:
                for side in (-1, 1):
                    armor.line(shell, f'Cap facet {side}', .5+side*(.054+.4*v),
                               .073+.251*v**.85, 1.07, metal=7, fade=.1)
        elif armor.fine:
            armor.edge(shell, 'Lame chase', .87, 1.0, metal=7)
    t, u = grid(90, 64, True)
    a = (u-.5)*2*pi
    h = 903+226*t
    x, d, w, depth = sample([(903, 98, 6, 38, 37), (962, 100, 4, 40, 39),
                             (987, 102, 5, 43, 47), (1025, 101, 1, 36, 44),
                             (1044, 103, 0, 34, 42),
                             (1088, 104, -6, 36, 42), (1129, 107, -10, 40, 45)], h)
    pleat = sin((h+13*abs(sin(a)))*.32)*ease((h-928)/52)*ease((1093-h)/54)*1.35
    if armor.fine:
        pleat = pleat + 7*ease((h-967)/42)*ease((1090-h)/44)*np.maximum(cos(a), 0)**2
        pleat += 1.65*ease((1008-h)/20)*sin(a)**4
    p = xyz(x+(w+pleat)*sin(a), d+(depth+pleat)*cos(a), h)
    # Hollow the cloth under the side wings and behind the lower fold.
    lower = exp(-((h-1063)/36)**2)
    front = ease((p[..., 1]+5)/34)*lower
    rear = ease((4-p[..., 1])/36)*lower
    p[..., 0] -= (p[..., 0]-104)*(6/35)*front
    p[..., 1] += 11*rear-7*front
    armor.solid('Knee gusset', p, 5)
    armor.mirror()


def boots(armor):
    armor.begin('10   Sabaton', 'L')
    fine = armor.fine
    # A continuous last turns the foot slightly outward from the pinned ankle.
    last = [(1360, 5, -46, 21), (1392, 15, -53, 26), (1420, 32, -59, 30),
            (1446, 56, -65, 33), (1470, 82, -70, 35), (1484, 102, -73, 36),
            (1497, 131, -74, 37), (1505, 143, -74.5, 38), (1516, 149, -75, 39),
            (1529, 151, -75, 40)]

    def foot(angle, level, offset=0):
        s, c = sin(angle), cos(angle)
        front, rear, width = sample(last, level)
        reach = ease((level-1420)/100)
        depth = mix(rear, front, .5+.5*c)
        radius = width*(1+reach*(.55*c*c+.094*c-.078*exp(-((c+.3)/.31)**2)))
        ankle = 1-ease((level-1413)/31)
        x = 136-4*ankle+.125*(depth+18)+(radius+offset-3.9*ankle)*s
        d = depth+offset*c-3.1*ankle*np.maximum(c, 0)**2
        arch = 15*(1-ease((d+4)/80))
        h = level-arch*ease((level-1440)/89)
        return xyz(x, d, h)

    t, u = grid(85, 112, True)
    a = (u-.5)*2*pi
    last_p = foot(a, mix(1360, 1528.9, t), -1.9)
    armor.solid('Boot', last_p, 5, across=True)
    widths = [(1390, 1426), (1418, 1455), (1447, 1481), (1476, 1499), (1496, 1528)]
    t, u = grid(30, 97)
    for j, (top, end) in enumerate(widths):
        tip = j == 4
        angle = (u-.5)*2*mix(1.936, 1.59, j/4)
        amount = (np.sqrt(sin(angle)**2+.004)-.063)
        hi = top+amount*[15, 19, 18, 14, 9][j]
        lo = end+amount*[19, 18, 14, 9, 0][j]
        level = mix(hi, lo, t)
        swell = 2.25+5.8*t**1.42 if not tip else 2.35+4.5*ease(t*1.56)
        swell = swell+(2.5 if fine else 1.3)*exp(-amount*5)*sin(pi*t)**2
        p = foot(angle, level, swell)
        skin = armor.plate('Toe cap' if tip else f'Instep {j+1}', p, 1.4, wrap=False)
        armor.edge(skin, f'Instep roll {j+1}', width=2.58 if not tip else 2.08)
        if fine:
            armor.edge(skin, f'Instep chase {j+1}', .85 if not tip else .72, .86,
                       metal=7 if not tip else 1)
            for sign in (-1, 1):
                q = np.linspace(.061, .68 if tip else .795, 38)
                armor.line(skin, f'Spur {j+1} {sign}', .5+sign*(.375+.098*q), q,
                           1.18, fade=.11)
    # Rear coverage ends just behind the five moving front plates.
    t, u = grid(45, 80)
    angle = pi+(u-.5)*2*mix(1.129, 1.525, t)+.016*ease((t-.89)/.11)
    h = mix(1401+24*(np.sqrt(sin(angle)**2+.018)-.134), 1526.94, t)
    counter = armor.plate('Heel counter', foot(angle, h, 2.3+2.2*ease(t)), 1.5, wrap=False)
    armor.edge(counter, 'Counter hem', width=2.2)
    armor.edge(counter, 'Counter collar', 0, 2.25)
    if fine:
        q = np.linspace(.033, .972, 88)
        for side in (-1, 1):
            armor.line(counter, f'Heel return {side}', .5+side*.491, q, 1.45, fade=.055)
    for j in range(1+int(fine)):
        q = np.linspace(.026, .974, 94)
        armor.line(counter, f'Heel leaf {j}', q, .27+j*.328+.23*abs(2*q-1)**1.32,
                   1.84, fade=.062)
    # Extend the welt forward to meet the toe. Return it flat on the underside.
    a = (np.linspace(0, 1, 128, endpoint=False)[None, :]-.5)*2*pi
    levels = np.array([0, .7, 2.3, 3, 8.2, 9.3, 11.2, 12.7, 13.9, 14.6])[:, None]
    w = np.array([6.6, 7.6, 7.95, 8.1, 8.1, 7.86, 7.8, 7.6, 7.3, 6.2])[:, None]
    p = foot(a, 1529, w)
    p[..., 2] += .5+levels+.9*ease((p[..., 1]-11)/65)*ease((levels-11.2)/3.4)
    armor.solid('Welt', p, np.array([3, 2, 1, 8, 1, 3, 5, 5, 5])[:, None], 'sole', across=True)
    t, u = grid(10, 64, True)
    a = 2*pi*u
    d = -43+34*cos(a)
    h = mix(1529.2, 1545, t)
    heel = xyz(133+(.12*(d+43))+(35+4*cos(a))*sin(a)*(1+.59*cos(a)**2)*(1-.055*t), d, h)
    armor.solid('Heel stack', heel, np.array([5, 8, 8, 8, 8, 8, 1, 5, 5])[:, None], 'sole')
    armor.mirror()


def hip(a, h, offset):
    """Shared cross-sections for the plackart, side leaves and rear lames."""
    width, depth, mid = sample([
        (515, 83, 70, 10), (560, 93, 83, 10), (602, 113, 97, 7),
        (640, 141, 114, 5), (691, 168, 126, 4), (755, 191, 135, 3),
        (802, 207, 134, 2), (869, 210, 121, -2), (908, 204, 107, -1),
        (962, 176, 87, -3)], h)
    c, s = cos(a), sin(a)
    y = mid+(depth+offset)*c*(1+.44*s*s)
    y += 5*c*exp(-7*(np.sqrt(s*s+.001)-.032))
    return xyz((width+offset)*s, y, h)


def fauld(armor):
    armor.begin('06   Fauld')
    t, u = grid(54, 160, True)
    a = (u-.5)*2*pi
    q = (np.sqrt(sin(a)**2+.0016)-.04)/.9608
    h = 600+(1-q)*np.where(cos(a)>0, 84, 55)
    p = hip(a, h-69*(1-t), 1+11*t)
    belt = armor.plate('Waist chevron', p, 2.35)
    armor.edge(belt, 'Waist fold', width=3.68)
    if armor.fine:
        armor.edge(belt, 'Waist piping', .932, 1.07, metal=7)
    t, u = grid(45, 85)
    a = (u-.5)*1.22
    s = np.sqrt(sin(a)**2+.0016)-.04
    h = mix(657-97*s, 736-131*s, t)
    plackart = armor.plate('Plackart', hip(a, h, -8.5-21*ease(s/.391)+7*t), 2.1, wrap=False)
    armor.edge(plackart, 'Plackart hem', width=3.28)
    if armor.fine:
        v = np.linspace(.37, .963, 55)
        armor.line(plackart, 'Plackart spine', .5, v, 1.75, fade=.12, metal=7)
    t, u = grid(42, 109)
    r = 2*u-1
    q = (np.sqrt(r*r+.0025)-.05)/.95125
    a = pi+r*.925
    prev = 655-49*q
    for j, (end, rise) in enumerate([(716, 55), (784, 71), (864, 86)]):
        low = end-rise*q**1.29-6*q**12
        h = mix(prev-22, low, t)
        p = hip(a, h, mix(-9.5, 5.5, t)-1.15*j)
        plate = armor.plate(f'Rear fauld {j+1}', p, 2.2, wrap=False)
        armor.edge(plate, f'Rear fold {j+1}', width=3.24)
        if armor.fine:
            armor.edge(plate, f'Rear bevel {j+1}', .942, 1.03, metal=7)
            q1 = np.linspace(.285, .926, 46)
            armor.line(plate, f'Rear crease {j+1}', .5, q1, 1.56, fade=.13, metal=7)
        prev = low
    t, u = grid(48, 80, True)
    h = 556+t*109
    a = 2*pi*u
    w, d = sample([(556, 68, 54), (622, 95, 74), (665, 108, 78)], h)
    armor.solid('Hip foundation', xyz(w*sin(a), 6+d*cos(a), h), 5)


def tassets(armor):
    armor.begin('11   Tassets', 'L')
    t, u = grid(43, 145)
    a = .414+1.87*u
    pole = .60
    z = (u-pole)/np.where(u < pole, pole, 1-pole)
    progress = np.clip(1-(np.sqrt(z*z+.0006)-.02449)/.97581, 0, 1)
    prev = 589+46*(1-u)**6+46*u**4
    for j, (start, end, rear) in enumerate([
            (662, 691, 663), (674, 781, 705), (686, 876, 746), (700, 953, 803)]):
        # Locate the point on the lateral silhouette, with a steeper rear return.
        low = mix(np.where(u < pole, start, rear), end, progress**(.82-.093*j))
        if armor.fine:
            low += (-1, 3, 6, 9)[j]*sin(progress*2*pi)*sin(pi*progress)
        t0 = prev-(4+np.minimum((low-prev)*.26, 24))
        h = mix(t0, low, t)
        offset = mix(-6.8, 8.8, t)-1.4*j-24*ease((u-.836)/.107)-5*ease((.123-u)/.119)
        p = hip(a, h, offset)
        p[..., 0] -= (0, 4, 12, 30)[j]*exp(-((h-818)/125)**4)*sin(a)**1.85*ease((1-u)*4)
        p[..., 1] -= 7*ease((u-.82)/.136)*ease((h-720)/42)
        skin = armor.plate(f'Tasset {j+1}', p, 2.25, wrap=False)
        armor.edge(skin, f'Leaf hem {j+1}', width=3.35)
        if armor.fine:
            track = np.linspace(.128, .925, 110)
            armor.line(skin, f'Leaf chase {j+1}', track, .87, 1.02, metal=7, fade=.063)
        prev = low
    armor.mirror()
