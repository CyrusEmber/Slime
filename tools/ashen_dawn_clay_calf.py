"""Close the shin returns and fair the ankle without disturbing the leg pivot."""
from math import pi

import numpy as np
from numpy import exp, sin

import ashen_dawn_lower as forms
from ashen_dawn_form import ease, grid, unit


class Fittings:
    fine = True

    def __init__(self, suit):
        self.suit = suit
        self.begin = suit.begin
        self.mirror = suit.mirror

    def plate(self, name, p, wall, *, inner, **kw):
        v, u = grid(*p.shape[:2])
        # Both skins deform together. Bring the recessed return up under its
        # neighbour, fading this change out above the knee and at the boot.
        span = ease((v-.087)/.156)*ease((.89-v)/.15)
        outside = unit(p-inner)
        raised = abs(2*u-1)**4 if name == 'Calf' else (1-u)**4 if name != 'Shin' else 0
        seat = (1.87 if self.suit.detail else 1.6)*span*raised
        for layer in (p, inner):
            layer += outside*seat[..., None]
            x, d, h = np.moveaxis(layer, -1, 0)
            axis = 104+(h-1040)*.081
            belly = exp(-((h-1153)/95)**2)*ease((h-1065)/60)
            ankle = exp(-((h-1335)/67)**2)*ease((1395-h)/38)
            x += (x-axis)*(.037*belly-.047*ankle)
            d += 2.34*belly+2.4*ankle
            bridge = exp(-((x-axis)/29)**2)*ease((d-18)/30)
            d += (1.12+1.82*ease((h-1089)/38))*ease((1191-h)/81)*bridge
            if name in ('Inner', 'Outer'):
                lip = ease((u-.653)/.336)*ease((.24-v)/.24)
                d += (3.3 if name == 'Outer' else 2.47)*lip
                h += 2.17*lip
            if name == 'Inner':
                h -= 7.2*ease((u-.74)/.26)*ease((.184-v)/.184)
            if name == 'Calf':
                h += 2.7*ease((-d-17)/38)*ease((.256-v)/.256)
                x -= (x-102)*.055*ease((-d-22)/24)*ease((.185-v)/.185)
            if self.suit.detail:
                d += 1.82*exp(-((x-axis)/21)**2)*span*np.sign(d+21)
        skin = self.suit.plate(name, p, wall, inner=inner, **kw)
        if self.suit.detail and name == 'Calf':
            t = np.linspace(.083, .917, 148)
            self.suit.line(skin, 'Calf return', t, .021, 1.73, height=.69, fade=.063)
        return skin

    def line(self, skin, name, u, v, width, **kw):
        if name.endswith('keel'):
            return self.suit.line(skin, name, u, v, width, **kw)
        index = int(name.split()[-1])
        if not self.suit.detail:
            if index%2:
                return
            return self.suit.line(skin, name, u, v, width*.951, **kw)
        t = np.linspace(0, 1, len(u))
        return self.suit.sweep(skin, name, u, v, 1.72+2.63*sin(pi*t),
                               .59+.37*sin(pi*t), fade=.155)


def greaves(suit):
    forms.greaves(Fittings(suit))
