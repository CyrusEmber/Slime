"""Starfire 06: phrase-level entrances, real second parts and two-handed piano."""
import json
from pathlib import Path
import runpy
import numpy as np

HERE = Path(__file__).resolve().parent
PREV = HERE.parent/"fire-05"
old = runpy.run_path(str(PREV/"mix.py"))
p, q, study = old["p"], old["q"], old["study"]
SR, BAR, START = old["SR"], old["BAR"], old["START"]
p.HERE = HERE

# Piano has the bass to itself in 33–36. The right hand answers on the second beat.
KEYS = {
    33: (["F2:3:51 C3:3:41", "C3:3:48 G2:3:38", "G2:3:50 D3:3:42", "D3:5:48 r:1",
          "E3:3:41 r:3", "F3:3:42 r:3", "G2:3:43 D3:3:38", "A2:5:43 r:1"],
         ["r:3 A3+:1:50 C4+:1:56 E4:1:62", "G4:2:62 E4:1:54 r:3",
          "r:3 B3+:1:50 D4+:1:56 F4:1:60", "A4:2:62 F4:1:51 D4:3:49",
          "r:3 B3+:1:51 E4:2:56", "r:3 C4+:1:56 F4:2:58",
          "D4:2:56 B3:1:46 r:3", "C4+:2:51 E4:1:47 A3:3:44"]),
    89: (["D3:3:45 r:3","G2:3:46 r:3","F2:3:45 r:3","C3:3:45 r:3",
          "E3:2:44 r:1 B2:2:36 r:1","F3:2:44 r:1 C3:2:37 r:1",
          "G2:2:46 r:1 D3:2:39 r:1","A2:3:51 r:3"],
         ["r:3 A3+:1:49 C4:2:56","B3+:1:46 D4:2:55 r:3",
          "r:3 A3+:1:49 C4:2:56","E4:3:55 r:3",
          "r:2 G3+:1:48 B3:2:52 r:1","r:2 A3+:1:49 C4:2:54 r:1",
          "r:2 B3+:1:50 D4:2:57 r:1","C4+:1:58 E4+:1:62 A4:1:68 r:3"]),
}
# Relative levels per eight bars. The second cello stays below the long solo.
LEVELS = dict(old["LEVELS"])
LEVELS["cello"] = [0,23,20,18,19,36,35,31,22,0,21,23,24,27,25,21,24,0]
LEVELS["cello2"] = [0]*5 + [20,21,18] + [0]*6 + [19,0,0,0]
LEVELS["violin2"] = [0]*8 + [16,0,0,0,0,17,19,0,0,0]
PAN = {"violin":-.09, "violin2":.21, "cello":.08, "cello2":-.26, "clarinet":0}


def accompaniment():
    # Keep the two complete slime quotations, the original banjo and drum gestures.
    bed = old["bed"]()
    ref = old["piano"](1,old["groups"][1][0])
    key_gain = .021 / q.rms(ref)
    for i in (4,5,6,7,11,13,14):
        prev = old["piano"](i, old["groups"][i][0])*old["GAIN"][i][0]*key_gain
        first = i*8+1
        start = i*8*BAR
        if first in KEYS:
            left,right = KEYS[first]
            layer = p.room(p.play(left,True)+p.play(right))
            layer *= (.022 if first==33 else .016)/q.rms(layer)
            if first==33:
                listen("piano",layer)
        else:
            # Pull back the piano bed when low strings take the inner voice.
            layer = prev * {5:.78,6:.48,7:.72,13:.87,14:.62}[i]
        bed[start:start+len(prev)] += layer-prev
    return bed


def stem(name):
    root = PREV if name in ("violin","clarinet") else HERE
    part = name.rstrip("2")
    meta = json.loads((root/(name+".json")).read_text(encoding="utf-8-sig"))
    assert [(t["category"],t["soundId"]) for t in meta["newTracks"]
            if t["instrumentId"]!="metronome"] == [study["SOUNDS"][part]]
    x = study["read_audio"](root/(name+".wav")).astype(np.float32)
    assert x.shape == (219*SR,2) and np.isfinite(x).all() and 0 < abs(x).max()<1
    levels = np.sqrt(np.mean(x[:144*BAR].reshape(144,-1)**2,axis=1))
    anchors = np.column_stack((np.arange(144)+.22,np.arange(144)+.78)).ravel()
    gains = np.zeros(144)
    for i, target in enumerate(LEVELS[name]):
        sl = slice(i*8,i*8+8)
        active = levels[sl]
        if target == 0:
            continue
        valid = active[active>.001]
        assert len(valid), (name,i)
        ref = np.percentile(valid,75)
        # Preserve the ring into rests. Never boost a bar of tail as if it were a note.
        weight = target*.001 / ref
        gains[sl] = weight * np.clip(ref/np.maximum(.0012,active),.32,1.95)**.78
    if name in ("violin","clarinet"):
        ride = {"violin":[1.55,1.08,1,.96,.88,.88,1,.94],
                "clarinet":[.87,.76,.80,.81,1.32,1.30,.84,.78]}[name]
        ref = np.interp(np.arange(8*BAR)/BAR,np.arange(8)+.5,ride)
        gains[8:16] = np.array(ride)*LEVELS[name][1]*.001*np.sqrt(15/12)/q.rms(x[8*BAR:16*BAR]*ref[:,None])
    if name == "cello":
        gains[56:64] *= np.linspace(1.1,.84,8)
        gains[103] = gains[102]
    x *= np.interp(np.arange(len(x))/BAR,anchors,np.repeat(gains,2))[:,None]
    x *= [1-PAN[name],1+PAN[name]]
    print(name,"peak",abs(x).max())
    return x


def listen(name,x):
    clip = x.copy()
    clip[:480] *= np.linspace(0,1,480)[:,None]
    clip[-SR:] *= np.linspace(1,0,SR)[:,None]
    p.export(name,clip * min(.072/q.rms(clip),.80/abs(clip).max()))


def mix():
    out = accompaniment()
    for name,first,last in [("cello",41,64),("violin",105,120)]:
        x = stem(name)
        y = stem(name+"2")
        sl = slice((first-1)*BAR,last*BAR+SR)
        listen(name+"-duo", x[sl]+y[sl])
        out[START:] += x+y
        del x,y
    out[START:] += stem("clarinet")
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
        path = HERE/("fire-06."+ext)
        p.ffmpeg("-y","-f","f32le","-ar",str(SR),"-ac","2","-i","-",*args,str(path),
                 data=audio.astype("<f4").tobytes())
        y = study["read_audio"](path)
        assert y.shape == audio.shape and np.isfinite(y).all()
        level, tp = q.measure(y)
        print(ext,level,"LUFS",tp,"dBTP")
        assert tp < -1 and np.corrcoef(y[::4,0], audio[::4,0])[0,1] > .98
        del y
    for label,begin,end in [("embers",57,101), ("slime",142,184), ("keys-in-mix",48,61)]:
        clip = audio[begin*SR:end*SR].copy()
        clip[:480] *= np.linspace(0,1,480)[:,None]
        clip[-SR:] *= np.linspace(1,0,SR)[:,None]
        p.export(label,clip)


if __name__ == "__main__":
    deliver(mix())
