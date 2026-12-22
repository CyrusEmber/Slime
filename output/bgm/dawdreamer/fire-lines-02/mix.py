"""D2: the same piano and banjo as D, with space for its two quotations."""
import json
from pathlib import Path
import runpy
import xml.etree.ElementTree as ET
import numpy as np

HERE = Path(__file__).resolve().parent
first = runpy.run_path(str(HERE.parent/"fire-lines-01/mix.py"))
p, q, study, fire, old, SR, N, BAR, START = (
    first[k] for k in ("p","q","study","fire","old","SR","N","BAR","START"))
p.HERE = HERE


def take(name):
    tracks = json.loads((HERE/(name+".json")).read_text(encoding="utf-8-sig"))["newTracks"]
    assert [(t["category"],t["soundId"]) for t in tracks
            if t["instrumentId"]!="metronome"] == [study["SOUNDS"][name]]
    source = fire["HERE"] if name=="cello" else old["HERE"]
    def bars(path):
        return ET.parse(path/(name+".musicxml")).findall(".//measure")[:16]
    edits = [i for i,(a,b) in enumerate(zip(bars(source),bars(HERE),strict=True),1)
             if ET.tostring(a)!=ET.tostring(b)]
    print(name, "changed bars", edits)
    assert edits==[5,6,11,12]
    audio = study["read_audio"](HERE/(name+".wav"))
    assert audio.shape==(39*SR,2) and np.isfinite(audio).all() and 0<abs(audio).max()<1
    rms = audio[:24*BAR].reshape(24,-1).std(axis=1)
    target = np.array(old["LEVELS"][name][:24])*.001
    gain = np.clip(target/np.maximum(.001,rms),.15,6)
    anchors = np.column_stack((np.arange(24)+.25,np.arange(24)+.75)).ravel()
    return audio[:N-START]*np.interp(np.arange(N-START)/BAR,anchors,np.repeat(gain,2))[:,None]


def matched(label, clips):
    stats = [q.measure(x) for x in clips]
    goal = min(-21.1,min(l-peak for l,peak in stats)-2)
    takes = []
    for x,(l,_) in zip(clips,stats):
        y = x*10**((goal-l)/20)
        y[:960] *= np.linspace(0,1,960)[:,None]
        y[-SR//6:] *= np.linspace(1,0,SR//6)[:,None]
        takes.append(y)
    p.export(label,np.concatenate(takes))
    decoded = study["read_audio"](HERE/(label+".mp3"))
    readings = np.array([q.measure(x) for x in np.split(decoded,len(takes))])
    print(label,readings)
    assert np.ptp(readings[:,0])<.25 and readings[:,1].max()<-1


def main():
    pluck = first["original_plucks"]()
    piano = old["accompaniment"]()[:N].copy()
    piano += fire["extra_piano"]()[:N]
    piano = piano-pluck
    c = first["line"](False)
    ganjo = first["line"](True)*10**((q.measure(pluck)[0]-q.measure(c)[0])/20)
    bed = piano+ganjo
    new = bed.copy()
    new[START:] += take("clarinet")+take("cello")
    ref = study["read_audio"](first["HERE"]/"D.mp3")
    baseline = study["read_audio"](first["HERE"]/"C.mp3")
    assert np.corrcoef(new[:5*SR].ravel(),ref[:5*SR].ravel())[0,1]>.99
    matched("D2",[new])
    matched("C-D-D2",[baseline,ref,new])
    # Two pairs of six seconds, with a bar of context on either side.
    matched("D-D2",[x[b*BAR:(b+4)*BAR] for b in (3,9) for x in (ref,new)])


if __name__ == "__main__":
    main()
