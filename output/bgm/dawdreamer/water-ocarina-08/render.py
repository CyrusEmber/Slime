"""A08. Stereo late reflections on the complete A07 Peruvian performances.
Same piano (Salamander, Alexander Holm, CC BY 3.0) and automation as A07.
https://github.com/Tonejs/audio/tree/master/salamander
https://creativecommons.org/licenses/by/3.0/
"""
from pathlib import Path
import json
import runpy
import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
OLD = HERE.parent/'water-ocarina-07'
take = runpy.run_path(str(OLD/'render.py'))
ref, sr = take['ref'], take['SR']
match, loud = ref['match'], ref['loud']


def space(voice):
    rng = np.random.default_rng(820)
    t = np.arange(3*sr)/sr
    n = len(voice)+len(t)
    f = np.fft.rfftfreq(n,1/sr)
    signal = np.fft.rfft(voice.mean(axis=1),n)
    sides = []
    for channel in range(2):
        u = np.maximum(0,t-.045-.006*channel)
        swell = (1-np.exp(-u/.055))**2
        response = np.zeros_like(signal)
        for decay,corner,gain in [(2.85,2600,1),(1.58,6200,.44)]:
            tail = rng.normal(size=len(t))*swell*10**(-3*u/decay)
            response += gain*np.fft.rfft(tail,n)/(1+(f/corner)**4)
        response *= f**2/(f**2+310**2)
        sides.append(np.fft.irfft(response*signal,n)[:len(voice)])
    return np.column_stack(sides)


def surface():
    """Restore only the A16 reference without the historical A/B auditions."""
    take['take']()
    audio, rate = sf.read(OLD/'Upper.wav')
    assert rate == sr and audio.shape == (18*sr, 2)
    notes = take['player'].prior['notes']
    assert len(notes) == 29
    for t, key, _ in notes:
        w = audio[int((t+.19)*sr):int((t+.32)*sr)].mean(axis=1)
        assert w.std() > .001
        hz = np.argmax(abs(np.fft.rfft(w*np.hanning(len(w)), sr)))
        assert abs(1200*np.log2(hz/440)-100*(key+12-69)) < 45, (t,key,hz)
    main(reference_only=True)


def main(reference_only=False):
    anchors = [(0,-1.3),(.9,.4),(1.15,-.8),(1.51,1.4),(1.95,.2),
               (2.98,-.6),(3.32,.2),(3.67,-4),(3.79,-2.3),(4.6,-1.3),
               (5.17,-.8),(6.4,-2.2),(6.65,-1.5),(7.08,-6.5),
               (7.5,-2.6),(8.36,-.7),(9.04,.5),(9.59,1.3),(10.4,0),
               (11.16,-3.3),(11.37,-.7),(12.1,.2),(12.42,-.7),
               (12.71,1),(13.08,-.3),(13.9,-2),(14.3,-.6),
               (14.72,-2),(15.18,-9)]
    gain = 10**(np.interp(np.arange(18*sr)/sr,*np.array(anchors).T)/20)
    src = ref['src']
    right,both = src['perform'](*src['SCORES']['A'])
    piano = match(both-right,-29)
    report = {}
    for name,key in [('Peruvian','peru'),('Upper','upper')]:
        if reference_only and name != 'Upper':
            continue
        a,r = sf.read(OLD/(name+'.wav'))
        assert r==sr and a.shape==(18*sr,2)
        dry = match(a*gain[:,None],-21)
        room = match(ref['reflections'](dry),-31)
        voice = match(dry+room,-23.5)
        wet = match(space(dry),-30.5)
        new = match(voice+piano+wet,-20)
        new[-sr//2:] *= np.linspace(1,0,sr//2)[:,None]
        if reference_only:
            assert abs(loud(new)+20)<.1 and abs(new).max()<.98 and np.corrcoef(new.T)[0,1]>.5
            sf.write(HERE/'upper.wav',new,sr,subtype='PCM_24')
            return
        old,r = sf.read(OLD/(key+'.mp3'))
        assert r==sr and np.corrcoef(old.ravel(),(voice+piano).ravel())[0,1]>.99
        sf.write(HERE/(key+'.wav'),new,sr,subtype='PCM_24')
        for suffix,data in [('',new),('-AB',np.concatenate([old,new]))]:
            path = HERE/(key+suffix+'.mp3')
            sf.write(path,data,sr)
            y,r = sf.read(path)
            assert r==sr and y.shape==data.shape and np.isfinite(y).all()
            assert .1<abs(y).max()<.98
        prev,after=np.split(y,2)
        levels = [loud(prev),loud(after)]
        assert abs(levels[0]-levels[1])<.1
        corr = float(np.corrcoef(after.T)[0,1])
        assert corr>.5
        report[key]=dict(lufs=levels,correlation=corr,peak=float(abs(after).max()))
        print(key,report[key])
    (HERE/'check.json').write_text(json.dumps(report,indent=2))


if __name__=='__main__':
    import sys
    if '--surface' in sys.argv:
        surface()
    else:
        main()
