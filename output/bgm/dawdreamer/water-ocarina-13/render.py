"""A13 林间清泉. Same performances and sample credits as A11."""
import runpy
from pathlib import Path
import numpy as np
import soundfile as sf

here = Path(__file__).resolve().parent
base = here.parent/'water-ocarina-11'
a = runpy.run_path(str(base/'render.py'))
sr, match, loud = (a[k] for k in ('sr','match','loud'))
ref, rate = sf.read(base/'upper.wav')
flute, rate2 = sf.read(base/'bass.wav')
assert rate == rate2 == sr and ref.shape == (18*sr,2)
n = len(ref)
voice = a['old']['lead'](dry_only=True)
harp = a['harp'](True,dry_only=True)

# Shared stereo reflections and a diffuse tail with faster treble decay.
rng = np.random.default_rng(1311)
t = np.arange(2*sr)/sr
f = np.fft.rfftfreq(len(t),1/sr)[:,None]
noise = np.fft.rfft(rng.normal(size=(len(t),2)),axis=0)
mid = 1/(1+(f/3500)**4)
hp = f**2/(f**2+210**2)
ir = np.zeros((len(t),2))
for band,rt in [(mid,1.8),((1-mid)/(1+(f/7900)**4),1.14)]:
    ir += np.fft.irfft(noise*band*hp,axis=0)*10**(-3*t[:,None]/rt)
ir *= np.clip((t-.012)/.042,0,1)[:,None]
ir /= np.linalg.norm(ir,axis=0)
for ms,left,right in [(0,.42,.24),(7,.15,.38),(16,.29,.12),(27,-.16,.20),(39,.12,-.14)]:
    ir[round(ms*sr/1000)] += [left,right]
size = 1 << (n+len(ir)-1).bit_length()
room = np.fft.rfft(ir,size,axis=0)

def place(x,level,delay,send):
    assert x.shape==ref.shape
    wet = np.fft.irfft(np.fft.rfft(x.mean(axis=1),size)[:,None]*room,axis=0)
    d = round(delay*sr/1000)
    wet = np.pad(wet[:n-d],((d,0),(0,0)))
    return match(match(x,level)+match(wet,level+send),level)

y = place(voice,-23,35,-13) + place(harp,-26,18,-9) + place(flute[:n],-33,8,-7)
y = .93*y+.07*y.mean(axis=1,keepdims=True)
y[-sr//2:] *= np.linspace(1,0,sr//2)[:,None]
y = match(y,loud(ref))
assert np.isfinite(y).all() and abs(y).max()<.98
sf.write(here/'upper.wav',y,sr,subtype='PCM_24')
for name,data in [('upper',y),('A11-A13',np.concatenate([ref,y]))]:
    path = here/(name+'.mp3')
    sf.write(path,data,sr)
    decoded,r = sf.read(path)
    assert r==sr and decoded.shape==data.shape
    for x in np.split(decoded,len(data)//n):
        corr = np.corrcoef(x.T)[0,1]
        print(name,loud(x),corr,abs(x).max())
        assert abs(loud(x)-loud(ref))<.1 and corr>.5 and .1<abs(x).max()<.98
        assert all(np.std(s)>.001 for s in np.split(x[:15*sr],15))
