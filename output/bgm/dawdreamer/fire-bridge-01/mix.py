"""Compare the same handoff with and without three piano chords."""
from pathlib import Path
import json
import runpy
import numpy as np

HERE = Path(__file__).resolve().parent
m = runpy.run_path(str(HERE.parent/"fire-timbre-01/mix.py"))
p,echo,q,study,old = (m[k] for k in ("p","echo","q","study","old"))
p.HERE = HERE
SR, BAR, OFFSET = p.SR, m["BAR"], m["OFFSET"]
N = 37*SR


def voice(name, levels):
    tracks = json.loads((HERE/(name+".json")).read_text(encoding="utf-8-sig"))["newTracks"]
    assert [(t["category"],t["soundId"]) for t in tracks
            if t["instrumentId"]!="metronome"] == [study["SOUNDS"][name]]
    x = study["read_audio"](HERE/(name+".wav"))
    assert x.shape==(39*SR,2) and np.isfinite(x).all() and 0<abs(x).max()<1
    rms = x[:24*BAR].reshape(24,-1).std(axis=1)
    levels = np.array(levels)/1000
    gain = levels/np.maximum(.001,rms)
    gain = np.clip(gain,.15,6)
    a = np.column_stack((np.arange(24)+.25,np.arange(24)+.75)).ravel()
    x *= np.interp(np.arange(len(x))/BAR,a,np.repeat(gain,2))[:,None]
    return np.pad(x,((OFFSET,0),(0,0)))[:N]


def make():
    wind = voice("clarinet", [37,31,38,32,38,36,39,32,37,31,36,32,32,30,26,18,0,0,12,14,0,0,11,12])
    cello = voice("cello", [15,20,16,16,21,19,16,19,16,19,18,21,24,24,27,35,34,32,30,38,34,32,29,24])
    picks = old["picks"](1,old["groups"][1][0])
    follow = [[(3,57,.6),(4.5,60,.42)],[(2,53,.54),(3.5,57,.65),(5,60,.52)],
              [(3,55,.56),(4.5,62,.46)],[(1,55,.54),(2,60,.65)],
              [(3.5,53,.48),(4.5,57,.4)],[(1,55,.5),(2,60,.54)],
              [(3,55,.39),(4.5,62,.35)],[(3,53,.40)]]
    tail = [[(2,55,.38),(4,60,.34)],[(3,55,.3)],[(4,57,.26)],[],[],[],[],[]]
    pluck = np.zeros((38*SR,2))
    for k,row in enumerate((picks,follow,tail)):
        layer = echo.strings("fire",row)
        if k==0:
            scale=.022/q.rms(layer)
        pluck[8*k*BAR:8*k*BAR+len(layer)] += layer*scale
    trio = wind+cello+pluck[:N]
    chords = np.zeros_like(trio)
    for index,notes in [(13,("F3","A3","C4")), (16,("F2","C3","A3")), (19,("D3","A3","F4"))]:
        block = p.room(sum(p.play([f"{pitch}:5:{v} r:1"]+["r:6"]*7,True)
                           for pitch,v in zip(notes,(46,38,33))))
        pos = (index-1)*BAR
        chords[pos:pos+3*SR] = block[:3*SR]*.035
    assert not chords[:12*BAR].any() and not chords[20*BAR:].any()
    return trio, trio+chords


def save(label, pair):
    readings = [q.measure(x) for x in pair]
    target = min(-20.5,min(l-t for l,t in readings)-2)
    clips = []
    for x,(l,t) in zip(pair,readings):
        y = x*10**((target-l)/20)
        y[:960] *= np.linspace(0,1,960)[:,None]
        y[-SR//2:] *= np.linspace(1,0,SR//2)[:,None]
        clips.append(y)
    if label=="full":
        for tag,y in zip(("trio","three-chords"),clips):
            p.export(tag,y)
    else:
        p.export(label,np.concatenate(clips))
        clips = np.split(study["read_audio"](HERE/(label+".mp3")),2)
    stats = np.array([q.measure(x) for x in clips])
    print(stats)
    assert np.ptp(stats[:,0]) < .2 and stats[:,1].max() < -1


if __name__=="__main__":
    pair = make()
    save("full",pair)
    save("compare",[x[16*SR:32*SR] for x in pair])
