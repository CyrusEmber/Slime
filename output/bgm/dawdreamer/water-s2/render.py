"""Water S2. One four-bar piano phrase, printed four times.
Alexander Holm, Salamander Grand Piano, CC BY 3.0, transposed and mixed.
https://github.com/Tonejs/audio/tree/master/salamander
https://creativecommons.org/licenses/by/3.0/
"""
from pathlib import Path
import runpy
import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt, oaconvolve

here = Path(__file__).resolve().parent
keys = runpy.run_path(str(here.parent/'water-motif-02/render.py'))
sr = keys['SR']
# 5/8, quarter = 75. A D E B above two descending ripples, then a suspended answer.
# Time and duration in seconds, MIDI key, touch. Each ripple spreads out and softens.
events = [
    (.045,1.91,69,48), (.227,1.70,64,32), (.47,1.46,62,22),
    (.85,1.12,55,21), (1.245,1.71,74,47),
    (2.045,1.92,76,49), (2.227,1.72,71,31), (2.47,1.49,67,22),
    (2.85,1.11,48,21), (3.245,1.25,71,40),
    (4.045,1.85,69,43), (4.23,1.67,64,30), (4.47,1.44,60,20),
    (4.85,1.12,53,21), (5.245,1.45,72,40), (5.645,1.07,76,37),
    (6.045,1.43,74,42), (6.24,1.26,69,30), (6.51,1.04,64,24),
    (6.875,.71,50,18)]
x = keys['render'](events,9)[:sr*8]
x = sosfilt(butter(2,[45,6800],fs=sr,btype='bandpass',output='sos'),x,axis=0)
# Short stereo room around the acoustic piano only.
t = np.arange(sr*2)/sr
ir = np.random.default_rng(1).normal(size=(len(t),2))*np.exp(-3.1*t[:,None])
ir[:1200] = 0
ir = sosfilt(butter(2,3500,fs=sr,output='sos'),ir,axis=0)
wet = oaconvolve(x,ir,axes=0)[:len(x)]
x += .42*wet*np.linalg.norm(x)/np.linalg.norm(wet)
x[-sr//2:] *= np.cos(np.linspace(0,np.pi/2,sr//2))[:,None]**2
x *= min(.80/np.max(abs(x)),.089/np.sqrt(np.mean(x*x)))
path = here/'S2.wav'
sf.write(path,np.tile(x,(4,1)),sr,subtype='PCM_24')
audio,rate = sf.read(path,dtype='int32')
assert rate==44100 and audio.shape==(32*sr,2)
assert .2 < np.max(abs(audio/2**31)) < .81
for repeat in np.split(audio,4):
    assert np.array_equal(repeat,audio[:8*sr])
    assert not repeat[0].any() and not repeat[-1].any()
print('4 identical 8s phrases',np.sqrt(np.mean(x*x)))


