"""Mix three continuous 144-bar MuseSounds takes with played accompaniment."""
import json
from pathlib import Path
import runpy
import numpy as np

HERE = Path(__file__).resolve().parent
groups = runpy.run_path(str(HERE / "score.py"))["score"]
study = runpy.run_path(str(HERE.parent / "fire-quartet-03/mix.py"))
q = study["q"]
band, p, echo, SR = q.band, q.p, q.echo, q.SR
p.HERE = HERE
BAR = 3*SR//2
START = round(.16*SR)
# Average balances per eight bars. Give the lead away in the middle of the piece.
LEVELS = {
    "violin":   [12,33,31,26,32, 8,10,15,33,28,22,30,24,34,35,30,17, 9],
    "clarinet": [26,20,18,27,18,11,13,12,20,21,20,19,18,14,19,23,16,17],
    "cello":    [12,22,21,19,22,37,38,32,23,18,22,24,25,28,29,22,25,13],
}
# Same voicings as the short study, with inversions and space beneath the cello.
CHORD = {
    "d": ("D3","F3","A3","C4"), "g": ("G2","D3","B3","F4"),
    "f": ("F2","C3","A3","E4"), "a": ("A2","E3","G3","C4"),
    "c": ("C3","G3","B3","E4"), "e": ("E3","G3","B3","D4"),
}
PICK = {"d":(50,57,62), "f":(53,57,60), "c":(55,60,64),
        "g":(55,62,65), "a":(52,57,60), "e":(52,55,64)}
# Piano, Ganjo, hand drum and tambourine. Each value is a gain on the original part.
GAIN = [
    (.28,.68,0),(1,1,1),(.68,.92,.62),(.56,1,.8),(.90,1.02,.92),
    (.75,0,0),(.72,.20,0),(.76,.37,0),(.94,1,1),(.60,.45,.79),
    (.45,1.08,.74),(.82,.97,1.04),(.75,.84,.73),(1.08,1.05,.83),(1.12,1.16,1.12),
    (.85,.94,.74),(.70,.53,0),(.28,.62,0),
]


# The whole 25-note subject, down one octave. Both statements retain the two pickups.
SLIME = [
    "D3:1:61 A3:2:72 C4:2:70 A3:1:53", "B3:3:71 G3:3:57",
    "D3:1:58 A3:2:68 D4:2:74 C4:1:58", "A3:6:67",
    "r:1 F3:1:59 G3:1:63 A3:2:71 F3:1:52", "r:1 G3:1:61 A3:1:69 B3:2:73 G3:1:53",
    "C4:2:72 A3:1:62 G3:1:56 F3:1:59 E3:1:51", "D3:6:59",
]


def subject(plucked):
    if not plucked:
        return p.room(p.play(SLIME))
    track = np.zeros(p.SLOT)
    t = np.arange(SR)/SR
    for i, row in enumerate(SLIME):
        beat = 0
        for token in row.split():
            name, n, *v = token.split(":")
            n = int(n)
            if name != "r":
                key = (int(name[1])+1)*12 + "C D EF G A B".index(name[0])
                # Tune a sampled Ganjo C down one semitone for the B natural.
                if key == 59:
                    x = np.interp(t*SR*2**(-1/12),np.arange(SR),echo.sample("fire",60))
                else:
                    x = echo.sample("fire",key)
                pos = round((.157+1.5*i+.25*beat)*SR)
                env = np.minimum(1,t/.002)*np.exp(-np.maximum(0,t-min(.6,n*.155))/.09)
                env[-960:] *= np.linspace(1,0,960)
                track[pos:pos+SR] += x*env*(int(v[0])/72)**1.4
            beat += n
        assert beat==6
    return p.room(track[:,None]*[.78,1.16])


def piano(k, harmony):
    if k in (1,8,15):
        lines = (band.ROOTS,band.INNER,band.UPPER)
    else:
        lines = [[],[],[]]
        for j,chord in enumerate(harmony):
            root, fifth, third, color = CHORD[chord]
            voices = ["r:6"]*3
            if k == 0 and j not in (4,6) or k==17 and j not in (1,4,6):
                pass
            elif k==12 and j==7:
                voices = ["A2:2:54 r:4","E3:2:46 r:4","C4:2:40 r:4"]
            elif k in (3,9):
                voices = [f"{root}:4:42 r:2", "r:6", f"r:3 {color}:2:30 r:1"]
            elif k in (5,6,7,16):
                voices = [f"{root}:5:44 r:1", f"r:2 {third}:3:35 r:1",
                          f"r:3 {color}:2:34 r:1" if j%2==0 else f"r:1 {fifth}:4:31 r:1"]
            elif k in (11,13,14):
                voices = [f"{root}:2:51 r:1 {fifth}:2:39 r:1", f"{third}:5:43 r:1",
                          f"r:1 {color}:2:37 r:3" if j%2 else f"{color}:3:34 r:3"]
            elif k != 10 or j in (0,2,4,6):
                voices = [f"{root}:4:46 r:2", f"r:1 {third}:4:37 r:1",
                          f"{fifth}:3:33 r:3" if j%2 else f"r:3 {color}:2:32 r:1"]
            if k==17 and j==6:
                voices = ["D3:6:42","A3:6:32","F4:5:30 r:1"]
            for row, note in zip(lines, voices):
                row.append(note)
    return p.room(sum(p.play(line, True) for line in lines))


def picks(k, harmony):
    if k in (1,8,15):
        replies = band.REPLIES.copy()
        if k == 1:
            replies[3] = echo.FLICKER
        elif k == 8:
            replies[3] = [(1,53,.55),(2.5,57,.64),(4,62,.68)]
        else:
            replies[3] = [(3,50,.48),(4.5,57,.42)]
        return replies
    bars = []
    for j,h in enumerate(harmony):
        root,mid,top = PICK[h]
        if k in (0,6,7,12,16,17):
            notes = [(3, mid, .57),(4.5,top,.43)] if j%2==0 else []
            if k==12 and j in (4,5,6):
                notes = [(1,mid,.54),(2,top,.65),(4,mid,.51),(5,top,.62)]
            if k == 0 and j==0 or k==12 and j==7:
                notes = []
            if k==17:
                notes = [[],[(2,60,.54)],[(4,57,.47)],[],[(4,60,.42)],
                         [(3,55,.42)],[],[(.5,50,.48)]][j]
        elif k in (10,11):
            pos = 3 if j%2==0 else 0
            notes = [(pos,root,.60),(pos+1,mid,.73),(pos+2,top,.58)]
            if j==7:
                notes = []
        elif k in (13,14):
            notes = [(1,mid,.60),(2.5,top,.51),(4,mid,.68),(5,root,.46)]
            if j==3:
                notes = [(1,57,.65),(2,60,.67),(3,65,.74),(4.5,60,.58)]
            if j==7:
                notes = [(1,50,.59),(2,57,.48),(3,62,.47)]
        elif j==3 and h=="d":
            notes = [(1,53,.51),(2,57,.62),(3,62,.47)]
        elif j%2:
            notes = [(1,mid,.54),(2,top,.62),(4.5,mid,.44)]
        else:
            notes = [(1.5,root,.51),(3,mid,.66),(4.5,top,.56)]
        bars.append(notes)
    return bars


def bed():
    out = np.zeros((219*SR+START,2), np.float32)
    drum = q.percussion()
    ref = echo.strings("fire", picks(1,groups[1][0]))
    norm = (.021/q.rms(piano(1,groups[1][0])), .017/q.rms(ref), .009/q.rms(drum))
    for i,(h,*_) in enumerate(groups):
        a,b,c = GAIN[i]
        keys = piano(i,h)
        pluck = echo.strings("fire", picks(i,h)) if b else np.zeros_like(keys)
        if i == 3:
            step = subject(True)
            pluck = step * (.021 / q.rms(step)) / norm[1]
        if i == 9:
            step = subject(False)
            keys += step * (.022 / q.rms(step)) / (norm[0]*a)
        rhythm = drum.copy()
        if i != 1:
            dynamics = [.79,1,.88,.64,.91,1,.82,.55]
            if i==10:
                dynamics[:4] = [.3,.4,.5,.6]
            if i in (4,11,15):
                dynamics[-2:] = [.56,0]
            if i==12:
                dynamics = [.47,.56,.67,.74,.86,.94,1,1]
                rhythm[7*BAR+int(.65*SR):] = 0
            if i==14:
                dynamics = [1,.9,1,.92,1,1,.96,.9]
            for j,g in enumerate(dynamics):
                rhythm[j*BAR:(j+1)*BAR] *= g
        section = a*norm[0]*keys + b*norm[1]*pluck + c*norm[2]*rhythm
        out[i*8*BAR:i*8*BAR+len(section)] += section
    return out

def mix():
    out = bed()
    for name, targets in LEVELS.items():
        meta = json.loads((HERE/(name+".json")).read_text(encoding="utf-8-sig"))
        assert [(t["category"],t["soundId"]) for t in meta["newTracks"]
                if t["instrumentId"]!="metronome"] == [study["SOUNDS"][name]]
        x = study["read_audio"](HERE/(name+".wav")).astype(np.float32)
        assert x.shape == (219*SR,2) and np.isfinite(x).all() and abs(x).max()<1
        # Ride whole bars smoothly, retaining real dynamics inside every bow and breath.
        levels = np.sqrt(np.mean(x[:144*BAR].reshape(144,-1)**2,axis=1))
        active = np.maximum(.0012, levels)
        studio = np.array(targets)*.001
        base = np.repeat(studio,8)
        target = base.copy()
        for i in range(18):
            sl = slice(i*8,i*8+8)
            reference = np.percentile(active[sl],75)
            target[sl] *= (np.minimum(1,levels[sl]/reference)**.35)
        gain = np.minimum(target/active,base/.0028)
        gain[levels<.00035] = base[levels<.00035]/.008
        # Match the approved mix's rides for bars 9-16.
        ride = {"violin":[1.55,1.08,1,.96,.88,.88,1,.94],
                "clarinet":[.87,.76,.80,.81,1.32,1.30,.84,.78],
                "cello":[1.50,.68,1.22,.84,1.14,1.35,.74,1.32]}[name]
        ref = np.interp(np.arange(8*BAR)/BAR,np.arange(8)+.5,ride)
        if name != "cello":
            gain[8:16] = np.array(ride)*studio[1]*np.sqrt(15/12)/q.rms(x[8*BAR:16*BAR]*ref[:,None])
        else:
            # Taper the solo over the end of the third phrase, no abrupt handoff.
            gain[56:64] *= np.linspace(1.1,.84,8)
            gain[103] = gain[102]
        # Smooth transitions on each side of a bar line, not individual note envelopes.
        anchors = np.column_stack((np.arange(144)+.22,np.arange(144)+.78)).ravel()
        y = np.interp(np.arange(len(x))/BAR,anchors,np.repeat(gain,2))
        out[START:] += x*y[:,None]
        print(name,"peak",abs(x*y[:,None]).max())
    # Retain the decay of the last pluck but trim the empty export padding.
    result = out[:217*SR].copy()
    result[-SR:] *= np.linspace(1,0,SR)[:,None]
    return result


def deliver(audio):
    loud, peak = q.measure(audio)
    audio *= 10**(min(-19.5-loud,-2-peak)/20)
    print("level",q.measure(audio),"8-bar RMS dB", np.round(20*np.log10(
        audio[START:START+144*BAR].reshape(18,-1).std(axis=1)),1))
    assert np.isfinite(audio).all() and abs(audio).max()<.94
    for ext,args in [("mp3",["-c:a","libmp3lame","-b:a","256k"]),
                     ("ogg",["-c:a","libvorbis","-q:a","7"]),
                     ("flac",["-c:a","flac","-sample_fmt","s32"])]:
        path = HERE/("fire-05."+ext)
        p.ffmpeg("-y","-f","f32le","-ar",str(SR),"-ac","2","-i","-",*args,str(path),
                 data=audio.astype("<f4").tobytes())
        y = study["read_audio"](path)
        assert y.shape == audio.shape and np.isfinite(y).all()
        level, tp = q.measure(y)
        print(ext,level,"LUFS",tp,"dBTP")
        assert tp < -1 and np.corrcoef(y[::4,0], audio[::4,0])[0,1] > .98
        del y
    for label,begin,end in [("embers",57,101), ("slime",142,184), ("banjo",36,49), ("piano",108,121)]:
        clip = audio[begin*SR:end*SR].copy()
        clip[:480] *= np.linspace(0,1,480)[:,None]
        clip[-SR:] *= np.linspace(1,0,SR)[:,None]
        p.export(label,clip)


if __name__ == "__main__":
    deliver(mix())
