"""Continuous sabaton sections following the arch, instep and toe of the same last."""
from math import pi

import numpy as np
from numpy import cos, exp, sin

from ashen_dawn_form import ease, grid, mix, normal, sample, xyz


def boots(armor):
    armor.begin('10   Sabaton', 'L')
    fine = armor.detail
    # A continuous last turns the foot slightly outward from the pinned ankle.
    last = [(1360, 5, -46, 21), (1392, 15, -53, 26), (1420, 32, -59, 30),
            (1446, 56, -65, 33), (1470, 82, -70, 35), (1484, 102, -73, 36),
            (1497, 128, -74, 37), (1505, 141, -74.5, 38), (1516, 148, -75, 39),
            (1529, 150.5, -75, 40)]

    def foot(angle, level, offset=0):
        s, c = sin(angle), cos(angle)
        front, rear, width = sample(last, level)
        reach = ease((level-1420)/100)
        depth = mix(rear, front, .5+.5*c)
        radius = width*(1+reach*(.53*c*c+.092*c-.059*exp(-((c+.3)/.31)**2)))
        ankle = 1-ease((level-1413)/31)
        x = 136-4*ankle+.125*(depth+18)+(radius+offset-3.9*ankle)*s
        d = depth+offset*c-3.1*ankle*np.maximum(c, 0)**2
        arch = 15*(1-ease((d+4)/80))
        h = level-arch*ease((level-1440)/89)
        return xyz(x, d, h)

    t, u = grid(85, 112, True)
    a = (u-.5)*2*pi
    last_p = foot(a, mix(1360, 1528.9, t), -2.18)
    armor.solid('Boot', last_p, 5, across=True)

    # The visible edge of each lame goes all the way down the side of
    # the foot. Its lower corners finish at the welt instead of hovering.
    cuts = [(0, 1388, 2.395), (1, 1424, 2.069), (2, 1455, 1.806),
            (3, 1477, 1.49), (4, 1495, 1.206), (5, 1527.2, .802)]

    def lateral(s):
        return s*(1.248-.248*s*s)

    t, u = grid(46, 145)
    q = 2*u-1
    for j in range(5):
        toe = j == 4
        station = mix(j-(.154 if j else 0), j+1, t)
        crest, span = sample(cuts, station)
        a = span*lateral(q)
        level = mix(crest, 1527.2, abs(q)**2.32)
        if toe:
            a = 1.249*lateral(q)
            level = mix(1491.5+30.75*abs(q)**2.32, 1527.35, t)
        p = foot(a, level, 1.35)
        if fine:
            p[..., 1] += (1.95 if toe else 1.26)*exp(-((q/.32)**2))*ease(t/.81)
            if not toe:
                p[..., 2] -= (1.4+.46*j)*sin(pi*q)**2*t
        if not toe:
            taper = ease((1-abs(q))/.20)[..., None]
            for _ in range(67 if fine else 46):
                p += .242*taper*(np.roll(p, 1, 1)+np.roll(p, -1, 1)-2*p)
        n = normal(p, False)
        stand = .55+((4.23-3.93*abs(q)**4)*ease(t/.84) if toe else 4.29*t**1.24)
        p += n*stand[..., None]
        if toe:
            # A single rounded toe, fair through the change of curvature over
            # the last. Keep both the hidden lap and the lower rim fixed.
            weight = (ease((1-abs(q))/.31)*ease(t/.16)*ease((1-t)/.16))[..., None]
            for _ in range(67):
                p += .193*weight*(np.roll(p, 1, 1)+np.roll(p, -1, 1)
                                  +np.roll(p, 1, 0)+np.roll(p, -1, 0)-4*p)
        if toe:
            p[..., 2] -= 2.2*exp(-((q/.48)**2))*sin(pi*t)**1.6
        p[..., 2] += .75*ease((level-1502)/24)
        label = 'Toe cap' if toe else f'Instep {j+1}'
        plate = armor.plate(label, p, 1.71, wrap=False)
        armor.edge(plate, label+' roll', width=2.21 if not toe else 1.8)
        if fine:
            if not toe:
                armor.edge(plate, label+' fillet', .848, .85, height=.34, metal=7)
            else:
                v = np.linspace(.187, .938, 70)
                armor.sweep(plate, 'Toe keel', .5, v, 2.35, .66, fade=.19)

    # The heel counter follows the first instep blade around the ankle.
    t, u = grid(55, 121)
    q = 2*u-1
    h = mix(1402+17*q*q, 1526.85, t)
    bound = 2.395*lateral(((h-1388)/(1527.2-1388))**(1/2.32))
    a = pi+(pi-bound-(.011 if fine else .018))*q
    rear = foot(a, h, 2.16+1.73*ease(t))
    if fine:
        rear[..., 1] -= 1.64*sin(pi*t)**2*exp(-((q/.24)**2))
        rear[..., 2] -= 4.51*exp(-abs(q)*5.7)*(1-t)**2
    rear[..., 2] += .95*ease((h-1490)/36)
    counter = armor.plate('Heel counter', rear, 1.6, wrap=False)
    armor.edge(counter, 'Counter hem', width=2.03)
    armor.edge(counter, 'Counter collar', 0, 2.46)
    if fine:
        q = np.linspace(.043, .967, 100)
        for side in (-1, 1):
            armor.line(counter, f'Heel return {side}', .5+side*.481, q, 1.52, fade=.094)
    for j in range(1+int(fine)):
        q = np.linspace(.046, .952, 113)
        armor.line(counter, f'Heel leaf {j}', q, .26+j*.316+.18*abs(2*q-1)**1.46,
                   1.76, fade=.11)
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
