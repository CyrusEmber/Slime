"""Water S1. One four-bar piano phrase, printed four times.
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
# 5/8, quarter = 75. Left hand keeps the same spacing under each answer.
left = [(0,41,38), (1,48,31), (5,43,36), (6,50,29),
        (10,40,34), (11,47,28), (15,38,35), (16,45,27)]
right = [(0,69,53,2.92), (3,74,48,1.92), (5,76,52,2.93), (8,71,44,1.86),
         (10,67,45,2.89), (13,69,41,1.93), (15,74,46,3.32)]
events = [(.04+i*.4,1.91-.4*(i%5) if i<15 else 1.31-.4*(i%5),k,v) for i,k,v in left]
events += [(.055+i*.4,d*.4,k,v) for i,k,v,d in right]
x = keys['render'](events,9)[:sr*8]
x = sosfilt(butter(2,[45,6800],fs=sr,btype='bandpass',output='sos'),x,axis=0)
# Short stereo room around the acoustic piano only.
t = np.arange(sr*2)/sr
ir = np.random.default_rng(1).normal(size=(len(t),2))*np.exp(-4.3*t[:,None])
ir[:1200] = 0
ir = sosfilt(butter(2,3500,fs=sr,output='sos'),ir,axis=0)
wet = oaconvolve(x,ir,axes=0)[:len(x)]
x += .23*wet*np.linalg.norm(x)/np.linalg.norm(wet)
x[-sr//2:] *= np.cos(np.linspace(0,np.pi/2,sr//2))[:,None]**2
x *= min(.80/np.max(abs(x)),.089/np.sqrt(np.mean(x*x)))
path = here/'S1.wav'
sf.write(path,np.tile(x,(4,1)),sr,subtype='PCM_24')
audio,rate = sf.read(path,dtype='int32')
assert rate==44100 and audio.shape==(32*sr,2)
assert .2 < np.max(abs(audio/2**31)) < .81
for repeat in np.split(audio,4):
    assert np.array_equal(repeat,audio[:8*sr])
    assert not repeat[0].any() and not repeat[-1].any()
print('4 identical 8s phrases',np.sqrt(np.mean(x*x)))
