"""Opening comparison and a quieter cello middle. Keep the 12 ending intact."""
from pathlib import Path
import json
import runpy
import xml.etree.ElementTree as ET

import numpy as np

HERE = Path(__file__).resolve().parent
m = runpy.run_path(str(HERE.parent/"fire-12/mix.py"))
first, p, q, study, SR, BAR, START, echo, v5 = (
    m[k] for k in ("first","p","q","study","SR","BAR","START","echo","v5"))
p.HERE = HERE


def reed():
    reports = json.loads((HERE/"clarinet.json").read_text(encoding="utf-8-sig"))["newTracks"]
    assert [(t["category"],t["soundId"]) for t in reports if t["instrumentId"]!="metronome"] == [
        ("Muse Woodwinds","127")]
    def bars(folder):
        return ET.parse(folder/"clarinet.musicxml").findall(".//measure")
    assert [i for i,(a,b) in enumerate(zip(bars(m["HERE"]),bars(HERE),strict=True),1)
            if ET.tostring(a)!=ET.tostring(b)] == [19,20,31]
    x = study["read_audio"](HERE/"clarinet.wav").astype(np.float32)
    assert x.shape==(123*SR,2) and np.isfinite(x).all() and 0<abs(x).max()<1
    target = m["prev"]["LEVELS"]["clarinet"].copy()
    for i in (19,20,31):
        target[i-1] = 0
    rms = x[:80*BAR].reshape(80,-1).std(axis=1)
    gains = np.clip(np.array(target)*.001/np.maximum(.001,rms),.15,6)
    anchors = np.column_stack((np.arange(80)+.25,np.arange(80)+.75)).ravel()
    x *= np.interp(np.arange(len(x))/BAR,anchors,np.repeat(gains,2))[:,None]
    return x


def middle_plucks():
    ref = v5["picks"](1,v5["groups"][1][0])
    gain = .022/q.rms(echo.strings("fire",ref))
    exit_notes = [[(2,55,.38),(4,60,.34)],[(3,55,.3)],[(4,57,.26)],[],[],[],[],[]]
    pickup = [[],[],[],[],[(4,57,.30)],[(3,55,.36),(5,60,.32)],
              [(1,55,.42),(2.5,62,.48)],[(.5,52,.47),(1.5,57,.56),(4.5,60,.41)]]
    return [echo.strings("fire",notes)*gain for notes in (exit_notes,pickup)]


def matched(name, clips):
    clips = [x.copy() for x in clips]
    for x in clips:
        x[:960] *= np.linspace(0,1,960)[:,None]
        x[-7200:] *= np.linspace(1,0,7200)[:,None]
    stats = [q.measure(x) for x in clips]
    goal = min(-21,min(l-t for l,t in stats)-2)
    p.export(name,np.concatenate([x*10**((goal-l)/20) for x,(l,_) in zip(clips,stats)]))
    decoded = study["read_audio"](HERE/(name+".mp3"))
    stats = np.array([q.measure(x) for x in np.split(decoded,len(clips))])
    print(name,stats)
    assert np.ptp(stats[:,0]) < .25 and stats[:,1].max() < -1


def main():
    master = study["read_audio"](m["HERE"]/"fire-12.flac").astype(np.float32)
    # Recover the constant mastering gain against the first eight bars.
    n = 8*BAR
    opening = m["accompaniment"]()[:n].copy()
    opening += m["extra_piano"]()[:n]
    for name in ("clarinet","cello"):
        opening[START:] += m["new_take"](name)[:n-START]
    gain = (master[:n]*opening).sum()/(opening*opening).sum()
    assert np.max(abs(master[:n]-gain*opening))<1e-5
    line_gain = 10**((q.measure(first["original_plucks"]())[0]-q.measure(first["line"](False))[0])/20)
    original = master[:n].copy()
    bare = original-gain*line_gain*first["line"](True)[:n]
    regular = bare+gain*line_gain*first["line"](False)[:n]
    assert np.allclose(regular[:4*BAR],original[:4*BAR],atol=1e-6)
    assert np.allclose(regular[7*BAR:],original[7*BAR:],atol=1e-6)
    matched("opening-ABC",[original,regular,bare])
    mix = master.copy()
    mix[:n] = regular
    for i,layer in zip((16,24),middle_plucks()):
        pos = i*BAR
        mix[pos:pos+len(layer)] -= gain*layer
    new,old = reed(),m["new_take"]("clarinet")
    # Apply the difference between complete performances only in the middle.
    curve = m["contour"](len(new),[(24,0),(25,1),(50,1),(51,0)])
    mix[START:] += (gain*(new-old)*curve)[:len(mix)-START]
    assert np.max(abs(mix[108*SR:]-master[108*SR:])) < .0001
    matched("middle-12-13",[x[22*SR:50*SR] for x in (master,mix)])
    for ext,args in [("mp3",["-c:a","libmp3lame","-b:a","256k"]),
                     ("flac",["-c:a","flac","-sample_fmt","s32"])]:
        path = HERE/("fire-13."+ext)
        p.ffmpeg("-y","-f","f32le","-ar",str(SR),"-ac","2","-i","-",*args,str(path),
                 data=mix.astype("<f4").tobytes())
        y = study["read_audio"](path)
        loud,peak = q.measure(y)
        print(ext,len(y)/SR,loud,peak)
        assert y.shape == master.shape and peak < -1 and abs(loud+19.5)<.5


if __name__=="__main__":
    main()
