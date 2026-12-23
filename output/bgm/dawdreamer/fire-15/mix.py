"""Starfire 15. Run score.py and export both scores with MuseSounds first.
Reuse the approved complete performances and the E balance from the studies.
"""
from pathlib import Path
import json
import runpy
import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
balance = runpy.run_path(str(ROOT/"fire-balance-01/compare.py"))
v, mid, q, p, SR, BAR, START, read, db = (
    balance[k] for k in ("v","mid","q","p","SR","BAR","START","read","db"))
m, prev, album = v["recipe"], v["prev"], v["album"]
N = 120*SR
p.HERE = HERE


def shaped(x, events):
    return balance["soften"](x, events, 3.5, q.measure(x)[0]-2)


def banjo_and_bed(process=shaped):
    # The 13 recipe supplies the accompaniment with its original reverb tails.
    bed = m["accompaniment"]()
    bed += m["extra_piano"]()
    for i,layer in zip((16,24),album["middle_plucks"](),strict=True):
        bed[i*BAR:i*BAR+len(layer)] -= layer
    beats = q.percussion()
    phase = (np.arange(len(beats))/SR-.16)%.75
    beats *= np.interp(phase,[0,.17,.29,.68,.735,.75],[1,1,0,0,1,1])[:,None]
    beats *= .0054/q.rms(beats)
    weight = m["contour"](len(beats),[(8.8,1),(9.65,.78),(10.49,.50),(11.14,0)],START)
    bed[64*BAR:64*BAR+len(beats)] += beats*(weight-1)
    line = m["linear_banjo"]()
    bed -= line
    # The M opening ends on the same bar as 13. Retain the room decay.
    line[:8*BAR] = v["banjo"]()[:8*BAR]
    theme = m["v5"]["subject"](True)
    theme *= .022/q.rms(theme)
    line[40*BAR:40*BAR+len(theme)] += theme
    bed[40*BAR:40*BAR+len(theme)] -= theme

    echo, v5 = m["echo"], m["v5"]
    scale = .022/q.rms(echo.strings("fire",v5["picks"](1,v5["groups"][1][0])))
    answer = [[],[(3,55,.48)],[],[(4,57,.54),(5,60,.43)],[],[],[],[]]
    ending = [[(3,57,.49)],[(2,53,.46),(3.5,57,.52),(5,60,.41)],[],
              [(2,55,.43),(3.5,60,.50)],[(3,57,.53),(4,60,.44)],[],[(2,50,.51)],[]]
    recall = ending[:5] + [[(3.5,57,.43),(4.5,60,.38)],[(.5,62,.40)],[]]
    for i,rows in ((56,answer),(64,answer),(72,ending)):
        pos = i*BAR
        bed[pos:pos+p.SLOT] -= scale*echo.strings("fire",rows)
        line[pos:pos+p.SLOT] += scale*echo.strings("fire",recall if i==72 else rows)

    intro = [(i,a) for i,row in enumerate(v["rhythm"]["M"]) for a,_,_,_ in row]
    response = [(i,a) for i,beats in enumerate(((0,2,3),(0,1,2,4,5),(0,1,3,5),
                (0,3),(0,2,3),(0,2,3),(0,2,3),(0,2,3))) for a in beats]
    relay = balance["middle_onsets"]()
    def offsets(rows):
        return [(i,a) for i,row in enumerate(rows) for a,_,_ in row]
    for lo,hi,events in [(0,8,intro),(8,16,response),(32,56,relay),
                         (56,72,offsets(answer+answer)),(72,80,offsets(recall))]:
        region = slice(lo*BAR,hi*BAR)
        line[region] = process(line[region],events)
    return bed[:N].copy(),line[:N].copy()


def overlay(track, folder, part, name, bar, targets, times, weights):
    """Blend whole takes only in the lead-in and the rest after a phrase."""
    path = ROOT/folder/part
    report = json.loads(path.with_suffix(".json").read_text(encoding="utf-8-sig"))
    ids = [(t["category"],t["soundId"]) for t in report["newTracks"] if t["instrumentId"]!="metronome"]
    assert ids == [album["study"]["SOUNDS"][name]]
    x = read(path.with_suffix(".wav"))
    count = len(targets)
    assert x.shape == (count*BAR+3*SR,2) and 0 < abs(x).max() < 1
    rms = x[:count*BAR].reshape(count,-1).std(axis=1)
    gains = np.clip(targets*.001/np.maximum(.001,rms),.15,6)
    anchors = np.column_stack((np.arange(count)+.25,np.arange(count)+.75)).ravel()
    source = track[bar*BAR:bar*BAR+len(x)]
    t = np.arange(len(source))
    take = x[:len(source)]*np.interp(t/BAR,anchors,np.repeat(gains,2))[:,None]
    curve = np.interp(t/SR+bar*1.5,times,weights)[:,None]
    source += (take-source)*curve


def mix():
    out, banjo = banjo_and_bed()
    out += banjo
    m["new_take"].__globals__["HERE"] = ROOT/"fire-13-arrange"
    for name, values in prev["LEVELS"].items():
        lead = name in ("violin","clarinet")
        prev["orchestral"].__globals__["HERE"] = HERE if lead else ROOT/"fire-14"
        targets = np.array(values,float)
        if lead:
            alt = "violin" if name=="clarinet" else "clarinet"
            for i in mid.SWAP:
                targets[i-1] = prev["LEVELS"][alt][i-1]
        if name == "clarinet":
            targets[[0,2,4,6]] *= .96
            targets[[18,19,30]] = 0
            targets[72:] = [27,24,23,20,15,14,13,0]
        stem = m["new_take"](name) if name=="cello" else prev["orchestral"](name,targets)
        if lead:
            # Retain the exact 36-second performance, including the pickup.
            overlay(stem,"fire-15-middle","E-"+name,name,30,targets[30:56],
                    [46.64,46.94,83.84,83.99],[0,1,1,0])
        if name.startswith("violin"):
            stem *= m["contour"](len(stem),[(106.45,1),(107.35,.90),(108,.68),(109.5,1)])
        if name=="clarinet":
            overlay(stem,"fire-14-landing","landing",name,68,targets[68:],
                    [107.8,107.98],[0,1])
            stem *= m["contour"](len(stem),[(106.5,1),(107.75,.93),(108.45,.84),(110.8,1)])
            stem *= db(1.5)
        out[START:] += stem[:N-START]
    out[-SR:] *= np.linspace(1,0,SR)[:,None]
    loud,peak = q.measure(out)
    print("Pre-master",loud,peak)
    out *= db(min(-19.5-loud,-1.8-peak))
    assert np.isfinite(out).all() and abs(out).max()<.94
    return out


def main():
    data = mix()
    for ext,args in [("mp3",["-c:a","libmp3lame","-b:a","256k"]),
                     ("flac",["-c:a","flac","-sample_fmt","s32"])]:
        path = HERE/("fire-15."+ext)
        p.ffmpeg("-y","-f","f32le","-ar",str(SR),"-ac","2","-i","-",*args,str(path),
                 data=data.astype("<f4").tobytes())
        x = read(path)
        loud,peak = q.measure(x)
        print(ext,x.shape,loud,peak)
        assert x.shape==(N,2) and peak < -1 and abs(loud+19.5)<.5
        assert x[-SR//4:].std()<.001
        for label,start in [("opening",0),("middle",48)]:
            ref = read(ROOT/"fire-balance-01"/(label+"-E.mp3"))
            clip = x[start*SR:start*SR+len(ref)]
            match = [float(np.corrcoef(a,b)[0,1]) for a,b in zip(
                clip[SR//5:-SR//5].T,ref[SR//5:-SR//5].T,strict=True)]
            print(label,match)
            assert min(match)>.999
        tail = read(ROOT/"fire-14-landing/D-recall.mp3")
        corr = np.corrcoef(x[-8*BAR:].ravel(),tail.ravel())[0,1]
        print("D coda with E mix",float(corr))
        assert corr>.97
        for second in (12,48,84,108):
            section = x[second*SR-SR//4:second*SR+SR//4]
            assert section.std()>.001 and np.max(abs(np.diff(section,axis=0)))<.2


if __name__=="__main__":
    main()
