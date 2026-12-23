"""Peruvian Ocarina A07, new full takes with two velocity layers and phrasing.
See water-ocarina-06 for PSPO and Salamander credits and the shared patch.
"""
from pathlib import Path
import importlib.util
import json
import sys
import xml.etree.ElementTree as ET
import mido
import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
OLD = HERE.parent/'water-ocarina-06'
spec = importlib.util.spec_from_file_location('peruvian',OLD/'render.py')
player = importlib.util.module_from_spec(spec)
spec.loader.exec_module(player)
player.HERE = HERE
SR, ref = player.SR, player.ref
velocities = [
    [60,79,94,70], [66,60,56],
    [54,68,78,62], [58,53,55],
    [58,70,80,87], [98,83,68,60],
    [65,78,92,68], [61,54,58],
]


def take():
    v = iter(sum(velocities,[]))
    events = []
    midi = mido.MidiFile(ticks_per_beat=500)
    track = midi.add_track()
    prev = 0
    for msg,t in player.prior['events']:
        if msg.type=='note_on':
            msg = msg.copy(velocity=next(v))
        events.append((msg,t))
        tick = round(t*1000)
        track.append(msg.copy(time=tick-prev))
        prev = tick
    assert next(v,None) is None
    midi.save(HERE/'A07.mid')
    player.prior['events'] = events
    player.perform()


if __name__=='__main__' and '--mix-only' not in sys.argv:
    take()


def score():
    tag = ET.SubElement
    root = ET.Element('score-partwise',version='4.0')
    part = tag(tag(root,'part-list'),'score-part',id='P1')
    tag(part,'part-name').text = 'Ocarina'
    track = tag(root,'part',id='P1')
    rows = ref['src']['SCORES']['A'][2].strip().splitlines()
    for i,(row,levels) in enumerate(zip(rows,velocities,strict=True)):
        bar = tag(track,'measure',number=str(i+1))
        if i==0:
            attr = tag(bar,'attributes')
            tag(attr,'divisions').text = '2'
            meter = tag(attr,'time')
            tag(meter,'beats').text='5'
            tag(meter,'beat-type').text='8'
            clef = tag(attr,'clef')
            tag(clef,'sign').text='G'
            tag(clef,'line').text='2'
        sec,*tokens = row.split('|')[0].split()
        dyn = ['mp','mp','p','p','mp','f','mf','p'][i]
        d = tag(bar,'direction',placement='below')
        tag(tag(tag(d,'direction-type'),'dynamics'),dyn)
        tag(d,'sound',tempo=str(round(150/float(sec),3)))
        for j,token in enumerate(tokens):
            k,n,_ = token.split(':')
            note = tag(bar,'note')
            if k=='-':
                tag(note,'rest')
            else:
                note.set('dynamics',str(round(levels[j]*100/90)))
                p = tag(note,'pitch')
                tag(p,'step').text = k.upper()
                tag(p,'octave').text = '5' if k.islower() else '4'
            tag(note,'duration').text=n
            tag(note,'type').text='eighth' if n=='1' else 'quarter'
            if n=='3':
                tag(note,'dot')
            if i%2==0 and j==0:
                tag(tag(note,'notations'),'slur',type='start',number='1')
            if i%2 and j==len(levels)-1:
                marks=tag(note,'notations')
                tag(marks,'slur',type='stop',number='1')
                if i<7:
                    tag(tag(marks,'articulations'),'breath-mark')
    ET.indent(root)
    ET.ElementTree(root).write(HERE/'A07.musicxml',encoding='utf-8',xml_declaration=True)


def mix():
    # Smooth phrase automation in dB, keeping both complete takes intact.
    anchors = [(0,-1.3),(.9,.4),(1.15,-.8),(1.51,1.4),(1.95,.2),
               (2.98,-.6),(3.32,.2),(3.67,-4),(3.79,-2.3),(4.6,-1.3),
               (5.17,-.8),(6.4,-2.2),(6.65,-1.5),(7.08,-6.5),
               (7.5,-2.6),(8.36,-.7),(9.04,.5),(9.59,1.3),(10.4,0),
               (11.16,-3.3),(11.37,-.7),(12.1,.2),(12.42,-.7),
               (12.71,1),(13.08,-.3),(13.9,-2),(14.3,-.6),
               (14.72,-2),(15.18,-9)]
    times,db = np.array(anchors).T
    t = np.arange(18*SR)/SR
    gain = 10**(np.interp(t,times,db)/20)
    match,loud = ref['match'],ref['loud']
    src = ref['src']
    right,both = src['perform'](*src['SCORES']['A'])
    piano = match(both-right,-29)
    report = {'engine':'Decent Sampler VST3','patch':'Peruvian Ocarina std/leg','velocity':velocities}
    for shift,name,key in zip([0,12],player.names,['peru','upper'],strict=True):
        audio,rate = sf.read(HERE/(name+'.wav'))
        assert rate==SR and audio.shape==(18*SR,2)
        dry = match(audio*gain[:,None],-21)
        errors=[]
        for moment,k,_ in player.prior['notes']:
            w = dry[int((moment+.19)*SR):int((moment+.32)*SR)].mean(axis=1)
            assert w.std()>.001
            hz = np.argmax(abs(np.fft.rfft(w*np.hanning(len(w)),SR)))
            errors.append(float(1200*np.log2(hz/440)-100*(k+shift-69)))
        assert len(errors)==29 and max(map(abs,errors))<45
        room = match(ref['reflections'](dry),-31)
        voice = match(dry+room,-23.5)
        new = match(voice+piano,-20)
        new[-SR//2:] *= np.linspace(1,0,SR//2)[:,None]
        old,r = sf.read(OLD/(key+'-piano.mp3'))
        assert r==SR
        for suffix,data in [('',new),('-AB',np.concatenate([old,new]))]:
            path = HERE/(key+suffix+'.mp3')
            sf.write(path,data,SR)
            y,r = sf.read(path)
            assert r==SR and y.shape==data.shape and np.isfinite(y).all()
            assert .1<abs(y).max()<.98
        levels = [loud(x) for x in np.split(y,2)]
        assert abs(levels[0]-levels[1])<.1
        def rms(a,b):
            return dry[round(a*SR):round(b*SR)].std()
        difference = float(20*np.log10(rms(0,1.83)/rms(3.71,5.51)))
        assert difference>1
        print(name,levels,difference)
        report[name]=dict(lufs=levels,echo_drop_db=difference,pitch_cents=errors)
    (HERE/'check.json').write_text(json.dumps(report,indent=2))


if __name__=='__main__':
    score()
    mix()
