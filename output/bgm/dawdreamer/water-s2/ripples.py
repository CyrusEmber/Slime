"""Water S2. Two pulses per bar, same four-bar duration in both meters.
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
# S2's falling piano figure, then a single answering tone.
# Keep the early notes under the reply like a half-pedal.
bars = [
    ((69,64,62,55),74,48,43),
    ((76,71,67,48),71,49,41),
    ((69,64,60,53),72,45,40),
    ((74,69,64,50),69,43,33),
]


def render(meter):
    split = 6 / meter
    events = []
    for bar,(fall,reply,accent,answer) in enumerate(bars):
        start = bar*2 + .045
        release = 1.52 if bar==3 else 1.89
        for pitch,phase,vel in zip(fall,(0,.135,.335,.625),(accent,31,23,18),strict=True):
            offset = phase*split
            events.append((start+offset,release-offset,pitch,vel))
        events.append((start+split,release-split,reply,answer))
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
    path = here/f'S2-ripple-{meter}8.wav'
    sf.write(path,np.tile(x,(4,1)),sr,subtype='PCM_24')
    audio,rate = sf.read(path,dtype='int32')
    assert rate==44100 and audio.shape==(32*sr,2)
    assert .2 < np.max(abs(audio/2**31)) < .81
    for repeat in np.split(audio,4):
        assert np.array_equal(repeat,audio[:8*sr])
        assert not repeat[0].any() and not repeat[-1].any()
    print(meter,'4 identical 8s phrases',np.sqrt(np.mean(x*x)))



for meter in (5,6):
    render(meter)

