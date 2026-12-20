"""Swept crown and cheek guards for the Morning Wings clay fittings."""
from math import pi

import numpy as np
from numpy import cos, sin

from ashen_dawn_form import ease, grid, mix, normal, sample, unit, xyz


def helmet(suit):
    suit.begin('01   Helm')
    t, u = grid(121, 193)
    # Row parameter, heights at lip, temple and nape, half-width, aperture,
    # front extent, rear extent. The tip rises behind the centre of the head.
    tip = -66 if suit.detail else -59
    brow, temple, back, w, gap, lip, nape = sample([
        (0, 3, 3, 3, .64, 0, tip+2, tip),
        (.047, 11, 14, 14, 5.5, 0, -30, -51),
        (.106, 22, 26, 25, 13, 0, 5, -42),
        (.173, 39, 39, 37, 26, 0, 46, -43),
        (.240, 59, 54, 50, 41, 0, 85, -57),
        (.300, 78, 68, 62, 52, 0, 115, -67),
        (.350, 90, 77, 73, 58, 11, 107, -72),
        (.433, 105, 91, 90, 64.8, 33, 85, -77),
        (.551, 126, 114, 115, 69, 51, 72, -76.5),
        (.630, 148, 131, 133, 68.6, 53.5, 69, -72),
        (.728, 167, 150, 156, 65, 44, 70, -66),
        (.816, 186, 163, 177, 64, 38, 74, -64),
        (.930, 217, 176, 204, 67, 26.5, 86, -68),
        (1, 237, 187, 222, 72.7, 18, 98, -73),
    ], t)
    angle = np.arcsin(np.where(t <= .30, 0, gap/w))
    a = angle+(2*pi-2*angle)*u
    s, c = sin(a), cos(a)
    face = np.maximum(c, 0)/cos(angle)
    rear = np.maximum(-c, 0)
    # A single continuous crown above the brow, widening into the cheek turns.
    reach, = sample([(0, tip+2), (.047, -38), (.106, -7), (.173, 25), (.24, 60),
                     (.30, 83), (.45, 101), (.55, 107), (.7, 101), (1, 105)], t)
    projected = mix(nape, reach, (1+cos(angle))*.5)
    d = mix(nape, reach, (1+c)*.5)+(lip-projected)*face**(1.27+9*ease((.644-t)/.308))
    d += (1.85*face**7-3.6*rear**12)*sin(pi*t)
    z = temple+(brow-temple)*face**2.25+(back-temple)*rear**2.8
    z -= 18*abs(s)*(1-abs(s))*rear*t**3
    if suit.detail:
        z -= 3.1*s**4*t**3
        d += 2.1*(rear**4-rear**12)*ease((t-.57)/.33)
    p = xyz(w*s, d, z)
    # Keep the brow shared. Fair the transitions between the measured sections
    # without smoothing away the cutout edge, tip or swept cheek ends.
    weight = (ease(np.minimum(u, 1-u)*22)*ease(t*8)*ease((1-t)*7))[..., None]
    for _ in range(34):
        p += weight*.20*(np.roll(p, 1, 0)+np.roll(p, -1, 0)
                         +np.roll(p, 1, 1)+np.roll(p, -1, 1)-4*p)
    wall = .27+1.91*ease(t/.143)
    n = normal(p, False)
    n[:37, 0] = n[:37, -1] = unit(n[:37, 0]+n[:37, -1])
    inside = p-n*wall[..., None]
    limit = abs(p[..., 0])*.42
    inside[..., 0] = p[..., 0]-np.clip(n[..., 0]*wall, -limit, limit)
    cap = suit.plate('Open helm', p, wall, wrap=False, join=37, inner=inside)

    v = np.linspace(.009, .297, 87)
    suit.line(cap, 'Brow keel', 0, v, .58+2.34*ease(v/.115), height=.95)
    v = np.linspace(.304, .98, 151)
    for k in (0, 1):
        suit.line(cap, f'Visor rim {k}', k, v, 2.54+.47*v, height=1.14, fade=.031)
    suit.edge(cap, 'Nape return', width=2.91)
    v = np.linspace(.028, .987, 136)
    suit.line(cap, 'Rear crest', .5, v, .59+2.60*ease(v/.32), height=1.24, fade=.075)
    if suit.detail:
        for sign in (-1, 1):
            v = np.linspace(0, 1, 124)
            arc = .061+.137*sin(pi*v)**1.55
            suit.sweep(cap, f'Occipital leaf {sign}', .5+sign*arc, .159+.793*v,
                       5.9+.8*v, .93+.14*v, fade=.31)
            x = .076+.172*v**1.48
            suit.sweep(cap, f'Cheek blade {sign}', .5+sign*(.5-x), .91-.612*v,
                       6.7-3*v, 1.16-.42*v, fade=.24)
            x = .032+.132*v**1.8
            suit.line(cap, f'Temple border {sign}', .5+sign*(.5-x), .815-.475*v, 1.26,
                      height=.48, metal=7, fade=.168)
    t, u = grid(70, 96, True)
    h = 78+236*t
    w, d, r = sample([(78, 36, 6, 48), (115, 54, 8, 60), (146, 57, 5, 56),
                      (183, 53, 5, 57), (210, 47, 2, 57), (240, 44, -2, 50),
                      (278, 43, -4, 46), (314, 47, -2, 53)], h)
    c = cos(2*pi*u)
    veil = 13*ease((h-157)/64)*ease((255-h)/33)*np.maximum(c, 0)**1.8
    suit.solid('Visor veil', xyz(w*sin(2*pi*u), d+r*c+veil, h), 6)
