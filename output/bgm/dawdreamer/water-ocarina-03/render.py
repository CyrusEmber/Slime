"""Nordic Ocarina v2 glide audition. Same MIDI and piano as water-ocarina-02."""
from pathlib import Path
import json
import runpy
import sys
import mido
import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
OLD = HERE.parent/'water-ocarina-02'
base = runpy.run_path(str(OLD/'render.py'))
SR, src = base['SR'], base['src']
match, loudness = base['match'], base['loudness']


def midi_events():
    t = 0
    for msg in mido.MidiFile(OLD/'A.mid'):
        t += msg.time
        if not msg.is_meta:
            yield msg, t


def render():
    preset, _ = base['presets']()
    for element, field in [(preset.find('groups'),'glideTime'),
                           (preset.find(".//*[@label='Glide']"),'value')]:
        assert element.get(field) == '0.18'
        element.set(field,'0.05')
    plugin = base['load_plugin'](str(base['VST']))
    base['load_state'](plugin,plugin.raw_state,preset)
    messages = [(bytes(msg.bytes()),t) for msg,t in midi_events()]
    y = plugin(messages,duration=18,sample_rate=SR,num_channels=2,buffer_size=128).T
    assert np.isfinite(y).all() and .001 < abs(y).max() < 1
    sf.write(HERE/'Nordic50.wav',y,SR,subtype='FLOAT')


def compare():
    y, rate = sf.read(HERE/'Nordic50.wav')
    assert y.shape == (18*SR,2) and rate == SR
    cents = []
    for msg,t in midi_events():
        if msg.type == 'note_on':
            win = y[int((t+.19)*SR):int((t+.32)*SR)].mean(axis=1)
            hz = np.argmax(abs(np.fft.rfft(win*np.hanning(len(win)),SR)))
            cents.append(float(1200*np.log2(hz/440)-100*(msg.note-69)))
    assert len(cents)==29 and max(map(abs,cents))<45, cents
    report = dict(preset='Nordic Ocarina v2',engine='Decent Sampler VST3',
                  glide_ms=50, pitch_cents=cents)
    y[-SR//2:] *= np.linspace(1,0,SR//2)[:,None]
    right,hands = src['perform'](*src['SCORES']['A'])
    solo = match(y,-21)
    for name,clip in [('solo',solo),('piano',match(solo+match(hands-right,-29),-20))]:
        old,r = sf.read(OLD/('Nordic-'+name+'.mp3'))
        assert r==SR and old.shape==clip.shape
        for suffix,data in [('',clip),('-AB',np.concatenate([old,clip]))]:
            path = HERE/(name+suffix+'.mp3')
            sf.write(path,data,SR)
            a,r = sf.read(path)
            assert a.shape==data.shape and r==SR and .1<abs(a).max()<.99
        levels = [loudness(part) for part in np.split(a,2)]
        assert abs(levels[0]-levels[1])<.25
        report[name+'_LUFS']=levels
        print(name,levels)
    print('Maximum pitch error (cents)',max(map(abs,cents)))
    (HERE/'check.json').write_text(json.dumps(report,indent=2))


if __name__ == '__main__':
    if '--mix-only' not in sys.argv:
        render()
    compare()
