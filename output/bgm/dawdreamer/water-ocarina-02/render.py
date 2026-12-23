"""Water A. Both CC0 instruments through the same Decent Sampler VST3.
Nordic Ocarina v2, Jon Skarin/Fuimadane. FreePats ocarina1, Xavimart,
Gonzalo and Roberto, 241bdfde388624d9ea598ac183c3e50071c89924.
Piano: Alexander Holm, Salamander, CC BY 3.0, retuned/enveloped/mixed.
https://github.com/Tonejs/audio/tree/master/salamander
https://creativecommons.org/licenses/by/3.0/
"""
from pathlib import Path
import runpy, struct, re, json, time, sys
import xml.etree.ElementTree as ET
import numpy as np
import soundfile as sf
import mido
from pedalboard import load_plugin

HERE = Path(__file__).resolve().parent
LIB = Path('production/.local/instruments').resolve()
N = LIB/'Ocarina/Nordic Ocarina v2'
F = LIB/'Ocarina/FreePats'
VST = LIB/'DecentSampler/DecentSampler/64-bit/VST3/DecentSampler.vst3/Contents/x86_64-win/DecentSampler.vst3'
src = runpy.run_path(str(HERE.parent/'water-character-01/render.py'))
SR = src['SR']
ABC = '.ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+'


def xml_chunk(node):
    data = ET.tostring(node,encoding='utf-8')
    return b'VC2!' + struct.pack('<I',len(data)) + data + b'\0'


def load_state(plugin, original, preset):
    # JUCE VST3 component state: retain the host's private trailer.
    tree = ET.fromstring(original[8:].rstrip(b'\0'))
    comp = tree.find('IComponent')
    size, digits = comp.text.split('.',1)
    raw = sum(ABC.index(c) << (6*i) for i,c in enumerate(digits)).to_bytes(int(size),'little')
    end = 8+struct.unpack_from('<I',raw,4)[0]
    state = ET.fromstring(raw[8:end])
    state[:] = list(preset)
    state.set('_presetName',preset.get('name'))
    state.set('_samplePath',str(N if preset.get('name')=='Nordic' else F))
    new = xml_chunk(state)+raw[end+1:]
    number = int.from_bytes(new,'little')
    comp.text = str(len(new))+'.'+''.join(ABC[(number >> i)&63] for i in range(0,8*len(new),6))
    plugin.raw_state = xml_chunk(tree)
    time.sleep(.6)


def presets():
    nordic = ET.parse(next(N.glob('*.dspreset'))).getroot()
    nordic.set('name','Nordic')
    nordic.find('ui').set('bgImage',str(N/'UI.png'))
    for sample in nordic.iter('sample'):
        sample.set('path',str(N/sample.get('path')))
    # Translate the original SFZ key map, loops and release for this engine.
    basic = ET.Element('DecentSampler',name='FreePats')
    sfz = next(F.glob('*.sfz')).read_text()
    group = ET.SubElement(ET.SubElement(basic,'groups'),'group',
                          attack='0',release=re.search(r'ampeg_release=([.0-9]+)',sfz)[1])
    for region in sfz.split('<region>')[1:]:
        d = dict(re.findall(r'(\w+)=(\S+)',region))
        key = d.get('key')
        ET.SubElement(group,'sample',path=str(F/d['sample']),rootNote=d.get('pitch_keycenter',key),
                      loNote=d.get('lokey',key),hiNote=d.get('hikey',key),
                      loopEnabled='true',loopStart=d['loop_start'],loopEnd=d['loop_end'])
    return nordic,basic


def phrases():
    events = []
    t = 0
    for i,row in enumerate(src['SCORES']['A'][2].strip().splitlines()):
        sec,*notes = row.split('|')[0].split()
        for j,n in enumerate(notes):
            name,d,v = n.split(':')
            end = t+float(sec)*int(d)/5
            if name!='-':
                k = src['KEYS'][name]
                breath = (i,j) in [(1,2),(3,2),(5,3),(7,2)]
                events.append((t,k,int(v)))
                events.append((end+(-.072 if breath else .032),k,0))
            t = end
    assert len(events)==58, len(events)
    events.sort()
    midi = mido.MidiFile(ticks_per_beat=500)
    track = midi.add_track()
    cursor = 0
    for moment,k,v in events:
        tick = round(moment*1000)
        track.append(mido.Message('note_on' if v else 'note_off',note=k,velocity=v,time=tick-cursor))
        cursor = tick
    midi.save(HERE/'A.mid')
    return [(bytes(msg.bytes()),moment) for msg,(moment,_,_) in zip(track,events,strict=True)]


def record():
    for f in (F/'samples').glob('*.flac'):
        a,r = sf.read(f)
        b,s = sf.read(N/'samples'/(f.stem+'.wav'))
        assert r==s and np.array_equal(a,b)
    messages = phrases()
    plugin = load_plugin(str(VST))
    blank = plugin.raw_state
    for preset in presets():
        name = preset.get('name')
        load_state(plugin,blank,preset)
        audio = plugin(messages,duration=18,sample_rate=SR,num_channels=2,buffer_size=128).T
        print(name, audio.shape,abs(audio).max(),len(plugin.raw_state),flush=True)
        assert np.isfinite(audio).all() and abs(audio).max()>.0001
        sf.write(HERE/(name+'.wav'),audio,SR,subtype='FLOAT')


def loudness(a):
    # K weighting at 44.1 kHz and gated 400 ms stereo blocks.
    n = len(a)+SR
    z = np.exp(-2j*np.pi*np.fft.rfftfreq(n))
    h = (1.53084123-2.65097999*z+1.16907908*z*z)/(1-1.66365511*z+.71259543*z*z)
    h *= (1-z)**2/(1-1.98916967*z+.98919904*z*z)
    x = np.fft.irfft(np.fft.rfft(a,n,axis=0)*h[:,None],n,axis=0)[:len(a)]
    energy = (x*x).sum(axis=1).reshape(-1,SR//10).mean(axis=1)
    blocks = np.convolve(energy,[.25]*4,'valid')
    blocks = blocks[blocks>10**((-70+.691)/10)]
    return float(-.691+10*np.log10(blocks[blocks>blocks.mean()*.1].mean()))


def match(a,target):
    return a*10**((target-loudness(a))/20)


def mix():
    melody,hands = src['perform'](*src['SCORES']['A'])
    left = match(hands-melody,-29)
    report = {}
    for name in ('Nordic','FreePats'):
        a,r = sf.read(HERE/(name+'.wav'))
        assert r==SR and a.shape==(18*SR,2)
        elapsed = 0
        errors = []
        for event in mido.MidiFile(HERE/'A.mid'):
            elapsed += event.time
            if event.type!='note_on':
                continue
            y = a[int((elapsed+.19)*r):int((elapsed+.32)*r)].mean(axis=1)
            peak = np.argmax(abs(np.fft.rfft(y*np.hanning(len(y)),r)))
            errors.append(float(1200*np.log2(peak/440)-(event.note-69)*100))
        assert len(errors)==29 and max(map(abs,errors))<45, errors
        a[-SR//2:] *= np.linspace(1,0,SR//2)[:,None]
        solo = match(a,-21)
        report[name] = dict(engine='Decent Sampler VST3',pitch_cents=errors)
        for kind,clip in [('solo',solo),('piano',match(solo+left,-20))]:
            path = HERE/(name+'-'+kind+'.mp3')
            sf.write(path,clip,SR)
            check,rate = sf.read(path)
            assert rate==SR and check.shape==clip.shape and np.isfinite(check).all()
            assert abs(check).max()<.97
            report[name][kind] = loudness(check)
            print(name,kind,report[name][kind],max(map(abs,errors)),abs(check).max())
    for kind in ('piano','solo'):
        pair = [sf.read(HERE/(name+'-'+kind+'.mp3'))[0] for name in report]
        assert abs(report['Nordic'][kind]-report['FreePats'][kind])<.25
        path = HERE/(kind+'-AB.mp3')
        sf.write(path,np.concatenate(pair),SR)
        a,r = sf.read(path)
        assert a.shape==(36*SR,2) and abs(a).max()<.99
        assert abs(loudness(a[:18*SR])-loudness(a[18*SR:]))<.25
    (HERE/'check.json').write_text(json.dumps(report,indent=2))


if __name__=='__main__':
    if '--mix-only' not in sys.argv:
        record()
    mix()
