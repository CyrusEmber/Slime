"""Starfire 07. Let one melody lead, with a quieter answer and a steady bed."""
import json
from pathlib import Path
import runpy
import numpy as np

HERE = Path(__file__).resolve().parent
PREV = HERE.parent/"fire-06"
v5 = runpy.run_path(str(HERE.parent/"fire-05/mix.py"))
p, q, study, echo = (v5[k] for k in ("p", "q", "study", "echo"))
SR, BAR, START = (v5[k] for k in ("SR","BAR","START"))
p.HERE = HERE

# Per eight bars: foreground, responses, support. No gain is applied to isolated rests.
LEVELS = {
    "violin":   [12,33,32,31,33, 0, 0,18,34,31,27,30,30,36,36,30,17, 9],
    "clarinet": [28,19,22,31,14, 0, 0,15,23,25,21,19,16,13,18,23,15,18],
    "cello":    [ 0,21,19,15,19,38,37,31,19, 0,17,20,22,24,26,19,24, 0],
    "cello2":   [0]*5 + [17,16] + [0]*11,
    "violin2":  [0]*14 + [14,0,0,0],
}
PAN = dict(violin=-.09, clarinet=.045, cello=.08, cello2=-.25, violin2=.19)
PIANO = [.30,1,.92,.56,.94,0,.55,.77,.98,.60,.63,.85,.85,1,.82,.84,.72,.34]
PICK = [.72,1,.78,0,.70,0,0,.42,1,0,.60,.55,.68,.52,.45,.84,.53,.64]
DRUM = [0,.60,.47,0,.5,0,0,0,.65,0,.52,.66,.62,.64,.79,.52,0,0]


def chords(k, harmony):
    if k in (0,1,3,8,9,15,17):
        return v5["piano"](k,harmony)
    rows = [[],[],[]]
    for j,h in enumerate(harmony):
        root, fifth, third, color = v5["CHORD"][h]
        length = 3 if k==12 and j==7 else 5
        notes = [(root,47), (third,39), (fifth,32)]
        if k in (6,7):
            notes = [(root,43), (third,33), (color,31)] if j%2==0 else []
        elif k == 10 and j%2:
            notes = []
        elif k in (13,14):
            notes = [(root,50), (third,40), (fifth,35)]
        for i,row in enumerate(rows):
            if i < len(notes):
                pitch, velocity = notes[i]
                row.append(f"{pitch}:{length}:{velocity} r:{6-length}")
            else:
                row.append("r:6")
    return p.room(sum(p.play(line,True) for line in rows))


def bed():
    out = np.zeros((219*SR+START,2),np.float32)
    ref = v5["groups"][1][0]
    kg = .021/q.rms(chords(1,ref))
    bg = .017/q.rms(echo.strings("fire",v5["picks"](1,ref)))
    drum = q.percussion()
    drum *= .009/q.rms(drum)
    # Retain the two broad hand-drum beats. Let the small fills drop away.
    t = np.arange(len(drum))/SR
    phase = (t-.16) % .75
    mask = np.interp(phase,[0,.17,.29,.68,.735,.75],[1,1,0,0,1,1])
    drum *= mask[:,None]
    for k,(h,*_) in enumerate(v5["groups"]):
        layer = kg*PIANO[k]*chords(k,h)
        if k in (3,9):
            theme = v5["subject"](k==3)
            layer += theme*(.021 if k==3 else .022)/q.rms(theme)
        if PICK[k]:
            events = v5["picks"](k,h)
            if k in (13,14):
                events = [[], [(3,55,.48)], [], [(4,57,.55),(5,60,.44)],
                          [], [], [], []]
            elif k in (2,4,10,11,12):
                events = [bar[:2] if j%2 else [] for j,bar in enumerate(events)]
            elif k in (8,15):
                events = [bar if j%2 else [] for j,bar in enumerate(events)]
            layer += bg*PICK[k]*echo.strings("fire", events)
        if DRUM[k]:
            beat = drum.copy()
            if k in (4,12):
                beat[7*BAR+int(.63*SR):] = 0
            if k==14:
                beat[4*BAR:] *= .55
            layer += DRUM[k]*beat
        start = 8*k*BAR
        out[start:start+len(layer)] += layer
    return out


def stem(name, targets):
    meta = json.loads((HERE/(name+".json")).read_text(encoding="utf-8-sig"))
    assert [(t["category"],t["soundId"]) for t in meta["newTracks"]
            if t["instrumentId"]!="metronome"] == [study["SOUNDS"][name.rstrip("2")]]
    x = study["read_audio"](HERE/(name+".wav")).astype(np.float32)
    assert x.shape == (219*SR,2) and np.isfinite(x).all() and 0 < abs(x).max() < 1
    levels = np.sqrt(np.mean(x[:144*BAR].reshape(144,-1)**2,axis=1))
    gains = np.zeros(144)
    for i,target in enumerate(targets):
        if target == 0:
            continue
        sl = slice(i*8,i*8+8)
        active = levels[sl]
        reference = np.percentile(active[active>.00085],70)
        gains[sl] = target*.001/reference * np.clip(reference/np.maximum(.001,active),.3,2.1)**.76
    if name in ("violin","clarinet"):
        ride = {"violin":[1.55,1.08,1,.96,.88,.88,1,.94],
                "clarinet":[.87,.76,.80,.81,1.32,1.30,.84,.78]}[name]
        contour = np.interp(np.arange(8*BAR)/BAR,np.arange(8)+.5,ride)
        gains[8:16] = np.array(ride)*targets[1]*.001*np.sqrt(15/12)/q.rms(x[8*BAR:16*BAR]*contour[:,None])
    if name=="cello":
        gains[56:64] *= np.linspace(1.08,.8,8)
        gains[103] = gains[102]
    anchors = np.column_stack((np.arange(144)+.22,np.arange(144)+.78)).ravel()
    x *= np.interp(np.arange(len(x))/BAR,anchors,np.repeat(gains,2))[:,None]
    x *= [1-PAN[name],1+PAN[name]]
    print(name,"peak",abs(x).max())
    return x


def mix():
    out = bed()
    for name,targets in LEVELS.items():
        out[START:] += stem(name,targets)
    out = out[:217*SR].copy()
    out[-SR:] *= np.linspace(1,0,SR)[:,None]
    loud,peak = q.measure(out)
    out *= 10**(min(-19.5-loud,-2-peak)/20)
    assert np.isfinite(out).all() and abs(out).max()<.94
    return out


def excerpt(x,start,end):
    clip = x[start*SR:end*SR].copy()
    clip[:round(.025*SR)] *= np.linspace(0,1,round(.025*SR))[:,None]
    clip[-round(.30*SR):] *= np.linspace(1,0,round(.30*SR))[:,None]
    return clip


def compare(x, old):
    # Twelve seconds per version, no gaps. Each pair is matched independently.
    clips = []
    for start in (36,60,168):
        pair = [excerpt(src,start,start+12) for src in (old,x)]
        levels = [q.measure(y) for y in pair]
        target = min(-20,min(l-t for l,t in levels)-2)
        for y,(l,t) in zip(pair,levels):
            clips.append(y*10**((target-l)/20))
    p.export("06-07", np.concatenate(clips))
    decoded = study["read_audio"](HERE/"06-07.mp3")
    measured = np.array([q.measure(y)[0] for y in np.split(decoded,6)]).reshape(3,2)
    print("matched clips, LUFS",measured)
    assert np.max(abs(measured[:,0]-measured[:,1]))<.3


def deliver(audio):
    for ext,args in [("mp3",["-c:a","libmp3lame","-b:a","256k"]),
                     ("ogg",["-c:a","libvorbis","-q:a","7"]),
                     ("flac",["-c:a","flac","-sample_fmt","s32"])]:
        path = HERE/("fire-07."+ext)
        p.ffmpeg("-y","-f","f32le","-ar",str(SR),"-ac","2","-i","-",*args,str(path),
                 data=audio.astype("<f4").tobytes())
        y = study["read_audio"](path)
        assert y.shape == audio.shape and np.isfinite(y).all()
        level, tp = q.measure(y)
        print(ext,level,"LUFS",tp,"dBTP")
        assert tp < -1 and np.corrcoef(y[::4,0],audio[::4,0])[0,1] > .98
        del y
    for name,a,b in [("embers",57,99),("slime",153,181)]:
        p.export(name,excerpt(audio,a,b))
    compare(audio,study["read_audio"](PREV/"fire-06.flac").astype(np.float32))


if __name__=="__main__":
    deliver(mix())
