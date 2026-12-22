"""Mix the three MuseScore lead performances with sampled instruments."""
from functools import lru_cache
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path
import re

import numpy as np
from score import HERE

spec = spec_from_file_location("piano", HERE.parent / "3152-piano-01" / "render.py")
piano = module_from_spec(spec)
spec.loader.exec_module(piano)
sf, SR = piano.sf, piano.RATE
piano.HERE = HERE
LIB = Path("production/.local/instruments")
FRAMES = SR*20
START = .14

# Each cell is a bar of 6/8. Notes are offset (eighths), MIDI key, touch.
# Harp follows the swell. Leave the upper octave to the flute.
HARP = [
    "0:50:75 1:57:52 2:65:57 4:69:47", "0:43:67 2:50:49 3:59:54 5:62:44",
    "0:41:72 1:48:51 2:57:56 4:60:47", "0:38:61 2:45:45 3:53:48 4:57:49 5:64:43",
    "0:53:65 3:60:51 5:65:44", "0:48:70 2:55:45 3:64:51",
    "0:43:68 2:50:53 3:59:48 5:62:44", "0:45:64 1:52:48 2:55:46 3:62:53 5:64:39",
    "0:50:80 1:57:55 2:65:63 3:69:68 4:72:54 5:76:44",
    "0:43:75 1:50:54 2:59:57 4:62:54 5:69:44",
    "0:41:65 2:48:51 3:57:49 4:60:40", "0:38:59 1:45:46 2:53:46 3:57:42 4:64:36",
]
# Weight on the first pulse, a much smaller rebound after it.
STONE = [
    "0:38:84 4:45:43", "0:43:71 3:38:51", "0:38:78 4:45:43", "0:43:55 3:38:68",
    "0:41:55", "0:43:58", "0:48:70 3:45:57 5:40:40", "0:38:67 3:45:54",
    "0:38:87 3:45:59 5:38:53", "0:43:75 3:38:52", "0:45:66 3:40:48", "0:38:81",
]
# Short offbeat string strokes between bow accents.
FIRE = [
    "2:57:62 4:65:62 5:60:47", "1:55:57 2:62:61 4:64:53",
    "2:57:66 4:65:59 5:62:53", "1:57:55 2:61:63 5:64:69",
    "0:53:61 2:60:53 5:65:59", "0:55:63 2:62:57 5:70:59",
    "2:55:60 4:64:62 5:60:51", "1:57:54 2:61:60 5:64:68",
    "1:57:64 2:62:72 4:65:69 5:60:51", "0:55:61 2:62:59 4:64:61",
    "1:57:64 2:64:59 4:61:67 5:57:56", "0:50:76 3:57:60",
]

# Piano is the common voice. Answer the wind players, give the violin a bass.
PIANO = {
    "water": ["0:38:54","","0:41:50","4:69:49 5:72:42","0:41:48","0:40:45",
              "0:43:44","4:64:48 5:67:54","0:38:62 3:53:51","0:43:56","0:41:45","0:38:51 3:65:38"],
    "stone": ["0:57:60 3:65:48","2:62:54 5:59:43","0:57:58 3:65:46","5:69:48",
              "0:60:53 4:69:42 5:65:37","0:62:55 4:71:44 5:67:39","0:64:64 3:60:47",
              "0:57:57 3:61:47","0:57:69 3:65:63","0:62:64 3:59:55",
              "0:57:54 3:61:50","0:57:59 2:65:45 3:62:50"],
    "fire": ["0:38:70 3:45:55","0:43:65 3:40:52","0:41:65 3:48:56","0:45:70 3:52:49",
             "0:41:60 3:48:53","0:43:64 3:50:54","0:48:72 3:41:62","0:45:66 3:40:53",
             "0:38:78 3:45:63","0:43:69 3:48:62","0:45:69 3:40:61","0:38:76 3:50:54"],
}


@lru_cache(None)
def regions(kind):
    folder, file = {
        "water": ("Harp","Harp_Normal.sfz"),
        "stone": ("Karoryfer.HorsePulse-main","Programs/modules/forte.sfz"),
        "fire": ("ganjo-main","ganjo.sfz"),
    }[kind]
    base = LIB/folder
    paths = {}
    for chunk in (base/file).read_text().split("<region>")[1:]:
        r = dict(re.findall(r"([a-z_]+)=(.+)",chunk))
        sample = r['sample'].replace(chr(92),'/')
        pitch = int(r.get("pitch_keycenter",r["lokey"]))
        if kind == "water":
            if "_v2_" not in sample:
                continue
            path = base/"Samples"/sample
        elif kind == "stone":
            path = base/"Samples/f"/Path(sample).name
        else:
            path = base/sample
        if path not in paths.setdefault(pitch,[]):
            paths[pitch].append(path)
    return paths


def resample(x, rate, ratio=1):
    pos = np.arange(0,len(x)-1,rate*ratio/SR)
    return np.stack([np.interp(pos,np.arange(len(x)),ch) for ch in x.T],axis=1)


def rms(x):
    return np.sqrt(np.mean(x*x))


@lru_cache(None)
def sample(kind, key, rr):
    if kind == "piano":
        return piano.sample(key)
    options = regions(kind)
    root = min(options,key=lambda k:abs(key-k))
    assert abs(root-key) <= 2
    path = options[root][rr % len(options[root])]
    x,rate = sf.read(path,always_2d=True)
    v = abs(x).max(axis=1)
    x = x[max(0,np.argmax(v > .04*v.max())-140):][:3*rate]
    # Pitch offsets in cents measured on the exposed attack of each take.
    offsets = {
        "stone": {41:[108,58,91,91,87,95],43:[-73,-69,-93,-86,-68,-32],48:[-77]},
        "fire": {50:[52],53:[49],55:[60,28],57:[10,47,46],60:[43],
                 61:[42],62:[10],64:[25],65:[18],70:[78]},
    }.get(kind,{}).get(root,[0])
    cents = offsets[rr % len(offsets)]
    x = resample(x,rate,2**((key-root-cents/100)/12))
    return x * (.085/rms(x[:SR//6]))


def arrange(kind, bars):
    assert len(bars)==12
    rng = np.random.default_rng(606)
    out = np.zeros((FRAMES,2))
    counts = {}
    gate,decay = {"water":(.66,.36),"fire":(.10,.065),"stone":(.27,.14),"piano":(.36,.22)}[kind]
    for i, line in enumerate(bars):
        for token in line.split():
            t,k,v = map(int,token.split(':'))
            x = sample(kind,k,counts.get(k,0))
            counts[k] = counts.get(k,0)+1
            start = round((START + i*1.5 + t*.25 + rng.uniform(-.006,.009))*SR)
            x = x[:min(FRAMES-start,int((gate+7*decay)*SR))]
            a = np.arange(len(x))/SR
            env = np.exp(-np.maximum(0,a-gate)/decay)*np.minimum(1,a/.003)
            env *= np.minimum(1,(a[-1]-a)/.03)*(v/72)**1.4
            out[start:start+len(x)] += x*env[:,None]
    return out


def lead(kind):
    x,rate = sf.read(HERE/(kind+"-lead.wav"),always_2d=True)
    assert 20*rate <= len(x) < 23*rate
    x = resample(x,rate)
    # Keep the direct mic near centre. The violin's wide room pair loses
    # much of its attack when summed on a single speaker.
    centre = x[:,0:1] if kind == "fire" else x[:,1:2]
    x = .33*x + .67*centre
    # Slow gain riding preserves bow and breath accents within phrases.
    win = SR//2
    levels = np.array([rms(x[t:t+win]) for t in range(0,len(x),win)])
    levels = np.convolve(np.pad(levels,(1,1),mode="edge"),[.25,.5,.25],mode="valid")
    curve = np.clip((np.median(levels[:36])/np.maximum(levels,.001))**.63,.46,1.8)
    start = round(START*SR)
    y = np.zeros((FRAMES,2))
    x = x[:FRAMES-start]
    y[start:] = x*np.interp(np.arange(len(x)),(np.arange(len(curve))+.5)*win,curve)[:,None]
    return y


def mix(kind, bars, balance):
    solo = lead(kind)
    strings = arrange(kind,bars)
    piano_part = arrange("piano",PIANO[kind])
    pluck, keys = balance
    side = -.16 if kind=="water" else .15
    bed = strings/rms(strings)*pluck*[1-side,1+side]
    bed += piano_part/rms(piano_part)*keys*[1+side,1-side]
    x = solo/rms(solo) + piano.small_room(bed)
    x[-SR*2:] *= np.linspace(1,0,SR*2)[:,None]**2
    assert np.isfinite(x).all()
    return x / rms(x)


if __name__ == "__main__":
    takes = {"water":mix("water",HARP,(.68,.29)), "stone":mix("stone",STONE,(.6,.42)),
             "fire":mix("fire",FIRE,(.49,.65))}
    # Smoothly round isolated pluck transients, then level match each theme.
    for name, x in takes.items():
        x[:] = np.tanh(x/6.5)
        x *= .102/rms(x)
        assert abs(x).max() < .9
        piano.export(name+".mp3",[x],.13)
    piano.export("water-stone-fire.mp3", takes.values(), .13)
