"""Shape the asymmetric shoulder shells before tracing the sun or wing relief."""
from math import pi

import numpy as np
from numpy import exp, sin

import ashen_dawn_shoulders as forms
from ashen_dawn_form import ease, grid


class Pauldron:
    """Reuse the measured crest and the fitted ray paths on the revised shell."""
    def __init__(self, suit):
        self.suit = suit
        self.fine = suit.detail
        self.begin = suit.begin

    def plate(self, name, p, wall, **kw):
        v, u = grid(*p.shape[:2])
        t = abs(2*v-1)
        x, d, h = np.moveaxis(p, -1, 0)
        if name == 'Shoulder cup':
            # The hidden bell should not double the top upper-arm lame.
            arc = sin(pi*u)**1.37
            h -= v**1.4*(8+26*arc)
            x += 4.4*arc*v
            d += sin(2*pi*u)*v*(2.8 if self.fine else 1.8)
            if self.fine:
                h -= 7.6*sin(pi*u)**6*v
            wall = 2.45
        elif name == 'Crescent':
            # Give the high hook a rake in depth and a deeper saddle behind it.
            peak = ease((226-h)/133)*ease((u-.28)/.18)
            d += 20*peak+5*ease((u-.78)/.22)*(1-t*t)
            x -= 6.2*peak
            h += 9.2*peak
            saddle = exp(-((u-.29)/.105)**2)*(1-t)**2
            x -= 5*saddle
            h += 8*saddle
            h -= (5.4+2.4*t)*ease((u-.53)/.47)*t*t
            x += 5*ease((u-.8)/.2)*(1-t*t)
            # Lift the rear curl and let the small horn turn out independently.
            if self.fine:
                inner = exp(-((u-.15)/.098)**2)*ease((236-h)/54)
                x += 7.1*inner
                d += 9.8*inner
                h -= 5.3*inner
                h -= 5*ease((u-.864)/.136)*(1-t*t)
                d += 7*peak
            wall = wall*(1+.19*ease((h-250)/65)*(1-ease((u-.87)/.125)))
        elif name == 'Sickle':
            # Roll the crest towards the short side and sweep the free rim
            # over the upper arm. Keep the cut-away clear of the neck return.
            high = exp(-((u-.637)/.17)**2)
            x += (5.6*high-4.1*u**6)*(1-t*t)
            h -= 4.9*high*(1-t)
            h += (8.2-6*sin(pi*t))*u**3
            d += 5.6*sin(pi*(u-.18))*(.5-v)
            if self.fine:
                h += 4.6*sin(pi*u)**2*(1-t)**2
                x -= 3.2*ease((u-.66)/.31)*sin(pi*t)
                d += 4*ease((u-.64)/.35)
            wall = wall*1.14
        elif name == 'Half sun' and self.fine:
            # Keep the sun on its original seat. Crown the dome and turn a
            # narrow rim into its perimeter so it reads even without gold.
            base = kw['inner']
            radius = np.sqrt((2*u-1)**2+(1-v)**2*(1-(2*u-1)**2))
            dome = .37*(1-radius**2)+.32*exp(-((radius-.935)/.044)**2)
            p = p+(p-base)*dome[..., None]
        return self.suit.plate(name, p, wall, **kw)

    def line(self, skin, name, u, v, width, **kw):
        if name.startswith(('Daybreak', 'Vesper')):
            ray = int(name.split()[1])
            if not self.fine and ray not in (1, 5, 9, 11, 13, 17):
                return
            if self.fine and ray in (6, 10, 15):
                t = np.linspace(0, 1, len(u))
                wide = width*(.85+1.04*sin(pi*t)**1.85)
                return self.suit.sweep(skin, name, u, v, wide, .55+.57*sin(pi*t), fade=.079)
            width = width*(.79 if self.fine else .91)
            kw['height'] = width*.33
        elif name == 'Solstice':
            return self.suit.sweep(skin, name, u, v, width*1.94, width*.55, fade=.12)
        elif name.startswith(('Bow ', 'Return ')):
            width *= 1.11
        return self.suit.line(skin, name, u, v, width, **kw)

    def edge(self, skin, name, row=1, width=3.2, **kw):
        return self.suit.edge(skin, name, row, width*1.08, **kw)


def left(suit):
    skin = forms.left(Pauldron(suit))
    if suit.detail:
        v = np.linspace(.055, .945, 132)
        suit.line(skin, 'Sickle fillet', .973, v, 1.24, height=.49, metal=7, fade=.114)


def right(suit):
    forms.right(Pauldron(suit))
