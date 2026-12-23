"""Fire timbre study. Use one Ganjo performance, one melody and one pulse."""
from pathlib import Path
import json
import runpy
import xml.etree.ElementTree as ET

import numpy as np

HERE = Path(__file__).resolve().parent
m = runpy.run_path(str(HERE.parent/"fire-07/mix.py"))
p, echo, q, study, old = (m[k] for k in ("p","echo","q","study","v5"))
p.HERE = HERE
SR, BAR, OFFSET = (m[k] for k in ("SR","BAR","START"))
LENGTH = 25*SR
first = old["band"].fire.MELODIES["B"]
second = [
    p.SPARK, "F5+:2:68 E5+:1:61 D5:2:56 r:1",
    "G4*:1:58 B4*:1:67 G5:2:78 F5*:1:63 D5*:1:51", "E5+:3:69 C5:2:53 r:1",
    "A4+:2:58 C5+:1:64 F5:3:71", "E5+:3:66 D5+:1:56 C5:2:53",
    "B4+:2:57 A4+:1:49 G4+:2:51 E4:1:44", "D4:5:54 r:1",
]


def verify():
    doc = ET.parse(HERE/"clarinet.musicxml")
    shift = int(doc.findtext(".//transpose/chromatic"))
    for bar, row in zip(doc.findall(".//measure"),first+second,strict=True):
        expected = []
        for token in row.split():
            k,n,*_ = token.split(":")
            key = None if k=="r" else int(k[1])*12+"C D EF G A B".index(k[0])
            expected.extend([key]*int(n))
        actual = []
        for note in bar.findall("note"):
            a = note.find("pitch")
            key = None if a is None else (12*int(a.findtext("octave"))+int(a.findtext("alter"))
                                          +"C D EF G A B".index(a.findtext("step"))+shift)
            actual.extend([key]*int(note.findtext("duration")))
        assert len(expected)==6 and actual==expected, (actual,expected)


def orchestra(name):
    meta = json.loads((HERE/(name+".json")).read_text(encoding="utf-8-sig"))
    assert [(t["category"], t["soundId"]) for t in meta["newTracks"]
            if t["instrumentId"]!="metronome"] == [study["SOUNDS"][name]]
    x = study["read_audio"](HERE/(name+".wav"))
    assert x.shape == (27*SR,2) and np.isfinite(x).all() and 0 < abs(x).max() < 1
    rms = np.sqrt(np.mean(x[:16*BAR].reshape(16,-1)**2,axis=1))
    # Smooth gain rides leave dynamics inside the phrase intact.
    gains = np.clip(np.median(rms)/rms,.42,2.15)**.68
    x *= np.interp(np.arange(len(x))/BAR,np.arange(16)+.5,gains)[:,None]
    return np.pad(x,((OFFSET,0),(0,0)))[:LENGTH]


def join(a,b):
    x = np.zeros((26*SR,2))
    x[:len(a)] = a
    x[12*SR:] += b
    return x[:LENGTH]


def scale(x,level):
    return x*level/q.rms(x)


def make():
    melody = join(*[p.room(p.play(line)) for line in (first,second)])
    wind = orchestra("clarinet")
    bass = orchestra("cello")
    # A single short descending answer; leave gaps for the lead in both registers.
    replies = old["picks"](1, old["groups"][1][0])
    follow = [
        [(3,57,.60),(4.5,60,.42)],[(2,53,.54),(3.5,57,.65),(5,60,.52)],
        [(3,55,.56),(4.5,62,.46)],[(1,55,.54),(2,60,.65),(5,64,.44)],
        [(3.5,53,.52),(4.5,57,.49)],[(1,55,.52),(2,60,.62)],
        [(3,55,.51),(4,62,.44)],[(1,50,.6),(2,57,.49),(3,62,.48)],
    ]
    pluck = join(echo.strings("fire",replies), echo.strings("fire",follow))
    # D only: sustained inner thirds and fifths, no other melody or bass doubling.
    low = ["F3:5:39 r:1","A3:5:35 r:1","A3:5:37 r:1","F3:5:36 r:1",
           "B3:5:38 r:1","G3:5:35 r:1","G3:5:36 r:1","F3:5:36 r:1"]
    high = ["C4:5:33 r:1","C4:5:34 r:1","E4:5:33 r:1","A3:5:30 r:1",
            "D4:5:36 r:1","E4:5:32 r:1","C4:5:31 r:1","A3:5:30 r:1"]
    def chords(indices):
        return p.room(sum(p.play([row[j] for j in indices],True) for row in (low,high)))
    keys = join(chords(range(8)),chords([0,1,4,5,2,5,4,7]))
    shared = scale(pluck,.021)
    # Match integrated lead loudness before adding the same plucked line.
    def lead(x):
        return x*10**((-23-q.measure(x)[0])/20)
    a = shared+lead(melody)
    b = shared+lead(wind)
    c = b+scale(bass,.024)
    d = c+scale(keys,.017)
    return [a,b,c,d]


def main():
    verify()
    clips = make()
    stats = [q.measure(x) for x in clips]
    goal = min(-20.5,min(l-t for l,t in stats)-2.2)
    takes = []
    for name,x,(l,t) in zip("ABCD",clips,stats):
        y = x*10**((goal-l)/20)
        y[-SR//2:] *= np.linspace(1,0,SR//2)[:,None]
        p.export(name,y)
        takes.append(y)
    p.export("ABCD",np.concatenate(takes))
    # Same excerpts in a different order, for a first listen without labels.
    p.export("blind",np.concatenate([takes[i] for i in (2,0,3,1)]))
    for name in ("ABCD","blind"):
        decoded = study["read_audio"](HERE/(name+".mp3"))
        assert len(decoded)==4*LENGTH
        readings = np.array([q.measure(x) for x in np.split(decoded,4)])
        print(name,"LUFS, dBTP",readings)
        assert np.ptp(readings[:,0])<.25 and readings[:,1].max() < -1


if __name__=="__main__":
    main()
