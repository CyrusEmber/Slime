"""Render Starfire 14 from full-length MuseSounds performances and Ganjo.

Use score.py for clarinet-main, clarinet and violin. Render them and fire-09/{violin2,cello2}
with MuseSounds and --tracks-diff here. Reuse the complete fire-12 cello
recording in fire-13-arrange. Run from the project root with Python -B.
"""
from pathlib import Path
import runpy
import sys

import numpy as np

HERE = Path(__file__).resolve().parent
BANJO = HERE.parent / "fire-13-banjo"
sys.path.insert(0, str(BANJO))
rhythm = runpy.run_path(str(BANJO/"touch.py"))
album = runpy.run_path(str(HERE.parent/"fire-13/mix.py"))
recipe, p, q, SR, BAR, START, first = (
    album[k] for k in ("m", "p", "q", "SR", "BAR", "START", "first"))
read = album["study"]["read_audio"]
prev = recipe["prev"]
leaps = runpy.run_path(str(HERE/"score.py"))["LEAPS"]
DELAYED = (2, 5, 6, 13, 14, 34, 37, 38, 50, 53, 54)


def banjo():
    ref = first["line"](False)
    gain = 10**((q.measure(first["original_plucks"]())[0]-q.measure(ref)[0])/20)
    opening = rhythm["play"](rhythm["M"])
    opening_gain = 10**((q.measure(gain*ref[:8*BAR])[0]-q.measure(opening)[0])/20)
    response = recipe["d3"]["response"]
    echo = .92*q.rms(response([(53,2,.86),(57,1,.68),(60,3,.91)]))/q.rms(response(recipe["ANSWER"]))
    out = np.zeros((prev["N"], 2), np.float32)
    phrases = {0:first["LINE"][:8], 1:first["LINE"][8:], 4:recipe["RETURN"], 6:recipe["BUILD"]}
    t = np.arange(SR)/SR
    for k, phrase in phrases.items():
        mono = np.zeros(p.SLOT)
        for j, row in enumerate(phrase):
            bar = k*8+j+1
            keys = [(int(x[1])+1)*12+"C D EF G A B".index(x[0]) for x in row.split()]
            weight = [1,.92,1,.88,1.02,.94,1,.83][j]
            if 13 <= bar <= 16:
                weight *= [1,.87,.77,.62][bar-13]
            if k == 4:
                weight *= .96
            if k == 6:
                weight *= [.87,.87,.87,.85,.78,.71,.66,.48][j]
            if bar in recipe["IMITATION"]:
                # Follow the new high note a bar later, one octave down.
                weight = echo
                events = [(at,key,d,v) for at,d,(key,_,v) in
                          zip((0,1,2.5,4,5),(1,1,1.5,1,1),recipe["ANSWER"],strict=True)]
            elif bar in (11, 12):
                events = []
                at = 0
                for token in first["QUOTES"][bar].split():
                    key = (int(token[1])+1)*12+"C D EF G A B".index(token[0])
                    d = int(token[-1])
                    events.append((at,key,d,.86 if at == 0 else .91 if at == 3 else .68))
                    at += d
                assert at == 6
            elif bar == 56:
                events = [(0,keys[0],2,.86)]
            else:
                pattern = rhythm["DELAY"] if bar in DELAYED else rhythm["HOME"]
                events = [(at,keys[index],d,v) for at,index,d,v in pattern]
            for at,key,d,v in events:
                assert 0 <= at < at+d <= 6
                start = round(.157*SR + j*BAR + at*p.EIGHTH)
                env = np.minimum(t/.002,1)*np.exp(-np.maximum(t-(d*.25-.08),0)/.075)
                env[-960:] *= np.linspace(1,0,960)
                mono[start:start+SR] += recipe["d3"]["note"](key)*env*(v*weight)
        pos = k*8*BAR
        out[pos:pos+p.SLOT] += (gain if k else opening_gain)*p.room(mono[:,None]*[.78,1.16])
    assert np.max(abs(out[:8*BAR]-opening*opening_gain)) < 1e-6
    return out


def mix():
    prev["verify_score"]()
    # Retain the 13 piano, middle rests, hidden Slime and percussion automation.
    out = recipe["accompaniment"]()
    out -= recipe["linear_banjo"]()
    out += banjo()
    out += recipe["extra_piano"]()
    for i, layer in zip((16,24), album["middle_plucks"](), strict=True):
        out[i*BAR:i*BAR+len(layer)] -= layer
    beats = q.percussion()
    phase = (np.arange(len(beats))/SR-.16)%.75
    beats *= np.interp(phase,[0,.17,.29,.68,.735,.75],[1,1,0,0,1,1])[:,None]
    beats *= .0054/q.rms(beats)
    weight = recipe["contour"](len(beats),[(8.8,1),(9.65,.78),(10.49,.50),(11.14,0)],START)
    out[64*BAR:64*BAR+len(beats)] += beats*(weight-1)
    recipe["new_take"].__globals__["HERE"] = HERE.parent/"fire-13-arrange"
    prev["orchestral"].__globals__["HERE"] = HERE
    album["study"]["SOUNDS"]["clarinet-main"] = album["study"]["SOUNDS"]["clarinet"]
    for name, levels in prev["LEVELS"].items():
        targets = np.array(levels, dtype=float)
        if name == "clarinet":
            targets[4] *= .96
        for i in leaps.get(name, ()):
            targets[i-1] *= .96
        if name == "cello":
            stem = recipe["new_take"](name)
        elif name == "clarinet":
            stem = prev["orchestral"]("clarinet-main", targets)
            targets[[18,19,30]] = 0
            middle = prev["orchestral"]("clarinet", targets)
            curve = recipe["contour"](len(stem), [(24,0),(25,1),(50,1),(51,0)])
            stem += (middle-stem)*curve
        else:
            stem = prev["orchestral"](name, targets)
        if name.startswith("violin"):
            stem *= recipe["contour"](len(stem),[(106.45,1),(107.35,.90),(108,.68),(109.5,1)])
        if name == "clarinet":
            stem *= recipe["contour"](len(stem),[(106.5,1),(107.75,.93),(108.45,.84),(110.8,1)])
        out[START:] += stem
    out = out[:120*SR].copy()
    out[-SR:] *= np.linspace(1,0,SR)[:,None]
    loud, peak = q.measure(out)
    print("Premaster", loud, peak)
    out *= 10**(min(-19.5-loud,-1.8-peak)/20)
    assert np.isfinite(out).all() and abs(out).max() < .94
    return out


def main():
    data = mix()
    preview = read(HERE.parent/"fire-13-melody/03-spring.mp3")
    reference = read(HERE.parent/"fire-13/fire-13.mp3")
    for ext, args in [("mp3",["-c:a","libmp3lame","-b:a","256k"]),
                      ("flac",["-c:a","flac","-sample_fmt","s32"])]:
        path = HERE/("fire-14."+ext)
        p.ffmpeg("-y","-f","f32le","-ar",str(SR),"-ac","2","-i","-",*args,str(path),
                 data=data.astype("<f4").tobytes())
        y = read(path)
        assert y.shape == reference.shape == (120*SR,2) and np.isfinite(y).all()
        loud, peak = q.measure(y)
        start = y[:8*BAR].copy()
        start[:960] *= np.linspace(0,1,960)[:,None]
        start[-7200:] *= np.linspace(1,0,7200)[:,None]
        correlation = [float(np.corrcoef(x,z)[0,1]) for x,z in zip(start.T,preview.T)]
        print(ext, "LUFS / dBTP", loud, peak, "M+3 L/R", correlation)
        assert peak < -1 and abs(loud+19.5) < .5 and min(correlation) > .999
        for lo,hi in [(25,47),(61,71),(85,99),(111,119)]:
            section = slice(lo*SR,hi*SR)
            match = np.corrcoef(reference[section].ravel(),y[section].ravel())[0,1]
            print(lo,hi,"unchanged",round(float(match),6))
            assert match > .995
        assert y[-SR//4:].std() < .001


if __name__ == "__main__":
    main()
