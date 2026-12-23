"""Water A: Nordic Ocarina v2 (CC0), 50 ms, light room, modelled breath.
Piano: Alexander Holm, Salamander, CC BY 3.0. Same mix recipe as take 03.
https://github.com/Tonejs/audio/tree/master/salamander
https://creativecommons.org/licenses/by/3.0/
"""
from pathlib import Path
import json, runpy, sys
import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
OLD = HERE.parent/'water-ocarina-03'
prior = runpy.run_path(str(OLD/'render.py'))
base, src, SR = (prior[k] for k in ('base','src','SR'))
match, loudness = prior['match'], prior['loudness']
events = list(prior['midi_events']())
notes = [(t,msg.note,msg.velocity) for msg,t in events if msg.type=='note_on']
assert len(notes)==29


def render():
    preset, _ = base['presets']()
    preset.find('groups').set('glideTime','0.05')
    for label, value in [('Glide',.05),('Tone',.89),('Room',.16),('Ambient',.015)]:
        preset.find(f".//*[@label='{label}']").set('value',str(value))
    fx = preset.findall('effects/effect')
    fx[0].set('frequency','10480')
    fx[2].set('wetLevel','0.08')
    fx[3].set('wetLevel','0.09')
    plugin = base['load_plugin'](str(base['VST']))
    base['load_state'](plugin,plugin.raw_state,preset)
    audio = plugin([(bytes(m.bytes()),t) for m,t in events],duration=18,
                   sample_rate=SR,num_channels=2,buffer_size=128).T
    assert audio.shape==(18*SR,2) and .01<abs(audio).max()<1
    sf.write(HERE/'clear.wav',audio,SR,subtype='FLOAT')


if __name__=='__main__' and '--mix-only' not in sys.argv:
    render()


def breathe(audio):
    rng = np.random.default_rng(425)
    t = np.arange(len(audio))/SR
    f = np.fft.rfftfreq(len(t),1/SR)

    def noise(*bands):
        shape = sum(g*np.exp(-.5*((f-center)/width)**2) for center,width,g in bands)
        shape *= (1-np.exp(-(f/540)**4))*np.exp(-(f/9800)**6)
        y = np.fft.irfft(np.fft.rfft(rng.normal(size=len(t)))*shape)
        return y/y.std()

    def irregular(rate):
        u = np.arange(0,19,1/rate)
        return np.interp(t,u,rng.normal(size=len(u)))

    def puff(start,dur):
        x = np.clip((t-start)/dur,0,1)
        return 6.75*x*(1-x)**2

    starts = [notes[i][0] for i in (0,7,14,22)]
    stops = [t for m,t in events if m.type=='note_off' and
             not any(s<t<s+.05 for s,_,_ in notes)]
    assert len(stops)==4
    flow, attack = np.zeros_like(t),np.zeros_like(t)
    dynamics = np.ones_like(t)
    for start,end in zip(starts,stops,strict=True):
        x = np.clip((t-start)/(end-start),0,1)
        arc = np.sin(np.pi*x)
        flow += np.clip((t-start)/.045,0,1)*np.clip((end+.055-t)/.24,0,1)*(.76+.24*arc)
        attack += puff(start,.15)
        dynamics *= np.interp(t,[start,start+.13,start+.48*(end-start),end-.25,end+.04,end+.16],
                              [.95,1,1.08,.94,.60,.95])
    # Slowly varying pressure and a lighter jet as the player changes fingering.
    flutter = .022*irregular(6)+.009*irregular(18)
    pressure = np.interp(t,[s+.055 for s,k,v in notes],[v/68 for s,k,v in notes])
    voiced = audio*(dynamics+flutter*flow)[:,None]
    ref = voiced[:15*SR].std()
    wind = noise((1550,590,1),(3250,1200,.63),(6150,1700,.26))
    edge = noise((2300,980,.8),(4800,1900,.55))
    air = wind*flow*pressure*.029 + edge*attack*.057
    air *= np.clip(1+.16*irregular(22)+.09*irregular(51),.42,1.65)
    # Inhalation peaks in the written rest. Very short releases elsewhere.
    breath = noise((1020,340,.83),(1870,520,1),(3800,1350,.33))
    for end,start,level in zip(stops,starts[1:],[.027,.074,.029]):
        air += level*puff(end-.027,start-end+.01)*breath*(1+.12*irregular(35))
    solo = voiced + (ref*air)[:,None]
    solo[-SR//2:] *= np.linspace(1,0,SR//2)[:,None]
    return match(solo,-21)


def mix():
    audio,rate = sf.read(HERE/'clear.wav')
    assert rate==SR
    solo = breathe(audio)
    right,hands = src['perform'](*src['SCORES']['A'])
    report = dict(preset='Nordic Ocarina v2',engine='Decent Sampler VST3',
                  glide_ms=50,breath='modelled',pitch_cents=[])
    for t,k,v in notes:
        win = solo[int((t+.19)*SR):int((t+.32)*SR)].mean(axis=1)
        hz = np.argmax(abs(np.fft.rfft(win*np.hanning(len(win)),SR)))
        report['pitch_cents'].append(float(1200*np.log2(hz/440)-100*(k-69)))
    assert max(map(abs,report['pitch_cents']))<45
    sf.write(HERE/'breath.wav',solo,SR,subtype='FLOAT')
    for name,clip in [('solo',solo),('piano',match(solo+match(hands-right,-29),-20))]:
        old,r = sf.read(OLD/(name+'.mp3'))
        assert r==SR and old.shape==clip.shape
        for suffix,data in [('',clip),('-AB',np.concatenate([old,clip]))]:
            path = HERE/(name+suffix+'.mp3')
            sf.write(path,data,SR)
            a,r = sf.read(path)
            assert a.shape==data.shape and r==SR and .1<abs(a).max()<.99
        levels = [loudness(part) for part in np.split(a,2)]
        assert abs(levels[0]-levels[1])<.1
        report[name+'_LUFS']=levels
        print(name,levels)
    (HERE/'check.json').write_text(json.dumps(report,indent=2))


if __name__=='__main__':
    mix()
