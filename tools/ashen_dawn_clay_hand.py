"""Close-fitting articulated hand plates with an opposed thumb and staggered scales."""
from math import pi

import numpy as np
from numpy import cos, sin

from ashen_dawn_form import ease, grid, mix, sample, xyz
from ashen_dawn_upper import digit


def scales(suit, hand, small):
    count = 3 if small else 4
    t, u = grid(33, 37)
    q = 2*u-1
    r = (np.sqrt(q*q+.0025)-.05)/.95125
    for k in range(count):
        center = .75+(k-.5*(count-1))*.096
        if small:
            x = center+.045*q
            v = mix(.229+.102*r, .599-.221*r, t)
            rise = 1.76
        else:
            x = center+.046*q
            v = mix(.446+.211*r, .957-.151*r, t)
            rise = 4.1 if suit.detail else 3.4
        p, n = hand.at(x, v)
        # The faceted top spans a full phalanx. Its hidden back is seated on
        # the hand, so neither row floats free when viewed from underneath.
        z = .44+rise*(1-r)**1.12*sin(pi*t)**1.1
        label = ('Dorsal scale ' if small else 'Knuckle ')+str(k+1)
        scale = suit.plate(label, p+n*z[..., None], 1.11, inner=p-.39*n,
                           wrap=False, seat=hand, role='mount')
        suit.edge(scale, label+' hem', 1, 1.05 if small else 1.12, height=.41)
        if suit.detail and not small:
            v = np.linspace(.121, .884, 55)
            suit.line(scale, label+' ridge', .5, v, .76, height=.27, fade=.18, metal=7)


def hands(suit):
    suit.begin('13   Gauntlet', 'L')
    t, u = grid(54, 96, True)
    a = (u-.5)*2*pi
    h = 708.4+t*76.6
    x, y, w, d = sample([(708, 278, -3, 13, 17), (731, 286, 2, 16, 25),
                          (758, 292, 7, 18.5, 34), (785, 299, 11, 14.1, 38.7)], h)
    suit.solid('Glove', xyz(x+w*sin(a), y+d*cos(a), h), 5)
    t, u = grid(61, 144, True)
    a = (u-.5)*2*pi
    s, c = sin(a), cos(a)
    h = mix(726+6*s+4.9*c*c, 783+11.1*np.maximum(s, 0)**2, t)
    x, y, w, d = sample([(717, 282, -2, 18, 24), (737, 287, 2, 22, 33),
                          (759, 293, 7, 23.2, 40.4), (782, 298, 11, 23.4, 44.5),
                          (798, 300, 12, 21.6, 45.3)], h)
    w += (1.7 if suit.detail else .93)*np.maximum(s, 0)**2*sin(pi*t)**2
    plate = suit.plate('Metacarpal', xyz(x+w*s, y+d*c, h), 1.53)
    suit.edge(plate, 'Glove roll', 1, 1.93)
    scales(suit, plate, False)
    if suit.detail:
        scales(suit, plate, True)
        for sign in (-1, 1):
            v = np.linspace(.245, .918, 83)
            suit.line(plate, f'Palm return {sign}', .75+sign*(.198+.087*v**1.59),
                      v, 1.24, height=.49, fade=.119)
    t, u = grid(29, 44, True)
    x, d, w, r = sample([(0, 278.9, 34, 3.6, 3.5), (.25, 275, 37, 11.35, 6.8),
                          (.62, 271, 40, 13.5, 10.1), (1, 267, 40, 10.85, 10.86)], t)
    socket = xyz(x+w*sin(2*pi*u), d+r*cos(2*pi*u), 734.7+13.18*t)
    suit.solid('Thumb saddle', socket, 0, 'mount', plate)
    # A relaxed hand, with the ulnar digits curled slightly further in than
    # the index. Keep all five roots in their original registration.
    paths = [
        ('Thumb', 9.65, [(0, 267, 40, 748), (.31, 256, 46, 767),
                         (.68, 251, 54, 792), (1, 255, 62, 815)]),
        ('Index', 8.79, [(0, 293, 41, 785.5), (.39, 299, 44, 813),
                         (.72, 291, 50, 837), (1, 272, 57, 855)]),
        ('Middle', 9.08, [(0, 300, 21, 785.5), (.39, 305, 22, 816),
                          (.72, 297, 30, 844), (1, 274, 38, 864)]),
        ('Ring', 8.83, [(0, 302, 1, 785.5), (.39, 306, 1, 814),
                        (.72, 298, 9, 841), (1, 276, 17, 860)]),
        ('Little', 7.86, [(0, 301, -18, 785.5), (.39, 304, -19, 810),
                          (.72, 296, -12, 832), (1, 278, -4, 848)]),
    ]
    for index, (name, radius, path) in enumerate(paths):
        if suit.detail:
            path = [(t, x+(4 if index == 0 else -4-.4*index)*ease((t-.42)/.58),
                     d, h-1.88*ease((t-.69)/.31)) for t, x, d, h in path]
        digit(suit, index, name, path, radius)
    suit.mirror()
