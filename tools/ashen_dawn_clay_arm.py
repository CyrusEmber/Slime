"""Smooth articulated arm harness fitted between the new pauldrons and gloves."""
from math import pi

import numpy as np
from numpy import cos, exp, sin

from ashen_dawn_form import ease, grid, mix, sample, xyz
from ashen_dawn_upper import sleeve


def upper_arms(suit):
    suit.begin('05   Rerebrace', 'L')
    t, u = grid(49, 144, True)
    a = (u-.5)*2*pi
    s, c = sin(a), cos(a)
    prev = 325-18*s-5*c*c
    for j, level in enumerate((419, 457, 493)):
        low = level+(14-1.9*j)*s-(10.4 if suit.detail else 8.4)*c*c
        h = mix(prev-(12 if j else 0), low, t)
        stand = mix(1.35, 8.7+.8*j, t)
        if suit.detail:
            stand = stand+1.65*t**4+1.32*exp(-4.3*c*c)*sin(pi*t)**2
        shell = suit.plate(f'Upper lame {j+1}', sleeve(a, h, stand), 2.18)
        suit.edge(shell, f'Upper roll {j+1}', width=3.07)
        if suit.detail:
            suit.edge(shell, f'Upper fillet {j+1}', .948 if not j else .889, 1.08, height=.43, metal=7)
            if not j:
                v = np.linspace(.279, .899, 102)
                for side in (-1, 1):
                    suit.sweep(shell, f'Deltoid leaf {side}', .75+side*(.048+.132*v**1.34),
                               v, 4.68-v, .86, fade=.24)
        prev = low
    # A relaxed inner sleeve and a separate rounded gusset in the armhole.
    # Keep the elbow free of the periodic ripples in the older glove liner.
    t, u = grid(145, 96, True)
    a = (u-.5)*2*pi
    h = 278+430*t
    tuck = 4.25+6*ease((338-h)/33)+3*ease((h-704)/20)
    p = sleeve(a, h, -tuck+1.68*exp(-((h-512)/20)**2))
    inner, outer, center, span = sample([
        (278, 89, 139, -11, 15), (288, 92, 161, -15, 30),
        (301, 99, 182, -20, 33), (312, 108, 187, -21, 36),
        (326, 117, 194, -22, 39), (334, 126, 198, -24, 40),
        (342, 138, 200, -25, 42), (356, 142, 205, -25, 43),
    ], np.minimum(h, 356))
    seam = xyz(mix(inner, outer, .5+.5*sin(a)), center+span*cos(a), h)
    suit.solid('Sleeve and elbow', mix(seam, p, ease((h-313)/33)[..., None]), 5)
    t, u = grid(62, 88, True)
    a = (u-.5)*2*pi
    h = 301+124*t
    inner, outer, mid, radius = sample([
        (301, 89, 95, -9, 16), (319, 90, 109, -11, 27),
        (335, 94, 123, -12, 36), (350, 95, 129, -16, 40),
        (369, 97, 131, -15, 39), (386, 99, 135, -13, 34),
        (402, 110, 139, -12, 29), (413, 117, 142, -11, 25),
        (425, 135, 145, -12, 13)], h)
    cap = np.sqrt(.018+.982*ease(t/.16)*ease((1-t)/.15))
    x = mix(inner, outer, .5+.5*sin(a)*cap)
    suit.solid('Armhole gusset', xyz(x, mid+radius*cos(a)*cap, h), 5)
    suit.mirror()


def forearms(suit):
    suit.begin('12   Vambrace', 'L')
    t, u = grid(43, 97)
    for j, (top, end) in enumerate([(533, 579), (565, 622), (608, 708)]):
        stop = -.786 if not j else .070
        a = pi+stop+(pi-2*stop)*u
        h = mix(top, end, t)+(6+5.5*j)*cos(a)**2
        if suit.detail:
            h -= 4.5*sin(pi*u)**3*(1-t)
        edge = ease((sin(a)+.103)/.68)
        stand = mix(.35, 5.7 if j < 2 else 1.9, t)
        p = sleeve(a, h, stand*(1-.83*edge)-.48*ease((cos(a)**2-.65)/.3)*t)
        shell = suit.plate(f'Inner lame {j+1}', p, 1.81, wrap=False)
        if j != 2:
            suit.edge(shell, f'Elbow roll {j+1}', width=2.63)
        if not j:
            suit.edge(shell, 'Elbow return', 0, 2.19)
    t, u = grid(97, 145)
    a = -.443+(pi+.886)*u
    q = 2*u-1
    r = (np.sqrt(q*q+.0016)-.04)/.9608
    # Retain a single fair outer wall. Wings are shallow independent reliefs,
    # not alternating ridges and dents in the bracer.
    h = mix(509+74*r**.98, 710-5*r, t)
    swell = 7.2+3.68*ease((r-.57)/.32)+2.1*exp(-r*7)
    swell = swell-4.26*ease((h-645)/46)+1.54*sin(t*pi)**2
    swell -= 1.54*ease((h-636)/19)*ease((r-.60)/.29)*ease((700-h)/28)
    if suit.detail:
        swell += (1.7*exp(-r*4.4)-1.2*r)*sin(pi*t)
    # Return the underside into the two recesses between the elbow rolls.
    gap = 2.41*ease((h-587)/8)*ease((631-h)/24)+2.86*ease((h-637)/10)*ease((678-h)/24)
    wall = 2.28+(.94+gap)*ease((r-.847)/.153)
    shell = suit.plate('Winged bracer', sleeve(a, h, swell), wall, wrap=False)
    suit.edge(shell, 'Elbow point', 0, 3.02)
    y = np.linspace(0, 1, 118)
    paths = [(.045, .453, .077), (.187, .691, .128),
             (.338, .847, .212), (.522, .924, .354)]
    for sign in (-1, 1):
        for j, (top, end, target) in enumerate(paths):
            if not suit.detail and j in (1, 3):
                continue
            s = mix(.025, 1-target, 1-(1-y)**1.85)
            u = .5+.5*sign*s
            v = mix(top, end, y)
            if suit.detail:
                suit.sweep(shell, f'Wing bevel {sign} {j+1}', u, v,
                           2.18+3.41*sin(pi*y)**1.3, .76+.39*sin(pi*y), fade=.125)
            else:
                suit.line(shell, f'Wing rail {sign} {j+1}', u, v, 1.94, fade=.11)
        v = np.linspace(.014, .966, 122)
        suit.line(shell, f'Wing turn {sign}', .5+sign*.499, v, 2.45, fade=.036)
    t, u = grid(55, 144, True)
    a = (u-.5)*2*pi
    s, c = sin(a), cos(a)
    outer = np.maximum(s, 0)
    h = mix(687-36*outer**2.76, 726+14*s+6*c**2, t)
    stand = mix(12.45, 14.3, t)+8*outer**5*(1-t)**3-2.1*sin(pi*t)
    if suit.detail:
        h -= 3.9*outer**8*(1-t)
        stand += 1.7*outer**6*(1-t)**3
    cuff = suit.plate('Flared cuff', sleeve(a, h, stand), 2.12)
    suit.edge(cuff, 'Cuff fold', 0, 3.07)
    suit.edge(cuff, 'Cuff return', 1, 2.86)
    if suit.detail:
        v = np.linspace(.055, .905, 97)
        for side in (-1, 1):
            suit.sweep(cuff, f'Wrist leaf {side}', .75+side*(.018+.302*v**1.54), v,
                       2.66+.44*sin(pi*v), .82, fade=.106)
    suit.mirror()
