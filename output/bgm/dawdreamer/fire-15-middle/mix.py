"""Starfire bars 33-56 only. A: album, B: dynamics, C: handoff, D: articulation."""
from pathlib import Path
import json
import runpy
import numpy as np

from score import HERE, SWAP

album = runpy.run_path(str(HERE.parent/"fire-13/mix.py"))
m, p, q, SR, BAR, START = (album[k] for k in ("m","p","q","SR","BAR","START"))
p.HERE = HERE
read = album["study"]["read_audio"]
levels = m["prev"]["LEVELS"]
REGION = slice(32*BAR,56*BAR)
TAKE = slice(32*BAR-START,56*BAR-START)
N = 24*BAR
LABELS = ("A-original","B-dynamics","C-relay","D-bow")


def solo(label, instrument):
    path = HERE / (label+"-"+instrument)
    report = json.loads(path.with_suffix(".json").read_text(encoding="utf-8-sig"))
    ids = [(x["category"],x["soundId"]) for x in report["newTracks"] if x["instrumentId"]!="metronome"]
    assert ids == [album["study"]["SOUNDS"][instrument]]
    x = read(path.with_suffix(".wav"))
    assert x.shape == (42*SR,2) and 0 < abs(x).max() < 1
    other = "violin" if instrument=="clarinet" else "clarinet"
    targets = np.array([levels[other if label in ("C","E") and i in SWAP else instrument][i-1]
                        for i in range(31,57)],float)
    rms = x[:26*BAR].reshape(26,-1).std(axis=1)
    assert np.all(rms[targets>0] > .001)
    gains = np.clip(targets*.001/np.maximum(.001,rms),.15,6)
    anchors = np.column_stack((np.arange(26)+.25,np.arange(26)+.75)).ravel()
    pos = 2*BAR-START
    return x[pos:pos+N]*np.interp((np.arange(N)+pos)/BAR,anchors,np.repeat(gains,2))[:,None]


def contour(values):
    # Slow changes in emphasis across a phrase, without moving any onsets.
    assert len(values)==24
    anchors = np.column_stack((np.arange(24)+.15,np.arange(24)+.74)).ravel()
    return 10**(np.interp((np.arange(N)-START)/BAR,anchors,np.repeat(values,2))[:,None]/20)


def backing():
    m["new_take"].__globals__["HERE"] = HERE.parent/"fire-13-arrange"
    cello = m["new_take"]("cello")[TAKE]
    accompaniment = m["accompaniment"]()[REGION].copy()
    for index,layer in zip((16,24),album["middle_plucks"](),strict=True):
        skip = (32-index)*BAR
        if skip < len(layer):
            accompaniment[:len(layer)-skip] -= layer[skip:]
    assert sum(not n.startswith("r") for bar in m["v5"]["SLIME"] for n in bar.split()) == 25
    return accompaniment + m["extra_piano"]()[REGION] + cello


def render():
    bed = backing()
    reed = m["new_take"]("clarinet")[TAKE]
    violin = solo("A","violin")
    strings = m["linear_banjo"]()[REGION].copy()
    theme = m["v5"]["subject"](True)
    strings[8*BAR:8*BAR+len(theme)] += theme*(.022/q.rms(theme))
    a = read(album["HERE"]/"fire-13.mp3")[REGION]
    rebuilt = bed + reed + violin
    matches = [float(np.corrcoef(x.ravel(),y.ravel())[0,1])
               for x,y in zip(np.split(a,3),np.split(rebuilt,3),strict=True)]
    print("Reference correlations",matches)
    assert min(matches[:2]) > .98
    # Let the lower imitation through, then swap foreground and background.
    upper = contour([1,-1,1,-3, 1,0,1,-2, 0,-2,-3,1, -2,-2,1,0, 0,0,0,2, 0,2,1,0])
    lower = contour([-2,2,-2,3, -2,1,-2,2, -1,2,2,-2, 2,1,-1,-1, -2,1,-2,1, -2,0,-1,0])
    bow = contour([0]*16 + [1,-2,1,-2, 1,-2,1,0])
    b = bed + strings*(lower-1) + reed*upper + violin*bow
    c,d = [bed + solo(label,"violin") + solo(label,"clarinet") for label in "CD"]
    return [a,b,c,d]


def export(label, clips, singles=False):
    takes = []
    for clip in clips:
        x = clip.copy()
        x[:2400] *= np.linspace(0,1,2400)[:,None]
        x[-5400:] *= np.linspace(1,0,5400)[:,None]
        takes.append(x)
    stats = [q.measure(x) for x in takes]
    goal = min(-21,min(loud-peak for loud,peak in stats)-2)
    for name,x,(loud,_) in zip(LABELS,takes,stats,strict=True):
        x *= 10**((goal-loud)/20)
        if singles:
            p.export(name,x)
    p.export(label,np.concatenate(takes))
    decoded = read(HERE/(label+".mp3"))
    assert decoded.shape == (4*len(takes[0]),2)
    stats = np.array([q.measure(x) for x in np.split(decoded,4)])
    print(label,stats)
    assert np.ptp(stats[:,0])<.25 and stats[:,1].max() < -1
    if singles:
        for name,x in zip(LABELS,np.split(decoded,4),strict=True):
            single = read(HERE/(name+".mp3"))
            assert single.shape == (N,2) and np.corrcoef(x.ravel(),single.ravel())[0,1]>.999


if __name__=="__main__":
    tracks = render()
    export("middle-ABCD",tracks,True)
    for j,name in enumerate(("return","slime","build")):
        export(name+"-ABCD",[x[j*8*BAR:(j+1)*8*BAR] for x in tracks])
