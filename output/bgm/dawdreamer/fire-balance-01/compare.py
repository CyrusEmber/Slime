"""Five fader/transient settings on the same opening and relay performances."""
from pathlib import Path
import runpy
import sys

import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(ROOT/"fire-15-middle"))
import mix as mid

# fire-14 uses a different helper with the same module name.
del sys.modules["mix"]
v = runpy.run_path(str(ROOT/"fire-14/mix.py"))
p, q, SR, BAR, START, read = (v[k] for k in ("p","q","SR","BAR","START","read"))
p.HERE = HERE
N = 8 * BAR


def opening():
    recipe, prev = v["recipe"], v["prev"]
    recipe["new_take"].__globals__["HERE"] = ROOT/"fire-13-arrange"
    prev["orchestral"].__globals__["HERE"] = ROOT/"fire-14"
    v["album"]["study"]["SOUNDS"]["clarinet-main"] = ("Muse Woodwinds","127")
    levels = np.array(prev["LEVELS"]["clarinet"],float)
    levels[[0,2,4,6,8]] *= .96
    reed = np.zeros((N,2))
    reed[START:] = prev["orchestral"]("clarinet-main",levels)[:N-START]
    rest = recipe["extra_piano"]()[:N].astype(float)
    rest[START:] += recipe["new_take"]("cello")[:N-START]
    plucks = v["banjo"]()[:N].astype(float)
    ref = read(ROOT/"fire-14/fire-14.flac")[:N]
    onsets = [(i,at) for i,bar in enumerate(v["rhythm"]["M"]) for at,_,_,_ in bar]
    assert len(onsets)==24
    return rest, reed, plucks, ref, onsets


def middle():
    reed = mid.solo("E","clarinet")
    plucks = mid.m["linear_banjo"]()[mid.REGION].astype(float)
    theme = mid.m["v5"]["subject"](True)
    plucks[N:N+len(theme)] += theme*(.022/q.rms(theme))
    rest = mid.backing() + mid.solo("E","violin") - plucks
    ref = read(ROOT/"fire-15-middle/E-relay-bow.mp3")
    return rest, reed, plucks, ref, middle_onsets()


def middle_onsets():
    onsets = []
    for i in range(24):
        if 8 <= i < 16:
            at = 0
            for token in mid.m["v5"]["SLIME"][i-8].split():
                key, d, *_ = token.split(":")
                if key != "r":
                    onsets.append((i,at))
                at += int(d)
            assert at==6
        else:
            beats = (0,1,2,4,5) if i==3 else (0,) if i==23 else (0,2,3)
            onsets.extend((i,at) for at in beats)
    assert len(onsets)==73
    return onsets


def db(value):
    return 10**(value/20)


def soften(x, onsets, depth, target):
    # Linked stereo gain envelope on Ganjo only. Start just before the pick,
    # keep the first 22 ms down, then ease out well before the next attack.
    t = np.arange(-round(.006*SR), round(.098*SR))/SR
    phase = np.clip(np.where(t<0,-t/.006,(t-.022)/.076),0,1)
    curve = db(-depth*(1+np.cos(phase*np.pi))/2)
    y = x.copy()
    for i, at in onsets:
        start = i*BAR+round((.157+.25*at-.006)*SR)
        y[start:start+len(curve)] *= curve[:,None]
    y *= db(target-q.measure(y)[0])
    assert abs(q.measure(y)[0]-target)<.12
    assert abs(y).max() < abs(x).max()
    print("Attack shaping: depth, compensated peak change",depth,
          round(float(20*np.log10(abs(y).max()/abs(x).max())),2))
    return y


def export(name, clips, singles=True):
    for x in clips:
        x[:2400] *= np.linspace(0,1,2400)[:,None]
        x[-5400:] *= np.linspace(1,0,5400)[:,None]
    stats = [q.measure(x) for x in clips]
    goal = min(-21,min(loud-peak for loud,peak in stats)-2)
    for label,x,(loud,_) in zip("ABCDE",clips,stats,strict=True):
        x *= db(goal-loud)
        if singles:
            p.export(name+"-"+label,x)
    p.export(name+"-ABCDE",np.concatenate(clips))
    audio = read(HERE/(name+"-ABCDE.mp3"))
    assert audio.shape == (5*len(clips[0]),2)
    stats = []
    for label,section in zip("ABCDE",np.split(audio,5),strict=True):
        stats.append(q.measure(section))
        if singles:
            single = read(HERE/(name+"-"+label+".mp3"))
            assert single.shape==section.shape
            assert np.corrcoef(section.ravel(),single.ravel())[0,1]>.999
    print(name,"LUFS / dBTP",stats)
    assert np.ptp(np.array(stats)[:,0])<.25 and max(peak for _,peak in stats)<-1


def compare(name, stems):
    rest, reed, plucks, reference, onsets = stems
    original = rest + reed + plucks
    corr = [float(np.corrcoef(x,y)[0,1]) for x,y in
            zip(original[2400:-5400].T,reference[2400:-5400].T,strict=True)]
    print(name,"source correlation",corr)
    assert min(corr)>.999
    loud = q.measure(plucks)[0]
    takes = [original, rest+reed+plucks*db(-3), rest+reed+plucks*db(-5),
             rest+reed+soften(plucks,onsets,7,loud),
             rest+reed*db(1.5)+soften(plucks,onsets,3.5,loud-2)]
    if name=="middle":
        export("theme",[x[N:2*N].copy() for x in takes],False)
    export(name,takes)


if __name__=="__main__":
    compare("opening",opening())
    compare("middle",middle())
