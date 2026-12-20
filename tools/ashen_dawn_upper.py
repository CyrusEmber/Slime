"""Silver-HD torso, helm, articulated arm plates and gauntlets."""
from math import pi

import numpy as np
from numpy import cos, exp, sin

from ashen_dawn_form import ease, grid, guides, mix, normal, sample, unit, xyz
from ashen_dawn_lower import hip


def cuirass(armor):
    armor.begin('03   Cuirass')
    old = guides('whole', ['Solar cuirass'])['Solar cuirass'].reshape(2, 70, 128, 3)[0]
    t, u = grid(101, 192, True)
    a = 2*pi*(u-.5)
    s, c = sin(a), cos(a)
    q = (np.sqrt(s*s+.0016)-.04)/.9608
    end = 558+(1-q)*np.where(c > 0, 77, 46)
    h = mix(old[0, 64, 2], 585, t)+5*s**2*(1-t)**3+(end-585)*t**3
    # The breast and back share a continuous plate. Keep the broad central reflection.
    w, d, radius = sample([(0, 53, -6, 61), (.105, 90, -5, 76), (.245, 123, 1, 105),
                            (.376, 134, 9, 119), (.466, 134, 15, 124),
                            (.60, 119, 18, 109), (.765, 96, 14, 87),
                            (.86, 91.8, 10, 83), (1, 100, 11, 91)], t)
    x = w*s
    front, rear = np.maximum(c, 0), np.maximum(-c, 0)
    y = d + radius*c
    y += (19 if armor.fine else 12)*exp(-((h-386)/64)**2)*front**1.7*(1-exp(-(x/48)**2))
    y += 4.8*exp(-q*6)*c + 5*front**4*exp(-((h-407)/59)**2)
    y += 4*rear**3*exp(-((h-420)/112)**2)-8*rear**3*ease(1-t/.3)
    p = mix(xyz(x, y, h), hip(a, h, 12.6), ease((h-490)/(end-490))[..., None])
    solar = .43
    rays = [(.038, .105), (.077, .065), (.13, .04), (.175, .055), (.205, .148),
            (.227, .248), (.239, .349), (.247, .46), (.24, .562), (.234, .69),
            (.206, .829), (.185, .971), (.115, .982), (.062, .982)]
    if armor.fine:
        # Shallow channels catch grazing light without scalloping the silhouette.
        theta = np.arctan2((u-.5)*2.45, t-solar)
        target = np.array([np.arctan2(j*2.45, k-solar) for j, k in rays])
        target = np.r_[0, target[::-1], pi]
        phase = np.interp(abs(theta), target, np.arange(len(target)))
        falloff = ease((.261-abs(u-.5))/.075)*ease(t*8)*ease((1-t)*10)
        falloff *= ease(np.hypot(t-solar, (u-.5)*2.45)*6)
        p += normal(p, True)*(.37*falloff*sin(phase*pi)**2)[..., None]
    shell = armor.plate('Solar cuirass', p, 3.15)
    armor.edge(shell, 'Neck seat', 0, 2.92, metal=8)
    armor.edge(shell, 'Cuirass roll', width=4.02)
    if armor.fine:
        armor.edge(shell, 'Waist chase', .988, 1.10, metal=7)
    for sign in (-1, 1):
        for j, (du, end_v) in enumerate(rays):
            length = np.hypot(du*826, (end_v-solar)*350)
            v = np.linspace(5.55/length, 1, 100)
            k = .5+sign*du*v
            width = mix(.5, 1.91 if armor.fine else 1.6, ease(v*3))
            armor.line(shell, f'Sun {sign} {j+1:02d}', k, mix(solar, end_v, v), width,
                       height=.69, fade=.024)
        for j in range(5):
            v = np.linspace(0, 1, 113)
            k = (.024+j*.033)+(.079+.028*sin(pi*j/4))*v**1.84
            y = mix(.979, .041+.127*j, v)
            armor.line(shell, f'Mantle {sign} {j+1}', sign*k, y, 1.81, fade=.04)
    for name, k, lo, hi in [('Front keel', .5, solar+.023, .975), ('Throat keel', .5, .188, solar-.024),
                            ('Dorsal keel', 0, .088, .972)]:
        armor.line(shell, name, k, np.linspace(lo, hi, 84), 2.02, fade=.032)
    armor.stud(shell, 'Dawn seal', .5, solar, 5.3, 2.45)


def gorget(armor):
    armor.begin('02   Gorget')
    t, u = grid(31, 144, True)
    a = (u-.5)*2*pi
    c, s = cos(a), sin(a)
    q = (np.sqrt(s*s+.0016)-.04)/.9608
    rise = (1-q)*np.where(c > 0, 40, 8)
    for j in range(2):
        h = 218+26*j+rise*(1+.12*j)+t*32
        w = 56+3*j+(13+9*j)*t
        d = 71+10*j+(22+4*j)*t-12*j*np.maximum(-c, 0)**2*t
        p = xyz(w*s, -1+d*c+3.1*exp(-6*q)*c, h)
        shell = armor.plate(f'Gorget {j+1}', p, 2.15)
        if j == 0:
            armor.edge(shell, 'Throat return', 0, 2.72)
        armor.edge(shell, f'Collar fold {j+1}', width=3.38)
        if armor.fine:
                armor.edge(shell, f'Collar chase {j+1}', .895, .98, metal=7)


def helmet(armor):
    armor.begin('01   Helm')
    t, u = grid(101, 161)
    # Height of the edge, temple and nape; width, opening, lip and rear reach.
    stations = [
        (0, 3, 3, 3, .85, 0, -39, -41),
        (.065, 16, 19, 17, 9, 0, 6, -43),
        (.14, 34, 35, 29, 25, 0, 53, -50),
        (.225, 54, 53, 45, 43, 0, 97, -63),
        (.30, 73, 67, 60, 54, 0, 119, -70),
        (.34, 82, 76, 70, 59, 8.2, 111, -73),
        (.44, 100, 91, 90, 65, 31, 90, -76),
        (.55, 123, 114, 113, 69, 50, 76, -75),
        (.63, 145, 130, 129, 68, 54.4, 72, -70),
        (.735, 166, 149, 152, 65.4, 45, 73, -64),
        (.84, 193, 162, 176, 66, 36, 80, -61),
        (.935, 219, 174, 199, 69, 26, 89, -64),
        (1, 235, 184, 217, 73, 18, 99, -69),
    ]
    # The brow is shared up to row 30, with a real opening below it.
    front, side, rear, w, opening, lip, nape = sample(stations, t)
    opening = np.where(t <= .30, 0, opening)
    turn = np.arcsin(opening/w)
    a = turn+(2*pi-2*turn)*u
    s, c = sin(a), cos(a)
    f = np.maximum(c, 0)/cos(turn)
    back = np.maximum(-c, 0)
    # Distribute the change in curvature along the ridge rather than across the brow.
    crown, = sample([(0, -39), (.065, -3), (.14, 40), (.225, 76), (.30, 94),
                     (.42, 101), (.55, 107), (.63, 107), (.8, 100), (1, 107)], t)
    projected = mix(nape, crown, (1+cos(turn))*.5)
    depth = mix(nape, crown, (1+c)*.5) + (lip-projected)*f**(1.2+12*ease((.64-t)/.31))
    x = w*s
    y = depth + (2.9 if armor.fine else 1.6)*(f**8-back**9)*sin(pi*t)
    h = side+(front-side)*f**2.2+(rear-side)*back**2.3
    h -= 32*(np.sqrt(s*s+.0009)-.03)*(1-abs(s))*back*t**3
    if armor.fine:
        h += 3.4*(back**12-back**2)*t**4
        y += (2.2*exp(-((abs(s)-.47)/.14)**2)-1.1*exp(-((abs(s)-.64)/.13)**2))*back**2*sin(pi*t)
    p = xyz(x, y, h)
    smooth = (ease(np.minimum(u, 1-u)*26)*ease(t*6)*ease((1-t)*6))[..., None]
    for _ in range(22 if armor.fine else 12):
        p += smooth*.2*(np.roll(p, 1, 0)+np.roll(p, -1, 0)
                         +np.roll(p, 1, 1)+np.roll(p, -1, 1)-4*p)
    thickness = .34+1.66*ease(t/.12)
    n = normal(p, False)
    n[:31, 0] = n[:31, -1] = unit(n[:31, 0]+n[:31, -1])
    inside = p-n*thickness[..., None]
    limit = abs(p[..., 0])*.43
    inside[..., 0] = p[..., 0]-np.clip(n[..., 0]*thickness, -limit, limit)
    helmet = armor.plate('Open helm', p, thickness, wrap=False, join=31, edge=1, inner=inside)
    v = np.linspace(.005, .297, 83)
    armor.line(helmet, 'Brow keel', 0, v, 1.94*ease(v/.067)+.67, height=1.03)
    v = np.linspace(.304, .978, 120)
    for k in (0, 1):
        armor.line(helmet, f'Visor rim {k}', k, v, 2.68, height=1.08, fade=.024)
    armor.edge(helmet, 'Nape return', width=2.58)
    v = np.linspace(.028, .982, 127)
    armor.line(helmet, 'Rear crest', .5, v, .68+2.4*ease(v/.41), height=1.25, fade=.055)
    if armor.fine:
        for sign in (-1, 1):
            for j in range(2):
                v = np.linspace(.173+.13*j, .954, 107)
                u = .5+sign*(.043+.127*sin((v-.13)*pi)**1.33+.065*j)
                armor.line(helmet, f'Helm fold {sign} {j}', u, v, 1.12, height=.46,
                           metal=7 if not j else 8, fade=.147)
    t, u = grid(67, 96, True)
    h = 72+242*t
    w, d, r = sample([(72, 30, 7, 44), (115, 54, 9, 60), (146, 56, 7, 62),
                      (183, 51, 6, 57), (210, 47, 3, 57), (240, 44, -2, 50),
                      (278, 43, -4, 46), (314, 47, -2, 53)], h)
    c = cos(2*pi*u)
    veil = 25*ease((h-119)/72)*ease((255-h)/33)*np.maximum(c, 0)**1.8
    armor.solid('Visor veil', xyz(w*sin(2*pi*u), d+r*c+veil, h), 6)


def sleeve(angle, h, offset):
    """The same bent centreline runs from the shoulder cup to the glove."""
    x, depth, w, r = sample([
        (274, 142, -25, 35, 39), (320, 158, -24, 40, 46), (370, 174, -25, 43, 49),
        (417, 188, -26, 42, 47), (462, 199, -29, 37, 41), (511, 207, -32, 31, 34),
        (546, 216, -29, 33, 38), (583, 230, -24, 36, 43), (625, 249, -18, 32, 37),
        (667, 266, -10, 23, 28), (705, 277, -4, 18, 23), (748, 289, 5, 23, 32)], h)
    s, c = sin(angle), cos(angle)
    hollow = 13*np.maximum(-s, 0)**3*exp(-((h-360)/72)**4)
    return xyz(x+(w+offset)*s+hollow, depth+(r+offset)*c, h)


def upper_arms(armor):
    armor.begin('05   Rerebrace', 'L')
    t, u = grid(45, 112, True)
    a = (u-.5)*2*pi
    s, c = sin(a), cos(a)
    for j, (top, low) in enumerate([(308, 418), (404, 456), (442, 491)]):
        offset = mix(1.4, 10.5, t)
        h = mix(top, low, t)+(15-2*j)*s-5*c*c
        if j == 0:
            h = h + (15-32*s)*(1-t)**2
        p = sleeve(a, h, offset)
        if armor.fine and j == 0:
            p += normal(p, True)*(2.72*exp(-abs(c)*6)*sin(pi*t)**1.2)[..., None]
        metal = armor.plate(f'Upper lame {j+1}', p, 2.12)
        armor.edge(metal, f'Upper roll {j+1}', width=3.18)
        if armor.fine:
            armor.edge(metal, f'Upper bevel {j+1}', .961 if not j else .914, .98, metal=7)
            if not j:
                v = np.linspace(.126, .927, 87)
                for sign in (-1, 1):
                    armor.line(metal, f'Deltoid {sign}', .75+sign*(.067+.106*v**1.4),
                               v, 1.96, fade=.09)
    t, u = grid(174, 80, True)
    a = (u-.5)*2*pi
    h = 278+430*t
    joint = ease((h-455)/41)*ease((589-h)/46)
    tuck = 4.3+6*ease((338-h)/33) + 3*ease((h-704)/20)
    creases = sin((h+9*sin(a)+4*cos(2*a))*.322)
    p = sleeve(a, h, -tuck+joint*(1.38+1.52*creases)*ease((557-h)/31))
    # Continue the leather into the armpit. Narrow the top under the shoulder
    # cap and draw it inwards before the first metal lame closes around it.
    inner, outer, center, span = sample([
        (278, 89, 139, -11, 15), (288, 92, 161, -15, 30),
        (301, 99, 182, -20, 33), (312, 108, 187, -21, 36),
        (326, 117, 194, -22, 39), (334, 126, 198, -24, 40),
        (342, 138, 200, -25, 42), (356, 142, 205, -25, 43),
    ], np.minimum(h, 356))
    seam = xyz(mix(inner, outer, .5+.5*sin(a)), center+span*cos(a), h)
    p = mix(seam, p, ease((h-313)/33)[..., None])
    armor.solid('Sleeve and elbow', p, 5)
    armor.mirror()


def forearms(armor):
    armor.begin('12   Vambrace', 'L')
    t, u = grid(37, 79)
    for j, (top, end) in enumerate([(540, 584), (570, 625), (612, 709)]):
        stop = -.777 if j == 0 else .097
        a = pi+stop+(pi-2*stop)*u
        h = mix(top, end, t)+(6+6*j)*cos(a)**2
        spread = ease((sin(a)+.103)/.68)
        shape = mix(.28, 5.35 if j != 2 else 1.8, t)
        p = sleeve(a, h, shape*(1-.83*spread))
        shell = armor.plate(f'Inner lame {j+1}', p, 1.64, wrap=False)
        if j != 2:
            armor.edge(shell, f'Elbow roll {j+1}', width=2.49)
        if not j:
            armor.edge(shell, 'Elbow return', 0, 2.3)
    t, u = grid(83, 129)
    a = -.435+(pi+.87)*u
    q = 2*u-1
    r = (np.sqrt(q*q+.0016)-.04)/.9608
    h = mix(505+83*r**.90, 711-3*r, t)
    swell = 6.6+5.2*ease((r-.58)/.29)+2*exp(-r*7)
    swell = swell-4.15*ease((h-647)/45)
    tracks = [(.043, .46, .055), (.179, .699, .129),
              (.344, .852, .207), (.536, .952, .341)]
    if armor.fine:
        for top, end, target in tracks:
            v = (t-top)/(end-top)
            delta = r-mix(.02, 1-target, 1-(1-v)**2)
            swell = swell+ease(v*4)*ease((1-v)*5)*(
                1.64*exp(-((delta+.096)/.13)**2)-.48*exp(-(delta/.075)**2))
    p = sleeve(a, h, swell)
    shell = armor.plate('Winged bracer', p, 2, wrap=False)
    armor.edge(shell, 'Elbow point', 0, 2.92)
    y = np.linspace(0, 1, 104)
    for sign in (-1, 1):
        for j, (top, end, target) in enumerate(tracks):
            u = .5+.5*sign*mix(.02, 1-target, 1-(1-y)**2)
            armor.line(shell, f'Wing sweep {sign} {j+1}', u, mix(top, end, y),
                       2.17 if armor.fine else 1.75, fade=.092)
        v = np.linspace(.014, .968, 118)
        armor.line(shell, f'Wing turn {sign}', .5+sign*.499, v, 2.32, fade=.034)
    t, u = grid(46, 120, True)
    a = (u-.5)*2*pi
    s, c = sin(a), cos(a)
    h = mix(687-33*np.maximum(s, 0)**3, 726+15*s+6*c**2, t)
    offset = mix(12.6, 15.2, t)+7*np.maximum(s, 0)**5*(1-t)**3-2.8*sin(pi*t)
    cuff = armor.plate('Flared cuff', sleeve(a, h, offset), 2.12)
    armor.edge(cuff, 'Cuff fold', 0, 3.06)
    armor.edge(cuff, 'Cuff return', 1, 2.86)
    if armor.fine:
        v = np.linspace(.051, .911, 89)
        for sign in (-1, 1):
            armor.line(cuff, f'Wrist bevel {sign}', .75+sign*(.018+.265*v**1.46), v,
                       1.85, fade=.053)
    armor.mirror()


def digit(armor, index, name, track, radius):
    """A common flexion path for the glove core, three ferrules and closed fingertip."""
    def loft(t, u, w):
        p = np.moveaxis(sample(track, t), 0, -1)
        tangent = unit(np.moveaxis(sample(track, t+.0001)-sample(track, t-.0001), 0, -1))
        tangent = unit(mix([0, 0, 1], tangent, ease(t*6)[..., None]))
        out = unit(np.cross([0, 1, 0], tangent))
        across = unit(np.cross(tangent, out))
        a = 2*pi*u
        return p + w[..., None]*(sin(a)[..., None]*out+cos(a)[..., None]*across)

    t, u = grid(56, 24, True)
    core = loft(t*(.714 if index else .66), u, (1-.18*t)*radius*.664)
    armor.solid(name+' glove', core, 5)
    t, u = grid(24, 32, True)
    stops = [.012, .414, .742, 1]
    if not index:
        stops = [.008, .347, .689, 1]
    for j, (lo, hi) in enumerate(zip(stops, stops[1:])):
        # Both sides of a joint share the same inclined cut. The high point
        # lies over the knuckle and the underside returns into the flexor gap.
        s = sin(2*pi*u)
        cut = .039*s + .010*(s**4-.5) if armor.fine else 0
        v = mix(lo+(cut if j else 0), hi+(cut-.011 if j < 2 else 0), t)
        w = radius*(1-.154*v+.041*sin(t*pi)+.067*exp(-((t-.11)/.112)**2))
        w = w*(1+.075*np.maximum(sin(2*pi*u), 0)**5*sin(pi*t))
        if armor.fine:
            ridge = np.maximum(s, 0)**14
            facets = 1-.065*cos(8*pi*u)+.112*ridge
            w *= 1+(facets-1)*ease(t*6)*ease((1-t)*5)-.052*t-.047*sin(t*pi)
        if j == 2:
            if armor.fine:
                w *= (1-.16*t**2)*np.maximum(.001, 1-np.maximum((t-.77)/.23, 0)**2)**.41
            else:
                w *= np.sqrt(np.maximum(.001, 1-np.maximum((t-.57)/.43, 0)**2))
        p = loft(v, u, w)
        mat = np.zeros((23, 32), int)
        mat[:2] = 8
        if armor.fine:
            mat[0] = 4
            mat[2] = 7
        else:
            mat[2:4] = 1
        if j == 2:
            armor.solid(name+' tip', p, mat, 'plate')
        else:
            shell = armor.plate(f'{name} joint {j+1}', p, .88, face=mat, edge=3)
            if armor.fine:
                armor.edge(shell, f'{name} lip {j+1}', .926, 1.06, height=.36)


def hands(armor):
    armor.begin('13   Gauntlet', 'L')
    t, u = grid(51, 96, True)
    a = (u-.5)*2*pi
    h = 708.4+t*76.6
    x, y, w, d = sample([(708, 278, -3, 13, 17), (731, 286, 2, 16, 25),
                          (758, 292, 7, 18, 34), (785, 299, 11, 14, 38)], h)
    armor.solid('Glove', xyz(x+w*sin(a), y+d*cos(a), h), 5)
    t, u = grid(48, 112, True)
    a = (u-.5)*2*pi
    s, c = sin(a), cos(a)
    h = mix(729+4*s, 783+11*np.maximum(s, 0)**2, t)
    x, y, w, d = sample([(718, 282, -2, 18, 23), (737, 287, 2, 22, 33),
                          (759, 293, 7, 23, 40), (782, 298, 11, 23, 44),
                          (798, 300, 12, 22, 45)], h)
    plate = armor.plate('Metacarpal', xyz(x+w*s, y+d*c, h), 1.38)
    armor.edge(plate, 'Glove roll', 1, 1.91)

    if armor.fine:
        for offset, (start, stop) in enumerate([(.568, .668), (.673, .747),
                                                 (.752, .826), (.831, .929)]):
            t, u = grid(26, 27)
            q = 2*u-1
            r = np.sqrt(q*q+.007)-.08366
            v = mix(.45+.185*r, .963-.146*r, t)
            p, n = plate.at(mix(start, stop, u), v)
            relief = .37+3.42*(1-r)**1.15*sin(t*pi)**1.23
            scale = armor.plate(f'Knuckle {offset+1}', p+n*relief[..., None], 1.15,
                                inner=p-.38*n, wrap=False, seat=plate, role='mount')
            armor.edge(scale, f'Knuckle tip {offset+1}', 1, 1.04, height=.34)
    t, u = grid(25, 40, True)
    x, d, w, r = sample([(0, 280, 34, 3.4, 3.3), (.25, 275, 36, 9.3, 6),
                          (.62, 270, 39, 12, 9.6), (1, 267, 40, 10.42, 10.44)], t)
    socket = xyz(x+w*sin(2*pi*u), d+r*cos(2*pi*u), 734.7+13.18*t)
    colors = np.zeros((24, 40), int)
    colors[-3:-1] = 1
    colors[-1] = 3
    armor.solid('Thumb saddle', socket, colors, 'mount', plate)
    # Individual knuckle positions preserve finger splay and the opposing thumb.
    paths = [
        ('Thumb', 9.3, [(0, 267, 40, 748), (.31, 255, 46, 767),
                        (.68, 248, 54, 792), (1, 252, 63, 816)]),
        ('Index', 8.54, [(0, 293, 41, 785.5), (.39, 299, 43, 813),
                         (.72, 291, 49, 837), (1, 272, 57, 857)]),
        ('Middle', 8.94, [(0, 300, 21, 785.5), (.39, 305, 22, 816),
                          (.72, 297, 30, 844), (1, 274, 38, 866)]),
        ('Ring', 8.68, [(0, 302, 1, 785.5), (.39, 306, 1, 814),
                        (.72, 298, 9, 841), (1, 276, 17, 861)]),
        ('Little', 7.65, [(0, 301, -18, 785.5), (.39, 304, -19, 810),
                          (.72, 296, -12, 832), (1, 278, -4, 850)]),
    ]
    for index, (name, radius, track) in enumerate(paths):
        digit(armor, index, name, track, radius)
    armor.mirror()
