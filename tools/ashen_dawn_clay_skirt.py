"""Fitted chevron belt, rear fan and articulated hip leaves in the clay studies."""
from math import pi

import numpy as np
from numpy import cos, exp, sin

from ashen_dawn_form import ease, grid, mix, sample, xyz
from ashen_dawn_lower import hip


def fauld(suit):
    suit.begin('06   Fauld')
    t, u = grid(58, 208, True)
    a = (u-.5)*2*pi
    c, s = cos(a), sin(a)
    q = (np.sqrt(s*s+.0009)-.03)/.97045
    # Underlap the V6 point at 610 mm and the back point at 579 mm.
    start = 529+(1-q)*np.where(c>0, 68, 38)
    end = 597+(1-q)*np.where(c>0, 80, 55)
    h = mix(start, end, t)
    offset = mix(-2-9*np.maximum(c, 0)**2-10*np.maximum(-c, 0)**2, 11+3*q, t)
    p = hip(a, h, offset)
    p[..., 1] += 3.3*exp(-8*q)*c*t
    if suit.detail:
        p[..., 2] -= 3.2*q*t
        p[..., 1] += 1.5*c*exp(-10*q)*t
    belt = suit.plate('Waist chevron', p, 2.5)
    suit.edge(belt, 'Waist fold', width=3.54)
    if suit.detail:
        suit.edge(belt, 'Waist fillet', .917, 1.08, height=.42, metal=7)
    t, u = grid(49, 101)
    a = (u-.5)*1.30
    s = np.sqrt(sin(a)**2+.001)-.03162
    h = mix(647-88*s, 731-118*s, t)
    p = hip(a, h, -7-22*ease(s/.441)+9*t)
    p[..., 1] += (5.1 if suit.detail else 3.2)*exp(-7*s)*t
    plackart = suit.plate('Plackart', p, 2.35, wrap=False)
    suit.edge(plackart, 'Plackart hem', width=3.18)
    if suit.detail:
        v = np.linspace(.412, .955, 73)
        suit.sweep(plackart, 'Plackart keel', .5, v, 4.2, .96, fade=.25)
    t, u = grid(49, 129)
    r = 2*u-1
    q = (np.sqrt(r*r+.0009)-.03)/.97045
    a = pi+r*(.956+.043*t)
    prev = 652-47*q
    for j, (end, rise) in enumerate([(711, 54), (782, 70), (858, 84)]):
        low = end-rise*(.77*q+.23*q*q)-8*q**13
        if suit.detail:
            low -= (2.6+1.2*j)*sin(pi*q)
        h = mix(prev-22, low, t)
        p = hip(a, h, mix(-7.2, 5.1, t)-.85*j-6.25*q**8*t)
        p[..., 1] -= (3.2+1.1*j)*exp(-12*q)
        plate = suit.plate(f'Rear fauld {j+1}', p, 2.45, wrap=False)
        suit.edge(plate, f'Rear fold {j+1}', width=3.08)
        if suit.detail:
            suit.edge(plate, f'Rear fillet {j+1}', .932, 1.03, height=.39, metal=7)
            v = np.linspace(.304, .896, 53)
            suit.sweep(plate, f'Rear keel {j+1}', .5, v, 4.05, .86, fade=.21)
        prev = low
    t, u = grid(48, 80, True)
    h = 552+t*113
    a = 2*pi*u
    w, d = sample([(552, 70, 52), (622, 97, 76), (665, 109, 81)], h)
    suit.solid('Hip foundation', xyz(w*sin(a), 6+d*cos(a), h), 5)


# The visible edge leaves the waist clasp nearly vertically, sweeps out to
# the side point and rolls back under the rear fan. Stagger successive tips.
HEMS = [
    [(.0,651), (.07,660), (.21,676), (.44,686), (.61,692), (.72,689), (.89,675), (1,655)],
    [(.0,665), (.07,687), (.22,728), (.44,760), (.61,775), (.72,765), (.89,731), (1,692)],
    [(.0,680), (.07,722), (.22,772), (.44,835), (.59,864), (.72,849), (.89,794), (1,736)],
    [(.0,695), (.07,754), (.22,826), (.44,903), (.56,941), (.72,904), (.89,842), (1,790)],
]


def tassets(suit):
    suit.begin('11   Tassets', 'L')
    t, u = grid(52, 169)
    a = .395+1.934*u
    prev = 591+42*(1-u)**6+40*u**4
    for j, keys in enumerate(HEMS):
        low, = sample(keys, u)
        if suit.detail:
            low += (4+3*j)*sin(2*pi*u)*sin(pi*u)-.26*j*sin(pi*u)
        top = prev-np.minimum(8+(low-prev)*.245, 28)
        h = mix(top, low, t)
        rear = ease((u-.783)/.145)
        offset = mix(-4.8, 4.2, t)-.92*j-(13.6+1.7*j)*rear-5.35*ease((u-.918)/.075)-3.15*ease((.152-u)/.14)
        p = hip(a, h, offset)
        p[..., 0] -= (14*ease((h-674)/126)+11.5*ease((h-806)/137))*sin(a)**1.91*ease((1-u)*5)
        p[..., 1] -= 5.8*rear*ease((h-710)/45)
        if suit.detail:
            p[..., 0] += (1.2+.5*j)*t**2*sin(pi*u)**2
        leaf = suit.plate(f'Tasset {j+1}', p, 2.4, wrap=False)
        suit.edge(leaf, f'Leaf hem {j+1}', width=3.27)
        if suit.detail:
            v = np.linspace(.10, .903, 141)
            suit.line(leaf, f'Leaf fillet {j+1}', v, .85+.066*sin(pi*v), 1.13,
                      height=.45, metal=7, fade=.064)
        prev = low
    suit.mirror()
