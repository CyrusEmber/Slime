"""Starfire 11: retain Fire 10's mix, substituting one new full-length cello take."""
from pathlib import Path
import json
import runpy
import numpy as np

HERE = Path(__file__).resolve().parent
ten = runpy.run_path(str(HERE.parent/"fire-10/mix.py"))
prev, p, q, study, v7, SR, BAR, START = (ten[k] for k in
    ("prev","p","q","study","v7","SR","BAR","START"))
extra_piano, contour = ten["extra_piano"],ten["contour"]
p.HERE = HERE


def cello():
    meta = json.loads((HERE/"cello.json").read_text(encoding="utf-8-sig"))
    assert [(t["category"], t["soundId"]) for t in meta["newTracks"]
            if t["instrumentId"]!="metronome"] == [("Muse Strings","106")]
    x = study["read_audio"](HERE/"cello.wav").astype(np.float32)
    assert x.shape==(123*SR,2) and np.isfinite(x).all() and 0 < abs(x).max() < 1
    target = prev["LEVELS"]["cello"].copy()
    target[71:75] = [22, 19, 16, 15]
    rms = x[:80*BAR].reshape(80,-1).std(axis=1)
    gain = np.clip(np.array(target)*.001/np.maximum(.001,rms),.15,6)
    anchors = np.column_stack((np.arange(80)+.25,np.arange(80)+.75)).ravel()
    x *= np.interp(np.arange(len(x))/BAR,anchors,np.repeat(gain,2))[:,None]
    return x


def mix():
    prev["verify_score"]()
    out = prev["accompaniment"]()
    out += extra_piano()
    # Retire percussion in stages while keeping the original tempo and pulse.
    beats = q.percussion()
    phase = (np.arange(len(beats))/SR-.16)%.75
    beats *= np.interp(phase,[0,.17,.29,.68,.735,.75],[1,1,0,0,1,1])[:,None]
    beats *= .0054/q.rms(beats)
    old = 64*BAR
    weight = contour(len(beats),[(8.8,1),(9.65,.78),(10.49,.50),(11.14,0)], START)
    out[old:old+len(beats)] += beats*(weight-1)
    for name,levels in prev["LEVELS"].items():
        stem = cello() if name=="cello" else prev["orchestral"](name, levels)
        if name.startswith("violin"):
            stem *= contour(len(stem), [(106.45,1),(107.35,.90),(108,.68),(109.5,1)])
        if name=="clarinet":
            stem *= contour(len(stem), [(106.5,1),(107.75,.93),(108.45,.84),(110.8,1)])
        out[START:] += stem
    out = out[:120*SR].copy()
    out[-SR:] *= np.linspace(1,0,SR)[:,None]
    loud, peak = q.measure(out)
    out *= 10**(min(-19.5-loud,-1.8-peak)/20)
    assert np.isfinite(out).all() and abs(out).max()<.94
    return out


def export(audio):
    for ext,args in [("mp3",["-c:a","libmp3lame","-b:a","256k"]),
                     ("ogg",["-c:a","libvorbis","-q:a","7"]),
                     ("flac",["-c:a","flac","-sample_fmt","s32"])]:
        path = HERE/("fire-11."+ext)
        p.ffmpeg("-y","-f","f32le","-ar",str(SR),"-ac","2","-i","-",*args,str(path),
                 data=audio.astype("<f4").tobytes())
        y = study["read_audio"](path)
        assert y.shape==audio.shape and np.isfinite(y).all()
        level,tp = q.measure(y)
        print(ext,len(y)/SR,level,"LUFS",tp,"dBTP")
        assert abs(level+19.5)<.25 and tp < -1 and np.corrcoef(y[::4,0],audio[::4,0])[0,1]>.98
    original = study["read_audio"](ten["HERE"]/"fire-10.flac")
    assert np.corrcoef(original[:105*SR:8,0],audio[:105*SR:8,0])[0,1]>.99999
    pair = [v7["excerpt"](x,102,116) for x in (original,audio)]
    stats = [q.measure(x) for x in pair]
    target = min(-20.5,min(l-t for l,t in stats)-2)
    p.export("coda-10-11",np.concatenate([x*10**((target-l)/20) for x,(l,_) in zip(pair,stats)]))
    levels = [q.measure(y)[0] for y in np.split(study["read_audio"](HERE/"coda-10-11.mp3"),2)]
    print("matched LUFS",levels)
    assert abs(levels[0]-levels[1])<.2
    solo = v7["excerpt"](cello(),102,116)
    loud,peak = q.measure(solo)
    p.export("cello-end",solo*10**(min(-22-loud,-2-peak)/20))


if __name__ == "__main__":
    export(mix())
