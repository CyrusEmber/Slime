"""Water S5. Unchanged S4 piano (Alexander Holm Salamander CC BY 3.0,
https://github.com/Tonejs/audio/tree/master/salamander) with a newly
performed Peruvian ocarina line using the A06 Decent Sampler setup."""
from pathlib import Path
import sys, runpy
import mido
import numpy as np
import soundfile as sf
from scipy import signal

HERE = Path(__file__).resolve().parent
BASE = HERE.parent
SR = 44100
# Six eighth notes per two seconds. Two matching pickups, different landings.
line = [(.693,69,.36,68),(1.016,74,1.26,80),(2.344,76,.69,85),(2.998,71,.78,73),
        (4.693,69,.36,68),(5.016,74,1.26,79),(6.344,71,.69,75),(6.998,67,.64,64)]


def perform():
    events = []
    for t,key,length,v in line:
        events.extend([(mido.Message('note_on',note=key,velocity=v),t),
                       (mido.Message('note_off',note=key,velocity=0),t+length)])
    events.sort(key=lambda pair:pair[1])
    mid = mido.MidiFile(ticks_per_beat=1000)
    track = mid.add_track()
    track.append(mido.MetaMessage('set_tempo',tempo=666667))
    track.append(mido.MetaMessage('time_signature',numerator=6,denominator=8))
    prev = 0
    for msg,t in events:
        tick = round(t*1500)
        track.append(msg.copy(time=tick-prev))
        prev = tick
    track.append(mido.MetaMessage('end_of_track',time=12000-prev))
    mid.save(HERE/'breath.mid')
    api = runpy.run_path(str(BASE/'water-ocarina-06/render.py'))
    api['prior']['events'] = events
    api['perform'].__globals__['HERE'] = HERE
    api['perform'](duration=10)


def mix():
    p,sr = sf.read(BASE/'water-s4/S4.wav')
    w,rate = sf.read(HERE/'Peruvian.wav')
    assert sr==rate==SR and p.shape==(8*SR,2)
    for start,key,length,_ in line:
        a = w[round((start+.07)*SR):round((start+.25)*SR)].mean(axis=1)
        hz = np.argmax(abs(np.fft.rfft(a*np.hanning(len(a)),SR)))
        assert abs(1200*np.log2(hz/440)-100*(key-69)) < 50,(key,hz)
    w = signal.sosfilt(signal.butter(2,[200,7000],fs=SR,btype='bandpass',output='sos'),w[:len(p)],axis=0)
    t = np.arange(SR*2)/SR
    ir = np.random.default_rng(5).normal(size=(len(t),2))*np.exp(-3.1*t[:,None])
    ir[:1200] = 0
    ir = signal.sosfilt(signal.butter(2,3500,fs=SR,output='sos'),ir,axis=0)
    wet = signal.oaconvolve(w,ir,axes=0)[:len(w)]
    w += .44*wet*np.linalg.norm(w)/np.linalg.norm(wet)
    w[-SR//4:] *= np.cos(np.linspace(0,np.pi/2,SR//4))[:,None]**2
    w *= .069/np.sqrt(np.mean(w*w))
    x = .64*p+w
    assert np.isfinite(x).all() and .15<abs(x).max()<.88
    sf.write(HERE/'S5.wav',np.tile(x,(2,1)),SR,subtype='PCM_24')
    audio,rate = sf.read(HERE/'S5.wav',dtype='int32')
    assert rate==SR and audio.shape==(16*SR,2)
    assert np.array_equal(audio[:8*SR],audio[8*SR:])
    assert not audio[0].any() and not audio[-1].any()
    print('8 notes verified, identical repeats, peak',abs(x).max())


if __name__=='__main__':
    if '--mix-only' not in sys.argv:
        perform()
    mix()
