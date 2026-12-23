"""Two-minute Starfire with an exposed Ganjo statement. Run from Slime."""
from pathlib import Path
import json
import runpy
import xml.etree.ElementTree as ET

import numpy as np

HERE = Path(__file__).resolve().parent
v7 = runpy.run_path(str(HERE.parent/"fire-07/mix.py"))
p, q, study, echo, v5 = (v7[k] for k in ("p","q","study","echo","v5"))
SR, BAR, START = (v7[k] for k in ("SR","BAR","START"))
p.HERE = HERE
PHRASE = BAR*8
LEVELS = {
    "clarinet": [0,36,0,0,0,0,16,13,18,0],
    "cello": [0,16,0,37,34,0,21,24,25,0],
    "cello2": [0,0,0,16,15,0,0,0,0,0],
    "violin": [0,0,0,0,0,0,32,35,35,0],
    "violin2": [0,0,0,0,0,0,0,0,14,0],
}
FIRE = v5["band"].fire.MELODIES["B"]


def verify_score():
    for part in LEVELS:
        doc = ET.parse(HERE/(part+".musicxml"))
        bars = doc.findall(".//measure")
        assert len(bars) == 80
        for i, bar in enumerate(bars):
            assert sum(int(d.text) for d in bar.findall("note/duration")) == 6
            if i//8 in (0,2,5,9) or (part.startswith("violin") and i<48):
                assert bar.find(".//pitch") is None
        if part == "clarinet":
            # Check the complete piano-to-reed handoff at concert pitch.
            for measure, phrase in zip(bars[8:16],FIRE,strict=True):
                notes = []
                for event in measure.findall("note"):
                    pitch = event.find("pitch")
                    key = (12*int(pitch.findtext("octave")) + "C D EF G A B".index(pitch.findtext("step"))
                           + int(pitch.findtext("alter")) - 2)
                    notes.append((key,int(event.findtext("duration"))))
                assert notes == [(12*int(t[1])+"C D EF G A B".index(t[0]),int(t.split(":")[1]))
                                 for t in phrase.split()]
    assert sum(not tok.startswith("r") for bar in v5["SLIME"] for tok in bar.split()) == 25


def orchestral(part, targets):
    meta = json.loads((HERE/(part+".json")).read_text(encoding="utf-8-sig"))
    assert [(t["category"], t["soundId"]) for t in meta["newTracks"]
            if t["instrumentId"] != "metronome"] == [study["SOUNDS"][part.rstrip("2")]]
    x = study["read_audio"](HERE/(part+".wav")).astype(np.float32)
    assert x.shape == (123*SR,2) and np.isfinite(x).all() and 0 < abs(x).max() < 1
    levels = np.sqrt(np.mean(x[:80*BAR].reshape(80,-1)**2,axis=1))
    gain = np.zeros(80)
    for i,target in enumerate(targets):
        if target:
            sl = slice(i*8,i*8+8)
            a = levels[sl]
            ref = np.percentile(a[a>.00085],70)
            gain[sl] = target*.001/ref*np.clip(ref/np.maximum(.001,a),.32,2.1)**.76
    # Hold each last bow through the bar line. Only dip into written rests.
    for i in range(1,80):
        if not gain[i] and gain[i-1] and levels[i]>.0003:
            gain[i] = gain[i-1]
    anchors = np.column_stack((np.arange(80)+.18,np.arange(80)+.86)).ravel()
    x *= np.interp(np.arange(len(x))/BAR,anchors,np.repeat(gain,2))[:,None]
    pan = v7["PAN"][part]
    x *= [1-pan,1+pan]
    return x


def scaled(x, level):
    return x*(level/q.rms(x))


def quiet_piano():
    # Keep the piano under the Ganjo. Hold the bass, avoid doubling its attacks.
    bass = ["D2:5:47 r:1","G2:5:43 r:1","D2:5:46 r:1","F2:5:44 r:1",
            "D2:5:43 r:1","G2:5:42 r:1","A2:5:42 r:1","D2:6:45"]
    upper = ["r:1 F3:4:33 r:1","r:1 D3:4:33 r:1","r:1 F3:4:34 r:1","r:1 C3:4:36 r:1",
             "A2:4:33 r:2","D3:4:34 r:2","r:1 E3:4:31 r:1","r:1 F3:5:32"]
    return p.room(p.play(bass,True)+p.play(upper,True))


def accompaniment():
    out = np.zeros((123*SR+START,2),np.float32)
    ch = v7["chords"]
    harmony = v5["groups"][1][0]
    keys = ch(1,harmony)
    kg = .021/q.rms(keys)
    pluck = echo.strings("fire",v5["picks"](1,harmony))
    bg = .021/q.rms(pluck)
    drums = q.percussion()
    phase = (np.arange(len(drums))/SR-.16)%.75
    drums *= np.interp(phase,[0,.17,.29,.68,.735,.75],[1,1,0,0,1,1])[:,None]
    drums = scaled(drums,.0056)
    def add(i,audio):
        out[i*PHRASE:i*PHRASE+len(audio)] += audio
    # Fire on the piano, then the very same notes on the clarinet.
    add(0, scaled(p.room(p.play(FIRE)),.036)+kg*keys+bg*pluck)
    reply = v5["picks"](8,harmony)
    add(1, kg*.78*keys + bg*echo.strings("fire",reply) + drums*.68)
    lead = scaled(v5["subject"](True),.036)
    support = scaled(quiet_piano(),.014)
    print("Ganjo over piano, RMS dB",20*np.log10(q.rms(lead)/q.rms(support)))
    add(2,lead+support)
    # Bare cello, duet, then piano. No drum or pluck through the cello solo.
    add(4,kg*.64*ch(6,v5["groups"][6][0]))
    add(5,scaled(p.room(p.play(FIRE)),.035)+kg*.92*keys+bg*echo.strings("fire",reply))
    rhythm = drums.copy()
    rhythm[7*BAR+int(.65*SR):]=0
    add(6,kg*.86*ch(12,list("dfgcdaaa")) + rhythm*.84 +
        bg*echo.strings("fire",[[],[(3,57,.54),(4,60,.61)],[],[],[],[(1,52,.58),(2,57,.63)],[],[]]))
    # Two flights, no independent filigree under the last four octave bars.
    for k in (13,14):
        answer = [[],[(3,55,.50)],[],[(4,57,.55),(5,60,.44)],[],[],[],[]]
        add(k-6,kg*(.93 if k==13 else .83)*ch(k,v5["groups"][k][0]) +
            drums*(.8 if k==13 else 1.0) + bg*echo.strings("fire",answer))
    # Evaporate the second half of the song into an exchange of two-note calls.
    tail = FIRE[:4]+["A4*:1:56 C5*:1:65 r:4","r:3 G4+:1:50 F4+:1:48 E4:1:44",
                    "D4:4:56 r:2","r:6"]
    ending = p.room(p.play(tail) + p.play(["D3:5:43 r:1","F3:4:42 r:2","F3:3:39 r:3",
        "D3:5:39 r:1","r:6","A2:4:33 r:2","D3:5:36 r:1","r:6"],True))
    flicks = [[],[(1,57,.52),(2,60,.55)],[],[(3,53,.52),(4.5,57,.38)],
              [(3,57,.58),(4,60,.44)],[],[(1,57,.40),(2,62,.52)],[]]
    add(9,scaled(ending,.025)+bg*echo.strings("fire",flicks))
    return out


def mix():
    verify_score()
    out = accompaniment()
    for name,levels in LEVELS.items():
        out[START:] += orchestral(name,levels)
    out = out[:120*SR].copy()
    out[-SR:] *= np.linspace(1,0,SR)[:,None]
    loud,_ = q.measure(out)
    out *= 10**((-19.5-loud)/20)
    # Ride only isolated attacks, with one smooth gain for the stereo pair.
    # Look ahead 4 ms, hold 3 ms after the peak, recover over 48 ms.
    ms = SR//1000
    peaks = abs(out).reshape(-1,ms*2).max(axis=1)
    ride = np.ones(len(peaks)+1)
    for i in np.flatnonzero(peaks>.76):
        a, b = max(0,i-4), min(len(peaks),i+52)
        ramp = np.interp(np.arange(a,b+1)-i,[-4,0,4,52],[1,.76/peaks[i],.76/peaks[i],1])
        ride[a:b+1] = np.minimum(ride[a:b+1],ramp)
    print("peak ride, ms affected", np.count_nonzero(ride<1))
    out *= np.interp(np.arange(len(out))/ms,np.arange(len(ride)),ride)[:,None]
    print("12-second sections dB",np.round(20*np.log10(out.reshape(10,-1).std(axis=1)),1))
    assert np.isfinite(out).all() and abs(out).max()<.94
    return out


def export(out):
    for ext,args in [("mp3",["-c:a","libmp3lame","-b:a","256k"]),
                     ("ogg",["-c:a","libvorbis","-q:a","7"]),
                     ("flac",["-c:a","flac","-sample_fmt","s32"])]:
        path = HERE/("fire-08."+ext)
        p.ffmpeg("-y","-f","f32le","-ar",str(SR),"-ac","2","-i","-",*args,str(path),
                 data=out.astype("<f4").tobytes())
        y = study["read_audio"](path)
        assert y.shape == out.shape and np.isfinite(y).all()
        level,tp = q.measure(y)
        print(ext,len(y)/SR,level,"LUFS",tp,"dBTP")
        assert abs(level+19.5)<.25 and tp < -1 and np.corrcoef(y[::4,0],out[::4,0])[0,1]>.98
    excerpt = v7["excerpt"]
    old = study["read_audio"](HERE.parent/"fire-07/fire-07.flac")
    pair = [excerpt(old,36,48),excerpt(out,24,36)]
    stats = [q.measure(x) for x in pair]
    match = min(-20.5,min(l-t for l,t in stats)-2)
    p.export("banjo-07-08",np.concatenate([x*10**((match-l)/20) for x,(l,_) in zip(pair,stats)]))
    levels = [q.measure(x)[0] for x in np.split(study["read_audio"](HERE/"banjo-07-08.mp3"),2)]
    print("Banjo comparison LUFS",levels)
    assert abs(levels[0]-levels[1]) < .3


if __name__ == "__main__":
    export(mix())
