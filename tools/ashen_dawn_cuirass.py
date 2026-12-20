"""Make the Morning Wings clay study in a fresh file from the V5 part studio.

blender -b --factory-startup --disable-autoexec --python-exit-code 1
    -P tools/ashen_dawn_cuirass.py -- <new.blend>
"""
from hashlib import sha256
from math import pi
from pathlib import Path
import sys

import bpy
import numpy as np
from numpy import cos, exp, sin
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ashen_dawn_form import Armor, ease, grid, mix, normal, sample, unit, xyz
from model_views import AXES


ROOT = Path(__file__).resolve().parents[1]
PARENT = ROOT/'production/.local/ashen_dawn/cuirass/v5/model.blend'
GROUP = '03   Cuirass'
# Height down from the crown, half-width, side seam, front reach, rear reach (mm).
SECTIONS = [
    (245, 100, -9, 54, 64), (285, 107, -9, 67, 67),
    (305, 110, -9, 78, 69), (327, 113, -9, 89, 70),
    (354, 117, -9, 100, 69), (378, 119, -9, 107, 65),
    (399, 115, -7, 101, 59), (418, 101, -5, 94, 53),
    (440, 79.5, -2, 83, 43), (465, 70.8, 1, 73, 36),
    (482, 69, 3, 67, 34), (505, 74, 5, 65, 35),
    (525, 82, 6, 65, 39), (545, 92, 6, 65, 46),
    (565, 98, 7, 66, 56), (595, 108, 8, 68, 68),
    (630, 127, 7, 73, 80),
]


def magnitude(x, radius):
    return np.sqrt(x*x+radius*radius)-radius


def point(a, h, front, fit):
    """Body sections shared by the two main plates and their inset lining."""
    side = 1 if front else -1
    s, c = sin(a), cos(a)
    w, mid, f, b = sample(SECTIONS, np.clip(h, 245, 630))
    x = (w+fit)*s
    reach = (f-mid if front else b+mid)+fit
    depth = reach*c*(1+(.19 if front else .28)*s*s)
    r = magnitude(x, 2.7)
    ridge = 8.2+3.1*ease((h-324)/46) if front else 5.5
    depth += ridge*exp(-r/15)*c
    if front:
        # A broad round-over on the swept break leaves a legible centre ridge.
        fold = np.clip(.52*(501-h)+.0012*(h-420)**2, 5, 103)
        def hinge(t):
            return .5*(t+np.sqrt(t*t+6.45**2))
        bevel = (hinge(magnitude(w+fit, 2.7)-fold)-hinge(-fold))*s*s - (hinge(r-fold)-hinge(-fold))
        fair = ease((h-295)/64)*ease((502-h)/29)
        depth += 1.18*bevel*fair
        depth += 3.6*exp(-((h-395+.46*r)/34)**2-((r-46)/38)**2)*c
        depth += 2.65*exp(-((r-fold)/12)**2)*fair*c
    else:
        depth += 3.0*exp(-((r-55)/28)**2-((h-347)/59)**2)*c
    # Align both sides on the same edge, even through the waist transition.
    depth += 2.5*ease((h-426)/67)*c**4*exp(-r/14)
    return xyz(x, mid+side*depth, h)


def wing_planes(suit, plate, name, front):
    """Sweep forged wings over the plate, with one bevel and a long shallow slope."""
    if front:
        blades = [
            (3.2, 1.12, [(.25, 51), (7, 43), (15, 36), (26, 30), (39, 25)]),
            (9.3, 2.18, [(3.25, 85), (5.1, 74.3), (8.4, 63.2), (14.5, 55), (23, 49),
                          (33, 47), (45, 46), (56, 43), (66, 39)]),
            (5.15, 1.58, [(7, 83), (10.15, 73), (16, 64.8), (24.2, 59.5),
                          (33, 58), (43, 59), (54, 58), (65, 54)]),
            (3.70, 1.16, [(10.4, 82), (14.5, 74.6), (20.7, 69), (29, 66.4),
                          (39, 67), (48, 67), (57, 66)]),
        ]
    else:
        blades = [
            (4.8, 1.65, [(5, 92), (10, 77), (17, 67), (28, 60),
                         (38, 57), (51, 54), (62, 46)]),
            (3.9, 1.32, [(10, 99), (16, 87), (25, 77), (33, 73),
                         (44, 70), (53, 67), (62, 63)]),
        ]
    # Coordinates in columns from the keel and rows from the top of the collar.
    rows, cols = plate.p.shape[:2]
    t = np.linspace(0, 1, 128)
    facet = [(-.5, -.34), (-.5, .01), (-.45, .13), (-.33, .27),
             (.28, .93), (.37, 1.), (.436, .99), (.48, .935),
             (.50, .79), (.515, .12), (.49, -.34), (0, -.48)]
    for j, (width, lift, points) in enumerate(blades, 1):
        path = [(i, *pt) for i, pt in enumerate(points)]
        du, dv = sample(path, t*(len(path)-1))
        for _ in range(108):
            du[1:-1] += .24*(du[2:]+du[:-2]-2*du[1:-1])
            dv[1:-1] += .24*(dv[2:]+dv[:-2]-2*dv[1:-1])
        p, n = plate.at(.5+du/(cols-1), dv/(rows-1))
        across = unit(np.cross(np.gradient(p, axis=0), n))*(1 if front else -1)
        taper = .06+.94*sin(pi*t)**.9
        w = width*taper[:, None]
        h = lift*taper[:, None]
        blade = np.stack([p+across*(w*x)+n*(h*y) for x, y in facet], axis=1)
        for sign, hand in ((1, 'L'), (-1, 'R')):
            label = f'{name} wing {j}.{hand}'
            suit.solid(label, blade*[sign, 1, 1], 0, 'inlay', plate)


def breast_hem(a, front):
    s, c = sin(a), cos(a)
    nose = .027 if front else .034
    q = magnitude(s, nose)/magnitude(1., nose)
    base = (1-q)*(1-.37*q*(1-q)**3)
    slope = (9 if front else -19)*c*s*s
    return 436 + (50 if front else 35)*base+slope+4.4*(1-q)**3


# Shared waist contours from the centre front, around one flank, to the spine.
# Each row follows a plate edge. Values are (half-width, forward, drop) in mm.
# The first row follows the V5 breast rim. The others follow the V4 waist,
# widening on the final course to pass over the fitted fauld.
WAIST = [
    [(0,90.1,490.4), (12,86.6,481.5), (24,83.7,472.8), (36,76.8,465.6),
     (48,69.9,458.9), (58,62.9,453.2), (67,53.4,448.1), (74,42.4,444),
     (80,30,440.6), (86,18,438.5), (91,6,436.8), (93,-6,435.2),
     (92.6,-18,432.7), (86,-29,432.8), (75,-35.7,434.8), (62,-39.4,439),
     (49,-40.4,445), (36,-40.4,452), (24,-40.3,459), (12,-41.5,467), (0,-44.4,475.4)],
    [(0,93.8,531.4), (12,89,522), (24,85.5,514), (36,80.4,506.8),
     (48,73.1,500), (58,64.4,494.2), (66,54,489), (72,42.8,484.8),
     (76.5,31,481), (79.5,19,477.5), (81,7,473.5), (81,-5,469.1),
     (78.8,-16,466.8), (74,-25,468), (66,-31.8,472), (56,-36.3,478),
     (45,-39.4,484.5), (34,-41.5,491.4), (23,-43.5,498.3), (11.5,-47.2,505), (0,-52,512.6)],
    [(0,99.7,571.5), (13,95.6,561.8), (26,92.5,553), (39,87,545.5),
     (51,79.6,539), (63,71.4,533.4), (73.5,61.2,528.4), (81.5,48,524),
     (86.2,33,520), (88.6,19,516.4), (89.3,5,512), (88,-9,507.3),
     (84.7,-22.5,504.4), (79.1,-32.5,505.8), (71,-40,509.5), (61,-45.1,515),
     (49.6,-49.4,521.5), (37.6,-53.2,528), (25,-56.3,535), (12.5,-60.9,542.1), (0,-65.8,550)],
    [(0,109.5,611), (15,105.7,600.5), (30,102.15,591.7), (45,99.55,584.2),
     (59,96.6,577.9), (74,93.1,572.1), (86.3,86.2,566.7), (96,74.1,562.1),
     (102.2,56,557.7), (104.8,35.5,552.1), (106.4,15,547.1), (105,-5,544.2),
     (101.1,-22.7,542.3), (95,-39,542.5), (86,-52.3,544.9), (74,-63,548.5),
     (60.4,-69.7,553.6), (46,-73.6,559), (31,-76,565.5), (15.5,-77.7,571.3), (0,-80.5,579.5)],
]


def waist(arc, level, inset):
    """Loft through the four contours, sharing the same surface across every split."""
    arc, level = np.broadcast_arrays(arc, level)
    s = np.abs(arc)
    curves = [np.stack(sample([(i, *p) for i, p in enumerate(row)], s), -1)
              for row in WAIST]
    # Cubic Hermite rows. Extrapolate a short underlap above the breast rim.
    i = np.clip(np.floor(level).astype(int), 0, 2)
    t = (level-i)[..., None]
    d1, d2 = (curves[2]-curves[0])*.5, (curves[3]-curves[1])*.5
    delta = [curves[1]-curves[0], d1, d2, curves[3]-curves[2]]
    p = np.zeros_like(curves[0])
    for j in range(3):
        p += (i==j)[..., None]*(mix(curves[j], curves[j+1], t*t*(3-2*t)) +
                                t*(1-t)*((1-t)*delta[j]-t*delta[j+1]))
    x, d, _ = np.moveaxis(p, -1, 0)
    n = unit(xyz(x, d-4, 0))
    p += n*np.asarray(inset)[..., None]
    # Round only the very ends of each V so the edge roll can turn the corner.
    radius = np.minimum(s, 20-s)
    crown = np.maximum(.32-radius, 0)**2/.64
    p[..., 2] -= 8.3*crown
    p[..., 1] += np.where(s<10, -4.3, 2.9)*crown
    return p*xyz(np.sign(arc), 1, 1)


def shell(suit, name, p, front, wall, joint=None):
    # Separate breast and back, including a narrow split over each shoulder.
    if joint is not None:
        p[..., 1] += .44 if front else -.44
    outward = normal(p, False, not front)
    if joint is not None:
        # Offset the short bend over the shoulder along the bisector so the
        # inside wall cannot double back through a small outside radius.
        x, d, h = np.moveaxis(p, -1, 0)
        turn = ease((abs(x)-66)/24)*ease((307-h)/24)
        bisector = unit(xyz(x, d+11, (h-335)*1.52))
        outward = unit(mix(outward, bisector, turn[..., None]))
    else:
        # Limit the inside bend at the swept tips without changing the visible face.
        x, d, _ = np.moveaxis(p, -1, 0)
        arc = np.linspace(-1, 1, p.shape[1])
        turn = np.linspace(0, 1, len(p))[:, None]
        flare = ease((abs(arc)-.57)/.25)*ease((turn-.69)/.22)
        radial = unit(xyz(x, d-4, -34))
        outward = unit(mix(outward, radial, .7*flare[..., None]))
    inside = p-outward*wall
    if joint is not None:
        for column in (0, -1):
            inside[joint, column, 1] = p[joint, column, 1]
    return suit.plate(name, p, wall, wrap=False, reverse=not front, inner=inside,
                      face=0, edge=1, back=2)


def arm_roll(suit, plate, name, front, top):
    # A rolled edge follows the entire oval up to each split. Round the
    # hole itself independently of the thickness of the shoulder bridge.
    side = 1 if front else -1
    t = np.linspace(0, pi, 129)
    h = 351.1-65.65*cos(t)
    axis = sample(SECTIONS, h)[1]
    r = 53 if front else 51
    d = axis+side*(r*sin(t)+.35)
    rim = plate.p[top-4:top+104, -1]
    theta = np.arctan2(side*(rim[:, 1]-sample(SECTIONS, rim[:, 2])[1])/r,
                       (351-rim[:, 2])/66)
    x = np.interp(t, theta, rim[:, 0])
    for _ in range(8):
        x[1:-1] += .22*(x[:-2]+x[2:]-2*x[1:-1])
    outward = unit(xyz(0, side*sin(t)/r, -cos(t)/65.65))
    # Turn the inside lip under the shell with a recessed neutral facing.
    profile = [(-3.6, -5.5), (-2.4, -6.3), (-1.3, -5.8), (-.76, -3.2),
               (.45, -3.12), (1.22, -2.76), (1.58, -1.82), (1.58, 1.82),
               (1.14, 2.75), (.38, 3.12), (-1.45, 2.85), (-3.2, 1.35)]
    for sign, hand in ((-1, 'R'), (1, 'L')):
        v = np.stack([xyz(sign*(x+w), d, h)+outward*b for w, b in profile], axis=1)
        suit.solid(name+' arm return.'+hand, v, [2, 2, 2, 1, 1, 1, 1, 1, 1, 1, 0, 2], 'inlay', plate)


def rivet(suit, plate, name, u, v, radius, relief=1):
    """A shallow domed fastener seated directly in the flange."""
    center, direction = plate.at(u, v)
    along = unit(np.cross(direction, [0, 0, 1]))
    up = np.cross(direction, along)
    a = np.arange(40)[None, :, None]*(2*pi/40)
    ring = cos(a)*along+sin(a)*up
    profile = np.array([(.90, -.28), (1., -.05), (1., .08), (.95, .26),
                        (.82, .46), (.67, .60), (.46, .71), (.24, .77), (.05, .79)])
    points = ring*profile[:, None, :1]+direction*profile[:, None, 1:]*relief
    suit.solid(name, center+radius*points, 1, 'mount', plate)


def fair_surface(p, weights, steps):
    """Relax the interior of a sheet with the collar, armholes and hems pinned."""
    for _ in range(steps):
        p[1:-1, 1:-1] += weights[..., None]*(
            p[2:, 1:-1]+p[:-2, 1:-1]+p[1:-1, 2:]+p[1:-1, :-2]-4*p[1:-1, 1:-1])


def body(suit, front):
    name = 'Breast' if front else 'Back'
    side = 1 if front else -1
    t, u = grid(101, 161)
    u = 2*u-1
    # The arm opening is cut through the metal. Its sides turn into shoulder
    # bridges above and close at the seam just below the arm.
    sweep = sin(pi*t)
    he = 285.1+65.9*(1-cos(pi*t))
    cut = np.arcsin(sweep*(.36 if front else .51))
    a = u*(pi/2-cut)
    hc = mix(313 if front else 292, 453 if front else 444, t)
    h = mix(hc, he, sin(u*pi/2)**2)
    start = point(a, h, front, 0)
    _, axis, _, _ = sample(SECTIONS, he)
    # The two halves share the top and bottom of the elliptical armscye.
    edge_d = axis+side*(53 if front else 51)*sweep
    edge_x, = sample([(0,86), (.10,90 if front else 89.2), (.20,103 if front else 99),
                      (.34,102 if front else 106), (.52,98 if front else 107),
                      (.71,104 if front else 110), (.87,106.8 if front else 109.5),
                      (1,105.6)], t)
    start[..., 1] += (edge_d-start[:, -1:, 1])*abs(u)**4
    width = mix(abs(u)**2, abs(u)**3, ease((t-.20)/.34))
    start[..., 0] += (edge_x-start[:, -1:, 0])*width*np.sign(u)
    round_top = edge_x*sin(a)/cos(cut)-2.7*u*(1-u**2)
    start[..., 0] = mix(round_top, start[..., 0], ease((t-.13)/.30))
    # Roll from a low fitted collar down to the deck without moving the gorget.
    v, arc = grid(16, 161)
    arc = (arc-.5)*pi
    s, c = sin(arc), cos(arc)
    rise = 1-magnitude(s, .034)/magnitude(1., .034)
    collar = xyz((50+10*v)*s, -6+side*((62+16*v) if front else (55+7*v))*c,
                 250.5+21.3*v+((16.6+6.7*v)*c+rise**2.15*(12.6+1.3*v) if front else
                                -(13.8+5.5*v)*c+(1.8+4.5*v)*c**2))
    f = np.linspace(0, 1, 23)[1:-1, None, None]
    deck = mix(collar[-1:], start[:1], f)
    deck[..., 2] += 2.6*sin(pi*f[..., 0])*s**4
    top = len(collar)+len(deck)
    v = np.linspace(0, 1, 27)[1:, None]
    bottom = point(arc, mix(h[-1:], breast_hem(arc, front), v), front, (9.8 if front else (1.9+7.9*abs(s)**3))*v**1.54)
    if front:
        bottom[..., 0] -= 6.6*s**3*ease(c/.37)*v**1.62
    p = np.concatenate((collar, deck, start, bottom))
    # Fair the deck and the transition to the abdomen in both surface directions.
    row = np.arange(len(p))[:, None]
    weight = .22*ease((row-len(collar)+1)/6)*ease((len(p)-1-row)/9)
    for j in range(50):
        w = weight if j<10 else weight*(exp(-((row-top)/10)**2)+.40*exp(-((row-top-100)/13)**2))
        p[1:-1] += w[1:-1, :, None]*(p[2:]+p[:-2]-2*p[1:-1])
    smooth = .21*ease((row-len(collar)+1)/9)*ease((len(p)-1-row)/17)
    fair_surface(p, smooth[1:-1], 90)
    # Fair the short roll at the base of the armhole into the waist.
    relax = .207*ease((row-top-52)/34)*ease((len(p)-1-row)/16)*ease((abs(u)-.25)/.36)
    fair_surface(p, relax[1:-1, 1:-1], 100)
    # Recover a clean keel from the V of the collar to the plackart.
    keel = exp(-magnitude(p[..., 0], 1.45)/9.5)
    relief = ease((row-len(collar)+1)/16)*ease((len(p)-1-row)/21)
    p[..., 1] += (4.1 if front else -2.8)*keel*relief
    joint = (row[:, 0]<=top-3) | (row[:, 0]>=top+len(t)+1)
    # Smooth the shoulder and underarm turn without displacing the split.
    left = p[:, -1, 1]
    seam = np.r_[np.full(len(collar), -6.), -6-3*ease(f[:, 0, 0]/.67),
                 axis[:, 0], sample(SECTIONS, bottom[:, -1, 2])[1]]
    delta = np.where(joint, seam-left, 0.)
    p[..., 1] += delta[:, None]*abs(u)**6
    plate = shell(suit, name+' plate', p, front, 2.65, joint)
    suit.edge(plate, name+' collar lip', 0, 3.95, metal=1)
    suit.edge(plate, name+' collar seat', (len(collar)-1)/(len(p)-1), 5.26, metal=1)
    width = 5.65-3.0*ease((abs(s.ravel())-.99)/.01)
    if front:
        for sign, side in ((1, 'L'), (-1, 'R')):
            rivet(suit, plate, name+' side pin.'+side, .5+sign*.457, .915, 3.76)
    else:
        width *= .34+.66*ease(abs(s.ravel())/.62)
    suit.edge(plate, name+' rim', 1, width, metal=1)
    arm_roll(suit, plate, name, front, top)
    wing_planes(suit, plate, name, front)
    return plate


def lames(suit):
    """Lay each upper margin under the previous plate and taper at the side."""
    v, u = grid(51, 193)
    u = 2*u-1
    for front, half in ((True, 'Abdominal'), (False, 'Lumbar')):
        for j in (1, 2, 3):
            if front:
                end = (11.0, 10.88, 11.24)[j-1]-.6*sin(pi*v)
                end += (1.06, .88, 1.09)[j-1]*v**2.7
                arc = u*end
            else:
                end = (12.67, 12.48, 12.38)[j-1]-(.16 if j==1 else .19)*sin(pi*v)
                arc = np.where(u<0, -1, 1)*(20-abs(u)*(20-end))
            level = mix(j-1-.165, j, v)
            a = abs(arc)
            # Recess the hidden edge. Keep the exposed plate seated on the loft.
            inset = -(7.65 if j==1 else 5.7)*(1-v)**1.3
            if j==1 and not front:
                inset = inset + 2.83*ease((a-16)/3.9)*(1-v)
            p = waist(arc, level, inset)
            # Keep the overlap on the rear flank close to the returning tip.
            if not front:
                bulge = ease((3-level)/.89)*ease(level/.72)*ease((level+.08)/.37)
                p[..., 0] += np.sign(arc)*5.45*ease((14.4-a)/2.45)*bulge
                if j==1:
                    p[..., 1] += 6.1*ease((17-a)/4.25)*(1-v)**2
                if j==3:
                    p[..., 1] += .88*sin(pi*a/10)**2*ease((.70-v)/.43)
            if j==3:
                # Round the front and rear corners clear of the existing belt.
                p[..., 1] += (4.1 if front else -2.7)*sin(pi*a/10)**2*ease(v/.78)*ease(abs(a-12.34)/2.44)
                if front:
                    p[..., 1] += 2.1*exp(-((a-2.45)/2.6)**2)*ease(v/.61)
                    p[..., 0] += 1.45*np.sign(arc)*exp(-((a-6.6)/1.8)**2)*ease(v/.75)
            elif front:
                # Turn the front tips under the backplates only near the split.
                s = np.maximum(0., (a-9.55)/(2.51 if j==1 else 2.21))
                p[..., 2] -= (12.4 if j==1 else 12.75)*s**2.9*v
                p[..., 1] -= (5.55 if j==1 else 4.25)*s**2.15*v
                p[..., 0] += np.sign(arc)*(-4.45 if j==1 else -8.0)*s**3.55*v
            ridge = exp(-magnitude(p[..., 0], 2.3)/9)
            lift = (2.35, 2.35, .93)[j-1] if front else -1.2
            p[..., 1] += lift*ridge*ease(v/.79)
            name = f'{half} lame {j}'
            plate = shell(suit, name, p, front, 2.05)
            line = 5.85-(3.85 if j<3 else .39)*ease((abs(u.ravel())-.88)/.12)
            if not front and j<3:
                line *= (.52+.48*ease(abs(u.ravel())/.54))*(1-.7*ease((abs(u.ravel())-.6)/.39))
            suit.edge(plate, name+' roll', width=line, metal=1)
            for sign, side in ((1, 'L'), (-1, 'R')):
                suit.line(plate, name+' return.'+side, .5+.5*sign,
                          np.linspace(.105, .902, 52), 2.45, rim=True, fade=.085)
                margin = (.13, .132, .128)[j-1] if front else .198
                rivet(suit, plate, name+' pivot.'+side, .5+(.5-margin)*sign,
                      .57 if front else .65, 3.95 if front else 3.65, 1 if front else .68)


def lining(suit):
    v, u = grid(91, 192, True)
    a = (u-.5)*2*pi
    h = 306+v*198
    cut = np.minimum(abs(a), pi-abs(a))*np.sign(a)
    inset = -5.2-15.6*ease((h-384)/39)-19*ease((439-h)/58)-3*ease((335-h)/26)
    p = np.where((cos(a)>0)[..., None], point(cut, h, True, inset), point(cut, h, False, inset))
    p[..., 1] -= (18-5*ease((335-h)/22))*np.minimum(cos(a), 0)**2*ease((428-h)/43)
    # Follow the centre of the armhole with a shallow seam on the inset.
    x, d, z = np.moveaxis(p, -1, 0)
    line = sample(SECTIONS, z)[1]+3*np.sin((z-280)/40)
    seam = exp(-((d-line)/2.8)**2)*ease((z-280)/39)*ease((426-z)/16)
    p[..., 0] -= np.sign(x)*1.4*seam
    shoulder = xyz(48.6*sin(a), -4+59*cos(a), 276+26*np.maximum(0, cos(a))**2)
    t = np.linspace(0, 1, 15, endpoint=False)[:, None, None]
    p = np.concatenate((mix(shoulder, p[:1], t), p))
    for _ in range(18):
        p[1:25] += .22*(p[:24]+p[2:26]-2*p[1:25])
    suit.plate('Recessed doublet', p, 2, face=2, edge=2, back=2, role='lining')
    # A single inset per side behind all three overlapping blades.
    t, r = grid(98, 70)
    arc = 9.45 + 3.71*r
    level = mix(-.11, 2.992, t)
    offset = -10.6-6.6*ease((.69-level)/.69)+5.5*ease((level-2.1)/.48)+1.6*ease((level-2.91)/.08)
    p = waist(arc, level, offset)
    p[..., 1] += 5.1*ease((arc-11.6)/1.65)*ease((.55-level)/.64)
    for sign, side in ((1, 'L'), (-1, 'R')):
        panel = p*np.array([sign, 1, 1])
        suit.plate('Leather gusset.'+side, panel, 1.05, face=4, edge=4, back=2,
                   wrap=False, reverse=sign<0, role='lining')


def clay(label, value, roughness):
    material = bpy.data.materials.new(label)
    material.use_nodes = True
    bsdf = next(n for n in material.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
    material.diffuse_color = (value, value, value, 1)
    material.roughness = roughness
    bsdf.inputs['Base Color'].default_value = material.diffuse_color
    bsdf.inputs['Roughness'].default_value = roughness
    return material


def build():
    parent_sha = 'e60a61f3aea6a573615703ab7bb860996605277044ef30cdf60652dc87665eac'
    if not bpy.app.background or sha256(PARENT.read_bytes()).hexdigest() != parent_sha:
        raise ValueError('Expected the pinned V5 studio in background Blender')
    bpy.ops.wm.open_mainfile(filepath=str(PARENT), load_ui=False, use_scripts=False)
    group = bpy.data.collections[GROUP]
    for obj in list(group.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.collections.remove(group)
    bpy.data.orphans_purge(do_recursive=True)
    gray = clay('Clay | shell', .19, .29)
    edge = clay('Clay | turn', .255, .31)
    lining_mat = clay('Clay | recess', .050, .76)
    gusset = clay('Clay | side inset', .047, .78)
    suit = Armor(2, [gray, edge, lining_mat, gray, gusset])
    suit.begin(GROUP)
    for front in (True, False):
        body(suit, front)
    lames(suit)
    lining(suit)
    scene = bpy.context.scene
    scene.name = 'Ashen Dawn | Morning Wings'
    scene['review'] = 'Cuirass B | clay | rest | unapproved'
    scene['design'] = 'cuirass_b/572ce2c4c9e096a5a9c7'
    scene['studio_parent'] = 'ashen_dawn/cuirass/v5'
    # Preserve the front render camera. Open the saved file on the rounded break.
    for area in bpy.context.screen.areas:
        if area.type != 'VIEW_3D':
            continue
        space = area.spaces.active
        space.shading.type = 'SOLID'
        space.shading.color_type = 'MATERIAL'
        space.overlay.show_overlays = False
        space.clip_start = .001
        view = space.region_3d
        view.view_location = (0, -.019, 1.098)
        view.view_rotation = Vector(AXES['Detail']).to_track_quat('Z', 'Y')
        view.view_distance = .67
        view.view_perspective = 'ORTHO'
    bpy.context.view_layer.update()
    return suit.group


if __name__ == '__main__':
    output = Path(sys.argv[sys.argv.index('--')+1]).resolve()
    if output.exists() or output.suffix != '.blend':
        raise ValueError('Choose a fresh .blend path')
    build()
    bpy.ops.wm.save_as_mainfile(filepath=str(output), compress=True)
