"""Render the two 6/8 themes with sampled piano and plucked strings."""
from collections import Counter
from functools import lru_cache
from importlib.util import module_from_spec, spec_from_file_location

import numpy as np
import parts
from score import HERE, LIB

spec = spec_from_file_location("elements", LIB / "render.py")
trio = module_from_spec(spec)
spec.loader.exec_module(trio)
sf, SR, keys = trio.sf, trio.SR, trio.piano
trio.sample = lru_cache(128)(trio.sample.__wrapped__)
keys.HERE = HERE
START = .18
N = 122*SR
CHAPTERS = [0,12,36,48,60,72,75,87,99,111,122]


def piano_events(kind):
    if kind == "stone":
        bars = parts.STONE_KEYS.strip().replace("\n","|").split("|")
        assert len(bars) == 80
        rows = dict(enumerate(bars,1))
    else:
        rows = parts.FIRE_KEYS
        assert len(parts.ROOTS) == 80
        for bar, root in enumerate(parts.ROOTS,1):
            if root == "-":
                continue
            strong = 45 <= bar <= 65 and bar != 49
            drive = 9 <= bar <= 23 or 41 <= bar <= 48 or 51 <= bar <= 65 or 71 <= bar <= 73
            touch = 74 if strong else 65 if drive else 48 if bar < 75 else 38
            yield bar,0,int(root),touch,.53 if drive else 1.02
            if drive:
                yield bar,3,int(root)+7,touch-14,.36
    for bar, row in rows.items():
        for item in row.split():
            if item == "-":
                continue
            pos, notes, length, vel = item.split(":")
            for j, note in enumerate(notes.split("+")):
                yield bar,float(pos)+j*.035,int(note),int(vel)-j*7,float(length)*.24


def plucks(kind):
    stone = kind=="stone"
    patterns, pitches = (parts.STONE,parts.ROCK) if stone else (parts.FIRE,parts.SPARK)
    assert len(patterns)==80
    for bar, pattern in enumerate(patterns,1):
        assert len(pattern)==6
        for step, letter in enumerate(pattern):
            if letter==".":
                continue
            touch = 74 if letter.isupper() else 50
            if bar < 9 or 25 <= bar <= 40 or bar > 74:
                touch -= 13
            if 45 <= bar <= 48 or 51 <= bar <= 61:
                touch += 7
            length = (.32 if step==0 else .16) if stone else .095
            if stone and bar==3:
                touch, length = [(58,.14),(67,.42)][step]
            if not stone and bar in (5,31):
                touch, length = {0:(61,.12),1:(74,.36),3:(70,.39),5:(55,.15)}[step]
            yield bar,step,pitches[letter.upper()],touch,length


def instrument(name, events):
    signal = np.zeros((N,2),np.float32)
    rng = np.random.default_rng(806)
    count = Counter()
    for bar,step,key,v,gate in events:
        sample = trio.sample(name,key,count[key]%6)
        count[key] += 1
        t = (bar-1)*1.5 + step*.25 + START
        delay = .009 if name=="piano" else -.003
        start = round((t + delay + rng.uniform(-.006,.006))*SR)
        decay = {"piano":.21,"stone":.145,"fire":.079}[name]
        x = sample[:min(N-start,round((gate+7*decay)*SR))]
        a = np.arange(len(x))/SR
        env = np.minimum(1,a/.0025)*np.exp(-np.maximum(a-gate,0)/decay)
        env *= np.minimum(1,(a[-1]-a)/.03) * (v/70)**1.46
        signal[start:start+len(x)] += x*env[:,None]
    return signal


def room(dry):
    out = np.zeros_like(dry)
    for i in range(0,N,8*SR):
        block = np.pad(dry[i:i+8*SR],((0,2*SR),(0,0)))
        wet = keys.small_room(block)
        n = min(len(wet),N-i)
        out[i:i+n] += wet[:n]
    return out


def solo(kind):
    x, rate = sf.read(HERE/(kind+"-lead.wav"),dtype="float32",always_2d=True)
    assert 120*rate <= len(x) <= 124*rate
    y = np.zeros((N,2),np.float32)
    first = round(START*SR)
    main = x[:,int(kind=="stone")]
    for i in range(2):
        y[first:,i] = np.interp(np.arange(N-first)*rate/SR,np.arange(len(x)),.33*x[:,i]+.67*main)
    levels = np.sqrt(np.mean(y.reshape(-1,SR//2,2)**2,axis=(1,2)))
    smooth = np.convolve(levels,[.21,.58,.21],"same")
    reference = .009 if kind=="stone" else .014
    gains = np.clip((reference/np.maximum(smooth,.001))**.63,.37,1.85)
    y *= np.interp(np.arange(N),(np.arange(len(gains))+.5)*SR/2,gains)[:,None]
    return y


def level(track, target, anchors):
    track *= target/trio.rms(track[12*SR:36*SR])
    track *= np.interp(np.arange(N),[(bar-1)*SR*1.5 for bar,_ in anchors],
                       [v for _,v in anchors])[:,None]


def mix(kind):
    melody = solo(kind)
    pluck = instrument(kind,plucks(kind))
    piano = instrument("piano",piano_events(kind))
    if kind=="stone":
        level(melody,.076,[(1,1.15),(9,1),(17,.91),(26,.9),(32,1.05),
                           (45,.91),(50,1.36),(53,1.23),(57,1.26),(60,.95),(74,.97),(80,.79)])
        level(pluck,.046,[(1,1.08),(9,1),(24,.92),(40,.94),(48,1.04),(51,1.12),(66,1),(77,.82)])
        level(piano,.038,[(1,1.05),(9,1),(23,.96),(25,.90),(34,.98),(35,1.08),
                          (37,.96),(51,1.03),(59,.97),(66,.93),(74,.94),(79,.85)])
        pan = -.10
    else:
        level(melody,.077,[(1,1.22),(9,1),(24,1),(33,1.1),(47,.9),
                           (51,1.30),(58,1.30),(60,.85),(66,.95),(72,.91),(80,1)])
        level(pluck,.039,[(1,1.2),(9,1),(24,.83),(30,1.04),(31,1.16),(32,.87),
                          (41,1),(51,.96),(62,.9),(74,.88),(80,.77)])
        level(piano,.047,[(1,1.06),(9,1),(24,1),(27,1.18),(32,1),(46,1.04),
                          (51,1.08),(63,1),(67,1.15),(70,1),(80,.87)])
        pan = .16
    bed = pluck*[1-pan,1+pan]+piano*[1+pan,1-pan]
    take = np.tanh((melody + room(bed.astype(np.float32)))*1.47)
    take[-SR*3:] *= np.linspace(1,0,SR*3)[:,None]**1.4
    take *= min(.091/trio.rms(take),.88/abs(take).max())
    assert np.isfinite(take).all()
    print(kind, "dB: lead / plucked / piano / mix")
    for a,b in zip(CHAPTERS,CHAPTERS[1:]):
        print(a,b,[round(float(20*np.log10(trio.rms(x[a*SR:b*SR])+1e-8)),1)
                   for x in (melody,pluck,piano,take)])
    keys.export(kind+".mp3",[take],.10)
    keys.export(kind+".ogg",[take],.21)
    return take


if __name__ == "__main__":
    takes = [mix(k) for k in ("stone","fire")]
    keys.export("stone-fire.mp3",takes,.10)
    excerpts = []
    for take in takes:
        clip = take[66*SR:96*SR].copy()
        clip[:SR] *= np.linspace(0,1,SR)[:,None]
        clip[-2*SR:] *= np.linspace(1,0,2*SR)[:,None]
        excerpts.append(clip)
    keys.export("arrivals.mp3",excerpts,.10)
