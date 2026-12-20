"""Fitted cuisses and joint plates. Keep the leg_l pivot and knee clearances."""
from math import pi

import numpy as np
from numpy import cos, exp, sin

from ashen_dawn_form import ease, grid, guides, mix, sample, xyz


def cuisses(suit):
    suit.begin('07   Cuisse', 'L')
    source = guides('leg_l', ['Ashen | Cuisse.L'])['Ashen | Cuisse.L']
    p = source.reshape(214, 160, 3)[5:102].copy()
    t, u = grid(97, 160, True)
    a = (u-.5)*2*pi
    s, c = sin(a), cos(a)
    root = ease((.41-t)/.41)
    inner = np.maximum(-s, 0)
    rear = np.maximum(-c, 0)
    x, d, h = np.moveaxis(p, -1, 0)
    h += mix(-8, 8, t)-root*(43-24*np.maximum(s, 0)**2)
    x -= root*10*np.maximum(s, 0)**1.5+3.8*inner**3*ease((.6-t)/.45)
    h -= 58*root*inner**.68*ease(c/.53)
    # Tuck the open upper corners behind the plackart rather than leaving
    # a hole between the hip leaves and the leading edge of the thigh.
    h -= (33 if suit.detail else 30)*exp(-((u-.427)/.057)**4)*ease((.295-t)/.295)
    d -= 7.7*exp(-((u-.457)/.051)**2)*ease((.211-t)/.211)
    h += 24*rear**1.3*ease((t-.56)/.44)+6*np.maximum(c, 0)**4*ease((t-.7)/.3)
    d += 2*rear**1.4*ease((t-.52)/.48)
    x -= 3.24*s*sin(pi*t)**2
    # A single uninterrupted convex face. Fair the guide without pinching
    # separate ridges into the metal at every decorative sweep.
    mask = (ease(t/.07)*ease((1-t)/.13))[..., None]
    for _ in range(27):
        p += .198*mask*(np.roll(p,1,0)+np.roll(p,-1,0)+np.roll(p,1,1)+np.roll(p,-1,1)-4*p)
    if suit.detail:
        d += 2.3*np.maximum(c,0)**10*sin(pi*t)**2
        x += 1.7*np.maximum(s,0)**3*sin(pi*t)**2
    plate = suit.plate('Thigh shell', p, 2.54)
    suit.edge(plate, 'Hip return', 0, 2.43)
    suit.edge(plate, 'Knee arch', 1, 3.62)
    if suit.detail:
        suit.edge(plate, 'Knee arch fillet', .969, 1.13, height=.43, metal=7)
    v = np.linspace(0, 1, 122)
    for sign in (-1, 1):
        for j, (top, end, start, finish) in enumerate([
                (.156, .031, .065, .942), (.222, .073, .084, .908),
                (.284, .126, .175, .910), (.319, .188, .358, .927)]):
            if not suit.detail and j%2:
                continue
            y = mix(start, finish, v)
            x = .5+sign*mix(top, end, v+.046*sin(pi*v))
            suit.sweep(plate, f'Thigh sweep {sign} {j}', x, y,
                       1.9+1.62*sin(pi*v), .72, fade=.136)
        for j in range(3 if suit.detail else 2):
            y = mix(.111+.125*j, .952-.034*j, v)
            x = sign*(.029+.044*j+.102*v**1.38)
            suit.line(plate, f'Rear sweep {sign} {j}', x, y, 1.72, height=.68, fade=.102)
    t, u = grid(42, 80, True)
    a = 2*pi*u
    h = 666+161*t
    x, w, d = sample([(666, 58, 53, 56), (687, 63, 54, 57),
                      (709, 67, 53, 60), (738, 77, 56, 65), (827, 92, 55, 66)], h)
    suit.solid('Thigh lining', xyz(x+w*sin(a), 8+d*cos(a), h), 5)
    suit.mirror()


def knees(suit):
    suit.begin('08   Knee', 'L')
    source = guides('leg_l', ['Ashen | Poleyn.L', 'Ashen | Lower lame.L'])
    t, u = grid(85, 97)
    q = 2*u-1
    r = (np.sqrt(q*q+.0016)-.04)/.9608
    for lower, name in enumerate(source):
        old = source[name].reshape(2, 101, 97, 3)[0]
        top, bottom = old[[0, -1], :, 2]
        if lower:
            label = 'Lame'
            h = mix(top+3, bottom-1, t)
            w = 42+3*t
            d = 23+(50-10*t)*cos(1.48*q)+2.2*(1-r)**4
            lap = exp(-((q+.334)/.306)**2)*ease((t-.23)/.77)
            h += 8.5*lap-4.8*t**2*(1-r)
            d += 6.7*lap-3.32*t**2*(1-r)**1.4
        else:
            label = 'Kneecap'
            bow = sin(pi*t)**1.41
            tuck = (1-t)**3*cos(q*pi/2)**4
            h = mix(top-11*(1-r), bottom, t)+2.6*tuck
            h -= 2.5*r**2*(1-t)**2
            w = 49+4*bow-2*t-8*(1-t)**6
            d = 22+(57+13*bow)*cos(q*1.42)+4.9*(1-r)**6
            d -= 13*(1-t)**6*cos(q*1.4)+6.8*tuck
            d -= (12.12 if suit.detail else 9.6)*r**3.86*sin(pi*t)**1.02
            d -= (8.45 if suit.detail else 6.6)*(1-r)**1.1*t**3
            if suit.detail:
                d += 2.23*sin(pi*t)*cos(q*1.42)**3
                h += 1.85*(1-r)**3*t**2
        p = xyz(101+.049*(h-977)+w*sin(1.54*q), d, h)
        shell = suit.plate(label, p, 2.15, wrap=False)
        suit.edge(shell, label+' brow', 0, 2.71)
        suit.edge(shell, label+' point', 1, 3.09)
        if not lower:
            v = np.linspace(.039, .955, 110)
            suit.sweep(shell, 'Knee ridge', .5, v, 2.95+2.33*sin(pi*v), 1.05, fade=.106)
            if suit.detail:
                for side in (-1, 1):
                    suit.line(shell, f'Cap facet {side}', .5+side*(.065+.402*v),
                              .075+.272*v**1.05, 1.26, height=.47, metal=7, fade=.137)
        elif suit.detail:
            suit.edge(shell, 'Lame fillet', .837, 1.08, height=.43, metal=7)
    t, u = grid(225, 112, True)
    a = (u-.5)*2*pi
    h = 903+226*t
    x, d, w, depth = sample([(903, 98, 6, 38, 37), (962, 100, 4, 41, 39),
                             (987, 102, 5, 43.8, 47), (1025, 101, 1, 37, 44),
                             (1044, 103, 0, 35, 42), (1088, 104, -6, 37, 42),
                             (1129, 107, -10, 40, 45)], h)
    joint = ease((h-967)/42)*ease((1090-h)/44)
    p = xyz(x+w*sin(a), d+(depth+6.45*joint*np.maximum(cos(a), 0)**2)*cos(a), h)
    lower = exp(-((h-1063)/36)**2)
    front = ease((p[..., 1]+5)/34)*lower
    rear = ease((4-p[..., 1])/36)*lower
    p[..., 0] -= (p[..., 0]-104)*(6/35)*front
    p[..., 1] += 11*rear-7*front
    # Flexible returns across the back of the joint. The two contours share
    # the actual gusset vertices so they bend with it in the 0-90 degree test.
    rear = np.maximum(-cos(a), 0)
    arc = np.sqrt(sin(a)**2+.008)-.08944
    field = ease((rear-.075)/.73)
    support = 1.48*ease((h-958)/24)*ease((1105-h)/24)
    depth = support*field
    if suit.detail:
        for contour in (991+15*arc, 1035-13*arc):
            delta = h-contour
            depth += field*(1.36*exp(-((delta+2.3)/2.38)**2)-1.18*exp(-((delta-1)/1.87)**2))
    p[..., 1] -= depth
    p[..., 0] += 2.6*sin(a)**5*ease((h-992)/32)*ease((1108-h)/34)
    suit.solid('Knee gusset', p, 5)
    suit.mirror()
