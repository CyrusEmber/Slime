"""Water A, Peruvian Ocarina. Run from repo root with local instrument deps.
Precisionsound PSPO single-user samples remain outside source control.
Original archive: https://www.precisionsoundware.com/freelibraries/PeruvianOcarina.rar
Archived 20230815035029. https://store.precisionsound.net/shop/peruvian-ocarina/
Piano Alexander Holm, Salamander CC BY 3.0, retuned, enveloped and mixed.
https://github.com/Tonejs/audio/tree/master/salamander
https://creativecommons.org/licenses/by/3.0/
"""
from pathlib import Path
import json, runpy, sys
import xml.etree.ElementTree as ET
import soundfile as sf
import numpy as np

HERE = Path(__file__).resolve().parent
OLD = HERE.parent/'water-ocarina-05'
ref = runpy.run_path(str(OLD/'render.py'))
prior = ref['base']
ds = prior['base']
SR = ref['sr']
LIB = ds['LIB']/'Peruvian/PeruvianOcarina/PSPO'
names = ['Peruvian','Upper']


def perform(*, duration=18):
    assert len(list(LIB.glob('*.wav')))==56
    # Use the stock SF2 zones and velocity split, anchored at sounding pitch.
    preset = ET.Element('DecentSampler',name='Peruvian')
    groups = ET.SubElement(preset,'groups')
    zones = [('d3',62,48,63),('e3',64,64,64),('f#3',66,65,66),('g3',67,67,68),
             ('a3',69,69,70),('b3',71,71,72),('c#4',73,73,84)]
    for trigger,art in [('first','std'),('legato','leg')]:
        g = ET.SubElement(groups,'group',trigger=trigger,tags='ocarina',
                          silencedByTags='ocarina',silencingDecay='0.038',
                          attack='0.012' if art=='std' else '0.022',release='0.115',
                          volume='-6dB')
        for stem,key,low,high in zones:
            for layer,lo,hi in [(2,1,90),(1,91,127)]:
                path = LIB/f'ocarina_{art}_{layer}_{stem}.wav'
                assert path.exists()
                ET.SubElement(g,'sample',path=str(path),rootNote=str(key+12),
                              loNote=str(low),hiNote=str(high),
                              loVel=str(lo),hiVel=str(hi))
    plugin = ds['load_plugin'](str(ds['VST']))
    blank = plugin.raw_state
    for shift,name in zip([0,12],names):
        if shift:
            for sample in preset.iter('sample'):
                for field in ('loNote','hiNote'):
                    sample.set(field,str(int(sample.get(field))+shift))
        ds['load_state'](plugin,blank,preset)
        events=[(bytes(msg.copy(note=msg.note+shift).bytes()),t) for msg,t in prior['events']]
        audio = plugin(events,duration=duration,sample_rate=SR,num_channels=2,buffer_size=128).T
        assert audio.shape==(duration*SR,2) and .001<abs(audio).max()<1
        sf.write(HERE/(name+'.wav'),audio,SR,subtype='FLOAT')
        print(name,abs(audio).max(),flush=True)


if __name__=='__main__' and '--mix-only' not in sys.argv:
    perform()


def mix():
    match, loud = ref['match'],ref['loud']
    src = ref['src']
    right,both = src['perform'](*src['SCORES']['A'])
    piano = match(both-right,-29)
    original,rate = sf.read(OLD/'distance.wav')
    assert rate==SR
    takes = [original]
    report = dict(instrument='Precisionsound PSPO std/leg',player='Decent Sampler VST3')
    for shift,name in zip([0,12],names):
        dry,rate = sf.read(HERE/(name+'.wav'))
        assert rate==SR
        errors = []
        for t,k,_ in prior['notes']:
            w = dry[int((t+.19)*SR):int((t+.32)*SR)].mean(axis=1)
            assert w.std()>.001
            hz = np.argmax(abs(np.fft.rfft(w*np.hanning(len(w)),SR)))
            errors.append(float(1200*np.log2(hz/440)-100*(k+shift-69)))
        print(name, max(map(abs,errors)))
        assert len(errors)==29 and max(map(abs,errors))<45, errors
        report[name]=errors
        dry = match(dry,-21)
        room = match(ref['reflections'](dry),-31)
        voice = match(dry+room,-23.5)
        take = match(voice+piano,-20)
        take[-SR//2:] *= np.linspace(1,0,SR//2)[:,None]
        takes.append(take)
    for name,track in [('peru-piano',takes[1]),('upper-piano',takes[2]),
                       ('compare',np.concatenate(takes[:2]))]:
        path = HERE/(name+'.mp3')
        sf.write(path,track,SR)
        y,r = sf.read(path)
        assert r==SR and y.shape==track.shape and np.isfinite(y).all()
        assert .1<abs(y).max()<.98
        levels=[loud(x) for x in y.reshape(-1,18*SR,2)]
        assert all(abs(level+20)<.1 for level in levels)
        print(name,levels)
        report[name+'_LUFS']=levels
    (HERE/'check.json').write_text(json.dumps(report,indent=2))


if __name__=='__main__':
    mix()
