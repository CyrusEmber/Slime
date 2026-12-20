"""One continuous metal shell per shoulder, with a front and rear fall from the crest."""
from math import pi

import numpy as np
from numpy import cos, exp, sin

from ashen_dawn_form import bezier, ease, grid, guides, mix, normal, sample, xyz


def fall(crest, middle, hem, t):
    q = np.clip(2*t, 0, 1)
    r = np.clip(2*t-1, 0, 1)
    tangent = (hem-crest)*.47
    return (mix(crest, middle, ease(q)) + tangent*q*q*(q-1)
            + (hem-middle)*r*r + tangent*(1-r)**2*r)


def soften(p, t):
    """Fair the two returns, leaving the cut edge and the two tips legible."""
    radius = p.shape[1]//4
    sigma = p.shape[1]*np.sqrt(.012**2+(.077*sin(pi*t))**2)
    weights = exp(-.5*(np.arange(-radius, radius+1)/sigma)**2)
    weights /= weights.sum(axis=1, keepdims=True)
    padded = np.pad(p, ((0, 0), (radius, radius)), mode='reflect', reflect_type='odd')
    windows = np.lib.stride_tricks.sliding_window_view(padded, 2*radius+1, axis=1)
    return np.einsum('ijk,ik->ij', windows, weights)


def corners(p, u, v):
    """Turn the lower rim around the tip without a square corner at either return."""
    a = np.maximum((u-.86)/.14, 0)
    b = np.maximum((abs(2*v-1)-.67)/.33, 0)
    bend = .226*np.maximum(0, a+b-1)**2
    x = (u-.14*bend)*(p.shape[1]-1)
    y = (v-.165*bend*np.sign(v-.5))*(p.shape[0]-1)
    i = np.minimum(x.astype(int), p.shape[1]-2)
    j = np.minimum(y.astype(int), p.shape[0]-2)
    f = (x-i)[..., None]
    return mix(mix(p[j, i], p[j, i+1], f), mix(p[j+1, i], p[j+1, i+1], f), (y-j)[..., None])


def cradle(armor, side):
    t, u = grid(42, 101)
    a = -.953 + (pi+1.906)*u
    s, c = sin(a), cos(a)
    inside = np.maximum(-s, 0)
    h = mix(272+19*s, 399+19*s-89*inside**1.54, t)
    r = mix(140+39*s, 184+65*s-34*inside**1.53, t)
    r += (1-t)*(9+15*np.maximum(s, 0)) + 4*sin(pi*t)
    front = mix(-17+(56+25*inside)*c, -23+(67+83*inside)*c, t)+5*sin(pi*t)*c
    p = xyz(side*r, front, h)
    shell = armor.plate('Shoulder cup', p, 2.06, wrap=False, reverse=side < 0)
    armor.edge(shell, 'Cup border', 1, 3.01)
    if armor.fine:
        armor.line(shell, 'Cup chase', np.linspace(.18, .82, 76), .945, .98, metal=7, fade=.078)


def right(armor):
    armor.begin('04   Pauldron', 'R')
    cradle(armor, -1)
    old = guides('whole', ['Crescent', 'Inner flame'])
    high = -old['Crescent'][0, 0]
    small = -old['Inner flame'][0, 0]
    # Radius, height and two coordinates at half the fall.
    # The tips curve in different planes, sharing the concave saddle between them.
    cage = [
        (98, 245, 85, 272),
        (102, 220, 96, 252),
        (110, 201, 107, 232),
        (124, 184, 118, 221),
        (139, 174, 123, 215),
        (small, 171, 128, 213),
        (142, 181, 132, 217),
        (132, 198, 132, 226),
        (132, 211, 139, 234),
        (145, 217, 150, 236),
        (162, 213, 162, 232),
        (182, 197, 179, 219),
        (195, 173, 194, 201),
        (199, 148, 202, 177),
        (191, 119, 206, 157),
        (175, 93, 207, 142),
        (high+6, 84, 206, 137),
        (high, 76, 210.5, 134),
        (high+12, 80, 217, 136),
        (188, 91, 219, 145),
        (213, 111, 225, 165),
        (235, 143, 232, 191),
        (246, 175, 235, 217),
        (248, 205, 234, 243),
        (241, 234, 227, 266),
        (229, 267, 223, 288),
        (226, 290, 225, 306),
        (232, 310, 230, 322),
        (246, 321, 239, 334),
        (261, 324, 252, 340),
        (278, 318, 267, 338),
        (290, 302, 280, 328),
    ]
    v, u = grid(175, 218)
    t = abs(2*v-1)
    knots = np.linspace(0, 1, len(cage))
    x, h, mx, mh = sample(np.column_stack((knots, cage)), u)
    edge_x = 54+204*u-8*u**4
    edge_h = 315-16*sin(u*pi*1.92)+29*u+11*u**2
    fair = 1-.93*ease((u-.79)/.177)
    rad = fall(x, mx, edge_x, t)
    height = fall(h, mh, edge_h, t)
    rad = mix(rad, soften(rad, t), fair)
    height = mix(height, soften(height, t), fair)
    # Carry the hook into depth, so the high point reads from the side.
    heel = ease((height-187)/133)
    wrap = -13-123*np.maximum((rad-120)/170, 0)**2.6
    center = mix(-27-.86*(rad-146), wrap, heel)
    taper = mix(.76*ease((rad-202)/88), .7*ease((rad-171)/121), heel)
    half = (34+76*ease((height-157)/154))*(1-taper)
    depth = center+half*np.sign(v-.5)*(.41*t+.59*sin(t*pi/2))
    depth += 21*ease((178-rad)/124)*ease((v-.62)/.38)
    p = corners(xyz(-rad, depth, height), u, v)
    # A rounded outside roll and a tapered wall at the two forged points.
    strength = .22*ease(np.minimum(u, 1-u)*11)*ease((1-t)*7)
    for _ in range(15):
        p += strength[..., None]*(np.roll(p, -1, 0)+np.roll(p, 1, 0)
                                  +np.roll(p, -1, 1)+np.roll(p, 1, 1)-4*p)
    mask = ease(abs(u-.162)/.098)*ease(abs(u-.559)/.134)
    flange = ease((u-.923)/.075)
    crest = ease((u-.47)/.163)*ease((.852-u)/.123)
    wall = .39+1.43*np.maximum(ease(t/.75), mask*(1-.76*crest))
    wall *= 1-.7*flange
    shell = armor.plate('Crescent', p, wall, wrap=False, reverse=True)
    armor.edge(shell, 'Sunrise hem', 1, 3.8)
    armor.edge(shell, 'Sunset hem', 0, 3.8)
    q = np.linspace(.012, .988, 163)
    w = 2.06-1.34*(exp(-((q-17/31)/.046)**2)+exp(-((q-5/31)/.05)**2))
    armor.line(shell, 'Crescent crest', q, .5, w, fade=.012)
    for side in (0, 1):
        armor.line(shell, f'Return {side}', side, q, 2.53, fade=.044)
    sunrise(armor, shell)
    return shell


def chase(shell, path, dist, front, t):
    """Fair the strokes in object space, projecting every move onto the metal."""
    knots = np.linspace(0, 1, 35)
    u, v = sample(np.column_stack((dist/dist[-1], path)), knots)
    if not front:
        v = 1-v
    original, _ = shell.at(u, v)
    for _ in range(70):
        p, _ = shell.at(u, v)
        du = (shell.at(u+.0001, v)[0]-p)*10000
        dv = (shell.at(u, v+.0001)[0]-p)*10000
        delta = .42*(np.roll(p, 1, 0)+np.roll(p, -1, 0)-2*p)+.004*(original-p)
        delta[[0, -1]] = 0
        jacobian = np.stack((du, dv), axis=-1)
        change = (np.linalg.pinv(jacobian) @ delta[..., None])[..., 0]
        u += change[:, 0]
        v += change[:, 1]
    return sample(np.column_stack((knots, u, v if front else 1-v)), t)


def sunrise(armor, shell):
    # The half-disc is fitted to the lower return, never a sphere in front of it.
    t, u = grid(19, 53)
    q = (2*u-1)*.997
    arc = np.sqrt(1-q*q)
    v = (1-t)*arc
    origin = .298
    p, n = shell.at(origin+.062*q-.027*v, .991-.0244*v)
    z = .42+3.56*np.sqrt(np.maximum(1-q*q-v*v, 0))+.53*exp(-((t-.045)/.04)**2)
    tones = np.ones((18, 52), int)
    tones[0], tones[1], tones[2] = 2, 1, 3
    armor.plate('Half sun', p+n*z[..., None], 1.22, wrap=False, reverse=True,
                inner=p-n*.46, face=tones, back=3, seat=shell, role='mount')
    # The flank changes direction sharply under the large point. Space the outside
    # cuts by length on the shell, so the rays can cross the saddle in one sweep.
    ends = [(.012, .965), (.014, .915), (.017, .809), (.025, .688),
            (.061, .575), (.135, .558), (.184, .555), (.254, .567),
            (.365, .553), (.466, .544), (.538, .549), (.603, .559)]
    flank = [
        [(.394, .942), (.49, .918), (.567, .898), (.626, .851), (.659, .77), (.675, .584)],
        [(.409, .958), (.50, .945), (.588, .933), (.664, .906), (.70, .86), (.725, .77), (.74, .598)],
        [(.422, .972), (.525, .963), (.62, .949), (.68, .925), (.731, .887), (.771, .819), (.798, .618)],
        [(.432, .981), (.53, .975), (.636, .96), (.705, .937), (.778, .894), (.827, .824), (.876, .648)],
        [(.45, .989), (.558, .985), (.675, .974), (.768, .953), (.85, .915), (.92, .84), (.975, .71)],
    ]
    for front in (True, False):
        indices = list(range(17)) if front else [1, 3, 5, 7, 9, 11, 12, 14, 16]
        if not armor.fine:
            indices = indices[::2]
        for j in indices:
            angle = .125+(pi-.235)*j/16
            c, s = cos(angle), sin(angle)
            scale = 1 if front else .51
            base = origin if front else .338
            t = np.linspace(0, 1, 142)
            du, dv = -.067*c-.029*s, .0265*s
            u0, v0 = base+du*scale, .991-dv*scale
            if j < len(ends):
                x, y = ends[j]
                u = bezier(u0, base+du*2.85, mix(base, x, .79), x, t)
                v = bezier(v0, .99-dv*3.4, mix(.991, y, .41), y, t)
            else:
                path = np.array([(u0, v0), *flank[j-len(ends)]])
                p, _ = shell.at(path[:, 0], path[:, 1] if front else 1-path[:, 1])
                dist = np.r_[0, np.linalg.norm(np.diff(p, axis=0), axis=1).cumsum()]
                u, v = chase(shell, path, dist, front, t)
            wide = 1.04+ease(t/.24)*(.88 if j not in (5, 11) else 1.72)
            label = 'Daybreak' if front else 'Vesper'
            armor.line(shell, f'{label} {j+1:02d}', u, v if front else 1-v,
                       wide, height=wide*.38, fade=.039)


def left(armor):
    armor.begin('04   Pauldron', 'L')
    v, u = grid(157, 117)
    t = abs(2*v-1)
    # Crest radius and drop, inner cutaway, depth of the front and rear wings.
    keys = [
        (0,  94, 242,  76, 299, 103),
        (.13, 114, 259, 88, 304, 110),
        (.28, 145, 268, 103, 311, 114),
        (.41, 171, 265, 116, 319, 114),
        (.54, 193, 253, 127, 327, 112),
        (.61, 202, 242, 133, 332, 111),
        (.645, 204, 237, 136, 335, 110),
        (.671, 207, 244, 138, 337, 109),
        (.74, 210, 274, 143, 342, 107),
        (.82, 213, 309, 149, 350, 103),
        (.90, 224, 340, 154, 358, 99),
        (1, 246, 382, 158, 368, 92),
    ]
    crest, rise, edge, drop, reach = sample(keys, u)
    x = mix(crest, edge, 1-cos(t*pi/2))
    center = -6-15*ease(u/.76)
    d = center + reach*sin((2*v-1)*pi/2)
    h = mix(rise, drop, t**1.76)
    h += 9*exp(-((u-.626)/.15)**2)*sin(t*pi)
    h -= 9.4*ease((u-.82)/.18)*sin(t*pi)
    p = xyz(x, d, h)
    strength = (.19*ease(u/.12)*ease((1-u)/.12)*ease((1-t)/.15))[..., None]
    for _ in range(45):
        p += strength*(np.roll(p, -1, 0)+np.roll(p, 1, 0)
                       +np.roll(p, -1, 1)+np.roll(p, 1, 1)-4*p)
    # A single elevated ridge continues from the front wing all the way
    # over the point to the back. Its broad bevel belongs to the shell.
    def arc(q):
        return .634*(1-q**3.62)

    if armor.fine:
        distance = (u-arc(t))/(.068+.112*t**3)
        bevel = 2.7*exp(-distance**2)-.71*exp(-((distance-1.4)/.81)**2)
        p += normal(p, False)*(bevel*ease(t/.38)*ease((1-t)/.15))[..., None]
    wall = .46+1.62*ease(abs(u-.63)/.14+t**5)
    shell = armor.plate('Sickle', p, wall, wrap=False)
    for i in (0, 1):
        armor.edge(shell, f'Wing {i}', i, 3.1)
    q = np.linspace(.012, .988, 161)
    for i in (0, 1):
        armor.line(shell, f'Bow {i}', i, q, 3.1, fade=.03)
    q = np.linspace(.011, .989, 171)
    k = arc(abs(2*q-1))
    armor.line(shell, 'Solstice', k, q, 2.08-.91*exp(-((q-.5)/.075)**2), fade=.095)
    return shell
