"""One sectional Ganjo mix of the locked Starfire 15 master. No score changes."""
from pathlib import Path
import runpy

import numpy as np

HERE = Path(__file__).resolve().parent
v = runpy.run_path(str(HERE.parent/"fire-15/mix.py"))
SR, N, p, q, read, db = (v[k] for k in ("SR","N","p","q","read","db"))

# Restore the natural pick on the answering phrases. Elsewhere retain E,
# including the upper voices, opening, low strings, relay bed and coda.
# Seconds, end (exclusive), dB relative to the unprocessed banjo.
OPEN = [(12,24,-1.5), (52.5,54,-1.5), (60,72,-3.5), (72,84,-2)]


def render():
    locked = read(v["HERE"]/"fire-15.flac").astype(float)
    assert locked.shape == (N,2)
    # Tap the identical source before and after the 15 transient processor.
    raw = []
    def capture(x, events):
        raw.append(x.copy())
        return v["shaped"](x, events)

    _, processed = v["banjo_and_bed"](capture)
    assert [len(x)//SR for x in raw] == [12,12,36,24,12]
    dry = np.zeros_like(locked)
    for start, x in zip((0,12,48,84,108), raw, strict=True):
        dry[start*SR:start*SR+len(x)] = x

    # Smooth fader changes during the decay before the next 157 ms pickup.
    delta = np.zeros_like(locked)
    ramp = np.sin(np.linspace(0,np.pi/2,round(.085*SR)))**2
    for start, stop, gain in OPEN:
        region = slice(round(start*SR),round(stop*SR))
        weight = np.ones(len(dry[region]))
        weight[:len(ramp)] = ramp
        weight[-len(ramp):] = ramp[::-1]
        delta[region] = (dry[region]*db(gain)-processed[region])*weight[:,None]
        assert np.max(abs(delta[region])) > .001
    # 15 was mastered from -24.39 to -19.50 LUFS. Apply only the Banjo
    # difference at that gain, with no further bus processing or leveling.
    data = locked + db(4.89)*delta
    for a,b in [(0,12),(24,52.5),(54,60),(84,120)]:
        region = slice(round(a*SR),round(b*SR))
        assert np.array_equal(data[region],locked[region])
    assert abs(data).max()<.94 and np.isfinite(data).all()
    for ext,args in [("mp3",["-c:a","libmp3lame","-b:a","256k"]),
                     ("flac",["-c:a","flac","-sample_fmt","s32"])]:
        path = HERE/("fire-16."+ext)
        p.ffmpeg("-y","-f","f32le","-ar",str(SR),"-ac","2","-i","-",*args,str(path),
                 data=data.astype("<f4").tobytes())
        x = read(path)
        loud,peak = q.measure(x)
        print(ext,x.shape,loud,peak)
        assert x.shape == (N,2) and peak < -1 and abs(loud+19.5)<.5
        if ext=="flac":
            assert abs(x-data).max()<1e-6
        else:
            assert np.corrcoef(x.ravel(),data.ravel())[0,1]>.999


if __name__=="__main__":
    raise SystemExit("Use rebuild.py with a new destination to protect the accepted MP3.")
