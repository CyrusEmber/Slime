"""Starfire 10: retain the complete 09 performances and reshape the piano bed."""
from pathlib import Path
import runpy
import numpy as np

HERE = Path(__file__).resolve().parent
prev = runpy.run_path(str(HERE.parent / "fire-09/mix.py"))
SR, BAR, START = (prev[k] for k in ("SR", "BAR", "START"))
p, q, study, v7 = (prev[k] for k in ("p", "q", "study", "v7"))
p.HERE = HERE

# Measure, offset in eighths, duration in eighths, piano pitches low to high,
# velocities. Keep the original triads on 13, 16 and 19 and let the cello
# take the upper register. No new right-hand melody.
PIANO = [
    (2,  0, 4, "F3 A3 C4", (36,32,28)),
    (4,  0, 5, "D3 A3 F4", (38,31,26)),
    (6,  0, 4, "E3 G3 B3", (35,32,28)),
    (8,  0, 5, "D3 F3 A3", (39,32,29)),
    (10, 0, 4, "F3 A3 C4", (38,31,29)),
    (12, 0, 4, "C3 G3 E4", (40,33,27)),
    # Cadd9, G6, Cmaj7, Fadd9, Em7, Dm. The melody supplies extensions.
    (14, 0, 5, "C3 G3 D4", (46,39,34)),
    (15, 0, 5, "G2 D3 B3", (46,40,37)),
    (17, 0, 5, "C3 G3 B3", (46,39,35)),
    (20, 0, 5, "F2 C3 G3", (49,43,38)),
    (22, 0, 5, "E2 B2 G3", (46,40,36)),
    (24, 0, 5, "D2 A2 F3", (42,37,33)),
    # Hold across bar 73. The clarinet can re-enter without a coincident attack.
    (72, 3, 7, "D3 F3 A3", (47,42,40)),
    (74, 0, 5, "D3 F3 A3", (37,33,30)),
    (75, 0, 5, "F2 C3 A3", (37,32,29)),
    (77, 0, 5, "A2 E3 C4", (34,30,26)),
    (79, 0, 6, "D2 A2 F3", (32,28,24)),
]


def extra_piano():
    out = np.zeros((prev["N"], 2), np.float32)
    for measure, offset, length, chord, touch in PIANO:
        # Most chords are played nearly together. Roll D-F-A into the coda.
        block = np.zeros((p.SLOT, 2), np.float32)
        for index, (key, velocity) in enumerate(zip(chord.split(), touch, strict=True)):
            midi = 12*(1+int(key[1]))+"C D EF G A B".index(key[0])
            delay = round(((0,.49,.98)[index] if measure==72 else .010*index)*SR)
            hold = length*p.EIGHTH - delay - round(.035*SR)
            y = p.sample(midi)[:hold+round(.23*SR)].copy()
            y[hold:] *= np.exp(np.linspace(0,-6,len(y)-hold))[:,None]
            level = .062 if 13 <= measure <= 24 else .052
            block[delay:delay+len(y)] += y * (level*.78*(velocity/80)**1.65)
        start = START + (measure-1)*BAR + offset*p.EIGHTH
        out[start:start+3*SR] += p.room(block)[:3*SR]
    return out


def contour(n, marks, start=0):
    t = (np.arange(n)-start)/SR
    return np.interp(t, *zip(*marks)).astype(np.float32)[:,None]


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
        stem = prev["orchestral"](name, levels)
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
        path = HERE/("fire-10."+ext)
        p.ffmpeg("-y","-f","f32le","-ar",str(SR),"-ac","2","-i","-",*args,str(path),
                 data=audio.astype("<f4").tobytes())
        y = study["read_audio"](path)
        assert y.shape==audio.shape and np.isfinite(y).all()
        level,tp = q.measure(y)
        print(ext,len(y)/SR,level,"LUFS",tp,"dBTP")
        assert abs(level+19.5)<.25 and tp < -1 and np.corrcoef(y[::4,0],audio[::4,0])[0,1]>.98
    old = study["read_audio"](prev["HERE"]/"fire-09.flac")
    for name,start,end in [("opening",0,12),("handoff",16,38),("coda",102,116)]:
        pair = [v7["excerpt"](x,start,end) for x in (old,audio)]
        stats = [q.measure(x) for x in pair]
        match = min(-20.5,min(l-t for l,t in stats)-2)
        p.export(name,np.concatenate([x*10**((match-l)/20) for x,(l,_) in zip(pair,stats)]))
        levels = [q.measure(y)[0] for y in np.split(study["read_audio"](HERE/(name+".mp3")),2)]
        print(name,levels)
        assert abs(levels[0]-levels[1])<.25


if __name__ == "__main__":
    export(mix())
