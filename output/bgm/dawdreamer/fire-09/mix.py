"""Starfire 09: one continuous two-minute performance. Render from the Slime root."""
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
N = 123*SR + START

# First 24 measures use the three-chord audition's dynamics. Ride the whole
# take on bar boundaries, preserving the soloists' breath and bow transitions.
LEVELS = {
    "clarinet": [
        37,31,38,32,38,36,39,32,37,31,36,32,32,30,26,18,0,0,12,14,0,0,11,12,
        0,0,0,0,0,0,14,22, 37,31,38,32,38,36,39,32,
        23,24,27,24,23,21,22,19, 0,0,0,16,0,18,17,18,
        0,0,0,13,0,0,0,14, 0,0,0,0,17,18,18,18, 30,27,23,22,16,15,14,0],
    "cello": [
        15,20,16,16,21,19,16,19,16,19,18,21,24,24,27,35,34,32,30,38,34,32,29,24,
        33,35,38,34,34,29,26,22, 17,16,16,17,0,0,12,13,
        0,0,0,0,11,12,13,17, 17,18,18,19,20,21,23,22,
        23,24,22,23,24,23,23,22, 25,24,24,25,26,25,24,23, 0,0,17,18,16,11,13,0],
    "cello2": [0]*24+[12,14,16,16,15,14,12,0]+[0]*48,
    "violin": [0]*48+[28,28,29,29,32,30,34,34]+[35]*8+[36]*8+[0]*8,
    "violin2": [0]*64+[14]*8+[0]*8,
}


def verify_score():
    first = HERE.parent/"fire-bridge-01"
    for name in LEVELS:
        bars = ET.parse(HERE/(name+".musicxml")).findall(".//measure")
        assert len(bars)==80 and len(LEVELS[name])==80
        for i,bar in enumerate(bars):
            assert sum(int(d.text) for d in bar.findall("note/duration"))==6
            assert (bar.find(".//pitch") is not None) == (LEVELS[name][i]>0), (name,i+1)
        if name in ("clarinet","cello"):
            original = ET.parse(first/(name+".musicxml")).findall(".//measure")
            assert [ET.tostring(m) for m in bars[:24]] == [ET.tostring(m) for m in original]
    assert len([n for bar in v5["SLIME"] for n in bar.split() if not n.startswith("r")])==25


def orchestral(name,levels):
    tracks = json.loads((HERE/(name+".json")).read_text(encoding="utf-8-sig"))["newTracks"]
    assert [(t["category"],t["soundId"]) for t in tracks
            if t["instrumentId"]!="metronome"] == [study["SOUNDS"][name.rstrip("2")]]
    x = study["read_audio"](HERE/(name+".wav")).astype(np.float32)
    assert x.shape==(123*SR,2) and np.isfinite(x).all() and 0<abs(x).max()<1
    rms = x[:80*BAR].reshape(80,-1).std(axis=1)
    gain = np.clip(np.array(levels)*.001/np.maximum(.001,rms),.15,6)
    a = np.column_stack((np.arange(80)+.25,np.arange(80)+.75)).ravel()
    x *= np.interp(np.arange(len(x))/BAR,a,np.repeat(gain,2))[:,None]
    return x


def accompaniment():
    out = np.zeros((N,2),np.float32)
    # Recreate the original banjo and piano tracks, without the audition fade.
    picks = v5["picks"](1,v5["groups"][1][0])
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
    out[:len(pluck)] += pluck
    chords = np.zeros_like(out)
    for index,notes in [(13,("F3","A3","C4")), (16,("F2","C3","A3")), (19,("D3","A3","F4"))]:
        block = p.room(sum(p.play([f"{pitch}:5:{v} r:1"]+["r:6"]*7,True)
                           for pitch,v in zip(notes,(46,38,33))))
        pos = (index-1)*BAR
        chords[pos:pos+3*SR] = block[:3*SR]*.035
    out += chords

    def add(i,audio):
        k = i*PHRASE
        n = min(len(audio),len(out)-k)
        out[k:k+n] += audio[:n]

    # Begin the pulse in the space under cello I, before the clarinet returns.
    add(3,scale*echo.strings("fire",[[],[],[],[],[(4,57,.30)],[(3,55,.36),(5,60,.32)],
        [(1,55,.42),(2.5,62,.48)],[(.5,52,.47),(1.5,57,.56),(4.5,60,.41)]]))
    add(4,scale*echo.strings("fire",v5["picks"](8,v5["groups"][8][0])))
    subject = v5["subject"](True)
    add(5,subject*.022/q.rms(subject))
    # Only two low piano anchors under the first half of the quotation.
    add(5,p.room(p.play(["D2:5:40 r:1","r:6","r:6","F2:5:38 r:1"]+["r:6"]*4,True))*.034)
    beats = q.percussion()
    t = (np.arange(len(beats))/SR-.16)%.75
    beats *= np.interp(t,[0,.17,.29,.68,.735,.75],[1,1,0,0,1,1])[:,None]
    beats *= .0054/q.rms(beats)
    rhythm = beats.copy()
    rhythm[7*BAR+int(.65*SR):] = 0
    add(6,rhythm*.88 + scale*echo.strings("fire",
        [[(3,57,.53)],[(3.5,60,.55)],[],[(1,55,.51),(2,60,.59)],[(3,57,.47)],[],[],[]]))
    # Bring the piano back on the second flight, on broad pulses only.
    for k in (7,8):
        answer = [[],[(3,55,.48)],[],[(4,57,.54),(5,60,.43)],[],[],[],[]]
        add(k,beats*(.77 if k==7 else 1.0)+scale*echo.strings("fire",answer))
    pad = v7["chords"](14,v5["groups"][14][0])
    add(8,.012*pad/q.rms(pad))
    # One last exchange in the opening trio; leave the final bar for the decay.
    add(9,scale*echo.strings("fire",[[(3,57,.49)],[(2,53,.46),(3.5,57,.52),(5,60,.41)],
        [],[(2,55,.43),(3.5,60,.50)],[(3,57,.53),(4,60,.44)],[],[(2,50,.51)],[]]))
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
        path = HERE/("fire-09."+ext)
        p.ffmpeg("-y","-f","f32le","-ar",str(SR),"-ac","2","-i","-",*args,str(path),
                 data=out.astype("<f4").tobytes())
        y = study["read_audio"](path)
        assert y.shape == out.shape and np.isfinite(y).all()
        level,tp = q.measure(y)
        print(ext,len(y)/SR,level,"LUFS",tp,"dBTP")
        assert abs(level+19.5)<.25 and tp < -1 and np.corrcoef(y[::4,0],out[::4,0])[0,1]>.98
    excerpt = v7["excerpt"]
    for name,start,end in [("handoff",16,53),("return",44,76),("flight",69,112)]:
        p.export(name,excerpt(out,start,end))


if __name__ == "__main__":
    export(mix())
