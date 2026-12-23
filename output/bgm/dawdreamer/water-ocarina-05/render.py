"""Distance study for Water A. Full Nordic v2 performance from take 04.
Piano: Alexander Holm, Salamander, CC BY 3.0. Retuned, enveloped and mixed.
https://github.com/Tonejs/audio/tree/master/salamander
https://creativecommons.org/licenses/by/3.0/
"""
from pathlib import Path
import json
import runpy
import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
OLD = HERE.parent/'water-ocarina-04'
base = runpy.run_path(str(OLD/'render.py'))
src, sr, match, loud = (base[k] for k in ('src','SR','match','loudness'))


def read(name):
    y, rate = sf.read(OLD/name)
    assert rate == sr and y.shape == (18*sr,2)
    return y


def reflections(dry):
    rng = np.random.default_rng(705)
    t = np.arange(2*sr)/sr
    delay = .027
    size = len(dry)+len(t)
    f = np.fft.rfftfreq(size,1/sr)
    source = np.fft.rfft(dry.mean(axis=1),size)
    spread = []
    for ch in range(2):
        transfer = np.zeros(len(f),complex)
        for cutoff,decay,gain in [(3900,1.72,1),(8000,.81,.35)]:
            u = np.maximum(t-delay,0)
            ir = rng.normal(size=len(t))*(1-np.exp(-u/.035))*10**(-3*u/decay)
            for ms,level in [(29,3),(41,2.3),(58,1.7),(77,1.3)]:
                ir[round((ms+rng.uniform(-2,2))*sr/1000)] += level
            transfer += gain*np.fft.rfft(ir,size)/(1+(f/cutoff)**4)
        transfer *= f**2/(f**2+240**2)
        spread.append(np.fft.irfft(source*transfer,size)[:len(dry)])
    return np.column_stack(spread)


def main():
    old = read('piano.mp3')
    # Reduce close air by about 8 dB, preserving the complete phrases.
    dry = .60*match(read('clear.wav'),-21)+.40*read('breath.wav')
    wet = match(reflections(dry),-31)
    voice = match(dry+wet,-23.5)
    right,both = src['perform'](*src['SCORES']['A'])
    piano = match(both-right,-29)
    take = match(voice+piano,-20)
    take[-sr//2:] *= np.linspace(1,0,sr//2)[:,None]
    sf.write(HERE/'distance.wav',take,sr,subtype='PCM_24')
    for name,data in [('distance',take),('compare',np.concatenate((old,take)))]:
        path = HERE/(name+'.mp3')
        sf.write(path,data,sr)
        y,rate = sf.read(path)
        assert rate==sr and y.shape==data.shape and np.isfinite(y).all()
        assert .1<np.max(abs(y))<.98
        assert min(np.mean(x*x) for x in np.split(y[-18*sr:-3*sr],15))>1e-6
    levels = [loud(x) for x in np.split(y,2)]
    assert abs(levels[0]-levels[1])<.1
    report = dict(levels=levels,peak=float(abs(y).max()),delay_ms=27)
    print(report)
    (HERE/'check.json').write_text(json.dumps(report,indent=2))


if __name__=='__main__':
    main()
