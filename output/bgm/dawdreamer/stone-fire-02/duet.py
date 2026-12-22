"""Two voices only. Reuse the solo recordings and original plucked parts."""
from pathlib import Path
import sys
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "stone-fire-01"))
import render as first

SR, trio = first.SR, first.trio

# bar: eighth offset / MIDI pitch / touch / length in eighths
STONE = {
    1:"3/50/45/2", 2:"1/53/43/1 4/52/39/1", 5:"0/46/56/3 3/53/52/2 5/50/40/1",
    8:"3/52/50/1 5/45/45/1", 16:"4/52/49/1 5/50/44/1",
    24:"3/45/52/2 5/48/46/1",
    25:"0/53/70/3 3/57/58/1 4/62/69/2", 26:"0/60/65/2 2/57/55/1 3/53/61/3",
    27:"0/55/60/2 2/53/52/1", 28:"3/52/56/1 4/45/45/1 5/48/51/1",
    29:"0/53/68/3 3/58/57/1 4/62/71/2", 30:"0/57/62/3",
    35:"0/50/63/0.6 1/57/74/2 3/60/69/2 5/57/56/1",
    40:"4/52/47/1", 50:"4/45/43/1 5/52/48/1",
    58:"3/53/59/1 4/52/49/1 5/50/47/1",
    67:"0/50/66/3 3/53/56/1 4/57/66/2", 68:"0/58/66/2 2/57/55/1 3/53/58/2",
    70:"3/45/46/1", 75:"0/50/46/2", 78:"0/46/44/3 3/53/46/2", 80:"3/50/41/3",
}
FIRE = {
    4:"0/45/47/2", 8:"0/61/58/1 2/64/52/1",
    27:"0/70/68/2 3/69/55/1 5/67/54/1", 28:"0/64/65/2 3/61/57/1 5/57/46/1",
    32:"0/57/55/2", 40:"5/60/51/1", 50:"4/45/45/1 5/52/51/1",
    67:"0/57/67/2 2/57/46/1 3/60/54/1 4/62/59/1 5/64/64/1",
    68:"0/65/68/2 2/64/57/1 3/62/64/2 5/58/51/1",
    77:"0/45/42/2", 79:"0/50/44/2", 80:"3/50/46/3",
}


def part(kind):
    stone = kind=="stone"
    replies = STONE if stone else FIRE
    replace = {26,27,30,67,68} if stone else {27,28,67,68}
    for event in first.plucks(kind):
        if event[0] not in replace:
            yield event
    for bar,line in replies.items():
        for token in line.split():
            offset,key,vel,length = token.split("/")
            yield bar,int(offset),int(key),int(vel),float(length)*.22
    if not stone:
        # The thumb catches the root between short banjo upstrokes.
        for bar,root in enumerate(first.parts.ROOTS,1):
            if root=="-" or bar in replies or bar in (5,31,37,38,59,70,75,76,78):
                continue
            if first.parts.FIRE[bar-1][0]==".":
                touch = 61 if 45<=bar<=61 else 44 if bar<9 or 24<=bar<=40 else 54
                yield bar,0,int(root),touch,.26


def strings(kind, events=None):
    offsets = {"stone":{50:20,52:41,53:29,58:16},
               "fire":{41:45,43:47,45:43,46:43,48:50,69:25}}[kind]
    events = sorted(part(kind) if events is None else events)
    y = first.instrument(kind,[e for e in events if e[2] not in offsets])
    for bar,offset,key,v,hold in events:
        if key not in offsets:
            continue
        sample = trio.sample(kind,key,0)
        x = trio.resample(sample,SR,2**(-offsets[key]/1200))
        start = round((first.START+(bar-1)*1.5+offset*.25-.003)*SR)
        x = x[:min(len(y)-start,round(SR*(hold+1)))]
        t = np.arange(len(x))/SR
        env = np.exp(-np.maximum(0,t-hold)/.13)*np.minimum(1,t/.0025)
        env *= np.minimum(1,(t[-1]-t)/.03)*(v/72)**1.46
        y[start:start+len(x)] += x*env[:,None]
    return y


def stems(kind, events=None):
    lead, pluck = first.solo(kind), strings(kind, events)
    if kind=="stone":
        first.level(lead,.076,[(1,1.15),(9,1),(17,.91),(26,.9),(32,1.05),
                    (45,.91),(50,1.36),(53,1.23),(57,1.26),(60,.95),(74,.97),(80,.79)])
        first.level(pluck,.052,[(1,.94),(9,1),(23,.96),(25,1.09),(35,1.12),
                    (38,.95),(51,1.14),(66,1.05),(77,.85)])
        pan = -.09
    else:
        first.level(lead,.077,[(1,1.22),(9,1),(24,1),(33,1.1),(47,.9),
                    (51,1.30),(58,1.30),(60,.85),(66,.95),(72,.91),(80,1)])
        first.level(pluck,.050,[(1,1.09),(9,1),(24,.91),(27,1.04),(31,1.16),
                    (32,.88),(41,1),(51,1.09),(62,.98),(74,.89),(80,.75)])
        pan = .11
    return lead, pluck, pan


def mix(kind):
    lead, pluck, pan = stems(kind)
    bed = first.room((pluck*[1-pan,1+pan]).astype(np.float32))
    out = np.tanh((lead+bed)*1.38)
    out[-3*SR:] *= np.linspace(1,0,3*SR)[:,None]**1.4
    out *= min(.091/trio.rms(out),.87/abs(out).max())
    assert np.isfinite(out).all()
    first.keys.export(kind+".mp3",[out],.10)
    first.keys.export(kind+".ogg",[out],.21)
    return out


if __name__ == "__main__":
    first.keys.HERE = HERE
    pieces = [mix(k) for k in ("stone","fire")]
    first.keys.export("stone-fire.mp3",pieces,.10)
    clips = []
    for x in pieces:
        clip = x[66*SR:96*SR].copy()
        clip[:SR] *= np.linspace(0,1,SR)[:,None]
        clip[-2*SR:] *= np.linspace(1,0,2*SR)[:,None]
        clips.append(clip)
    first.keys.export("arrivals.mp3",clips,.10)
