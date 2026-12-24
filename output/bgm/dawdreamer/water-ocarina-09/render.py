"""A09 and A10: same Peruvian A08 high performance, two accompaniments.
Etherealwinds Harp II CE, Etherealwinds & Versilian Studios, CC BY 4.0
https://versilian-studios.com/etherealwinds-harp/ https://creativecommons.org/licenses/by/4.0/
Salamander, Alexander Holm, CC BY 3.0 https://github.com/Tonejs/audio/tree/master/salamander
https://creativecommons.org/licenses/by/3.0/  Samples levelled, timed, faded and mixed.
"""
from pathlib import Path
import json, runpy
import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
OLD = HERE.parent/'water-ocarina-08'
TEN = HERE.parent/'water-ocarina-10'
take = runpy.run_path(str(OLD/'render.py'))
sr, match, loud, ref = (take[k] for k in ('sr','match','loud','ref'))
src = ref['src']
bars = src['SCORES']['A'][2].strip().splitlines()
starts = np.cumsum([0]+[float(row.split()[0]) for row in bars])


def lead(*, dry_only=False):
    # Rebuild A08 before its final gain and check against the saved master.
    anchors = [(0,-1.3),(.9,.4),(1.15,-.8),(1.51,1.4),(1.95,.2),
               (2.98,-.6),(3.32,.2),(3.67,-4),(3.79,-2.3),(4.6,-1.3),
               (5.17,-.8),(6.4,-2.2),(6.65,-1.5),(7.08,-6.5),
               (7.5,-2.6),(8.36,-.7),(9.04,.5),(9.59,1.3),(10.4,0),
               (11.16,-3.3),(11.37,-.7),(12.1,.2),(12.42,-.7),
               (12.71,1),(13.08,-.3),(13.9,-2),(14.3,-.6),
               (14.72,-2),(15.18,-9)]
    a,r = sf.read(take['OLD']/'Upper.wav')
    assert r==sr
    gain = 10**(np.interp(np.arange(len(a))/sr,*np.array(anchors).T)/20)
    dry = match(a*gain[:,None],-21)
    if dry_only:
        return dry
    voice = match(dry+match(ref['reflections'](dry),-31),-23.5)
    voice += match(take['space'](dry),-30.5)
    right,both = src['perform'](*src['SCORES']['A'])
    check = match(voice+match(both-right,-29),-20)
    check[-sr//2:] *= np.linspace(1,0,sr//2)[:,None]
    original,r = sf.read(OLD/'upper.wav')
    assert r==sr and abs(original-check).max()<2e-7
    return original,voice


def ripple_score():
    # Positions in eighths. Light pickups in the gaps at bars 2, 4 and 6.
    return [
        '0:50:64 1:57:45 2:65:49 3:69:55 4:64:40',
        '0:48:60 1:55:42 2:62:46 3:64:51 4:67:46 4.5:64:37',
        '0:43:59 1:50:43 2:59:48 3:62:51 4:57:38',
        '0:50:56 1:57:41 2:65:47 3.5:69:49 4:72:52 4.5:69:43',
        '0:53:62 1:60:44 2:65:51 3:69:57 4:72:48',
        '0:43:65 1:50:46 2:59:50 3:62:56 4:69:46 4.5:67:40',
        '0:45:61 1:52:41 2:60:51 3:64:50 4:57:40',
        '0:50:56 1:57:40 2:65:47 2.25:69:40 2.5:76:32',
    ]


def ripple():
    score = ripple_score()
    path = Path('production/.local/instruments/Harp/Samples')
    out = np.zeros((18*sr,2))
    rr = {}
    for i,line in enumerate(score):
        for token in line.split():
            pos,key,vel=token.split(':')
            k = int(key)
            name = 'C C# D D# E F F# G G# A A# B'.split()[k%12]+str(k//12-2)
            rr[k] = 3-rr.get(k,2)
            wav = path/f'EWHarp_Normal_{name}_v2_RR{rr[k]}.wav'
            x,r = sf.read(wav,always_2d=True)
            assert r==sr and x.shape[1]==2
            start = round(sr*(starts[i]+float(pos)*(starts[i+1]-starts[i])/5+.012))
            power = abs(x).max(axis=1)
            x = x[max(0,int(np.argmax(power>.04*power.max()))-140):][:len(out)-start]
            x *= (.084/np.sqrt(np.mean(x[:sr//6]**2)))*(int(vel)/64)**1.48
            t = np.arange(len(x))/sr
            x *= np.exp(-np.maximum(t-(.72 if i<7 else 1.35),0)/(.55 if i<7 else .85))[:,None]
            out[start:start+len(x)] += x
    return match(out+.18*match(take['space'](out),loud(out)),-29)


def main():
    original,voice = lead()
    harp = ripple()
    bass = [(starts[i]+.01,1.82,k,v) for i,k,v in
            [(0,38,43),(1,36,36),(2,43,34),(3,38,36),(4,41,40),(5,43,45),(6,45,38),(7,38,43)]]
    piano = match(src['piano']['render'](bass,18),-33)
    TEN.mkdir(exist_ok=True)
    tracks = [original]
    for folder,raw in [(HERE,voice+harp),(TEN,voice+harp+piano)]:
        mix = match(raw,-20)
        mix[-sr//2:] *= np.linspace(1,0,sr//2)[:,None]
        sf.write(folder/'upper.wav',mix,sr,subtype='PCM_24')
        sf.write(folder/'upper.mp3',mix,sr)
        tracks.append(mix)
    sf.write(HERE/'A08-A09-A10.mp3',np.concatenate(tracks),sr)
    report = {}
    for path,count in [(HERE/'upper.mp3',1),(TEN/'upper.mp3',1),(HERE/'A08-A09-A10.mp3',3)]:
        y,r=sf.read(path)
        assert r==sr and y.shape==(18*count*sr,2) and np.isfinite(y).all()
        assert .1<abs(y).max()<.98
        values = []
        for x in np.split(y,count):
            assert all(np.std(chunk)>.001 for chunk in np.split(x[:15*sr],15))
            assert np.corrcoef(x.T)[0,1]>.5
            values.append(loud(x))
        assert max(abs(v+20) for v in values)<.1 and np.ptp(values)<.1
        report[str(path.relative_to(HERE.parent))]=values
        print(path.name,values)
    (HERE/'check.json').write_text(json.dumps(report,indent=2))


if __name__=='__main__':
    main()
