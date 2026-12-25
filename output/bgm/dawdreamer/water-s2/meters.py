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
# Keep the original S2 pitch collection and pair the responses with inner voices.
# Four bars of two seconds each, 3+2 versus 3+3. No independent passing attacks.
bars = [
    ([(55,25),(64,29),(69,48)], [(62,29),(74,41)]),
    ([(48,23),(67,32),(76,47)], [(67,25),(71,40)]),
    ([(53,24),(64,29),(69,45)], [(60,25),(72,39)]),
    ([(50,22),(69,29),(74,45)], [(64,27),(69,34)]),
]


def render(meter):
    split = 2 * 3 / meter
    events = []
    for bar,(first,reply) in enumerate(bars):
        for offset,tones,span in [(0,first,split),(split,reply,2-split)]:
            for index,(note,touch) in enumerate(tones):
                onset = bar*2 + offset + .03 + .009*index
                hold = span - .18
                if bar==3 and offset:
                    hold = span - .36
                events.append((onset,hold,note,touch))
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
    path = here/f'S2-{meter}8.wav'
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
