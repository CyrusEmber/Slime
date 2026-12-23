"""B/C ocarina audition, with the original Salamander piano left hand.
Piano by Alexander Holm, CC BY 3.0, retuned, enveloped and mixed.
https://github.com/Tonejs/audio/tree/master/salamander
https://creativecommons.org/licenses/by/3.0/
"""
import json
from pathlib import Path
import runpy
import subprocess
import sys
import xml.etree.ElementTree as ET
import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
src = runpy.run_path(str(HERE.parent/'water-character-01/render.py'))
SR = src['SR']


def tag(parent, name, value=None, **attrs):
    t = ET.SubElement(parent,name,attrs)
    if value is not None:
        t.text = str(value)
    return t


def score(key):
    width, pattern, lines = src['SCORES'][key]
    root = ET.Element('score-partwise',version='4.0')
    part = tag(tag(root,'part-list'),'score-part',id='P1')
    tag(part,'part-name','Ocarina')
    inst = tag(part,'score-instrument',id='P1-I1')
    tag(inst,'instrument-name','Ocarina')
    tag(inst,'instrument-sound','wind.flutes.ocarina')
    midi = tag(part,'midi-instrument',id='P1-I1')
    tag(midi,'midi-channel',1)
    tag(midi,'midi-program',80)
    track = tag(root,'part',id='P1')
    clock = 0
    for i, row in enumerate(lines.strip().splitlines()):
        seconds,*tokens = row.split('|')[0].split()
        bar = tag(track,'measure',number=str(i+1))
        if i == 0:
            attr = tag(bar,'attributes')
            tag(attr,'divisions',2)
            tag(tag(attr,'key'),'fifths',-1 if key=='B' else 1)
            meter = tag(attr,'time')
            tag(meter,'beats',width//2)
            tag(meter,'beat-type',4)
            clef = tag(attr,'clef')
            tag(clef,'sign','G')
            tag(clef,'line',2)
        direction = tag(bar,'direction')
        tempo = str(round(30*width/float(seconds),4))
        mark = tag(tag(direction,'direction-type'),'metronome',**{'print-object':'no'})
        tag(mark,'beat-unit','quarter')
        tag(mark,'per-minute',tempo)
        tag(direction,'sound',tempo=tempo)
        if i in (0,4,6,7):
            dyn = tag(bar,'direction',placement='below')
            tag(tag(tag(dyn,'direction-type'),'dynamics'),{0:'mp',4:'mf',6:'mp',7:'p'}[i])
        length = 0
        last = max(j for j,t in enumerate(tokens) if t[0]!='-')
        begin = 1 if key=='C' and i in (0,2,4,6) else 0
        for j,t in enumerate(tokens):
            k,d,v = t.split(':')
            d = int(d)
            length += d
            note = tag(bar,'note')
            if k == '-':
                tag(note,'rest')
            else:
                note.set('dynamics',str(round(int(v)*100/90)))
                p = tag(note,'pitch')
                tag(p,'step',{'X':'B','H':'F'}.get(k,k.upper()))
                if k in 'XH':
                    tag(p,'alter',-1 if k=='X' else 1)
                tag(p,'octave',src['KEYS'][k]//12-1)
            tag(note,'duration',d)
            tag(note,'type',{1:'eighth',2:'quarter',3:'quarter',4:'half',6:'half'}[d])
            if d in (3,6):
                tag(note,'dot')
            if k!='-' and begin!=last and j in (begin,last):
                n = tag(note,'notations')
                tag(n,'slur',type='start' if j==begin else 'stop',number='1')
                if i==3 and j==last:
                    tag(tag(n,'articulations'),'breath-mark')
        assert length == width
        clock += float(seconds)
    assert abs(clock-16)<.01
    ET.indent(root)
    ET.ElementTree(root).write(HERE/(key+'.musicxml'),encoding='utf-8',xml_declaration=True)


def export(key):
    score(key)
    subprocess.run(['C:/Program Files/MuseScore 4/bin/MuseScore4.exe',
                    '--sound-profile','MS Basic','--tracks-diff',key+'.json',
                    '-o',key+'.wav',key+'.musicxml'],cwd=HERE,check=True,
                   creationflags=subprocess.CREATE_NO_WINDOW,timeout=65)
    print((HERE/(key+'.json')).read_text(encoding='utf-8-sig'))


def balance(a):
    return a / np.sqrt(np.mean(a[:16*SR]**2))


def mix(key):
    tracks = json.loads((HERE/(key+'.json')).read_text(encoding='utf-8-sig'))['newTracks']
    assert [(t['instrumentId'],t['name']) for t in tracks if t['partId']=='1'] == [
        ('c-alto-ocarina','MS Basic')]
    wav, rate = sf.read(HERE/(key+'.wav'))
    assert rate==SR and wav.shape[0]>=18*SR and abs(wav[18*SR:]).max()<.002
    solo = balance(wav[:18*SR])
    solo[-SR//2:] *= np.linspace(1,0,SR//2)[:,None]
    melody, both = src['perform'](*src['SCORES'][key])
    left = balance(both-melody)
    return solo, balance(solo+.46*left)


def save(name, a):
    path = HERE/(name+'.mp3')
    sf.write(path,a,SR)
    check, rate = sf.read(path)
    assert rate == SR and check.shape==a.shape and np.isfinite(check).all()
    assert .1 < abs(check).max() < .99
    for clip in check.reshape(-1,18*SR,2):
        assert all(np.mean(bar**2)>1e-6 for bar in clip[:16*SR].reshape(8,-1))
    print(name,len(check)/SR,abs(check).max())


if __name__=='__main__':
    for k in sys.argv[1:]:
        export(k)
    takes = [mix(k) for k in 'BC']
    for name, pair in zip(('solo','compare'),zip(*takes),strict=True):
        gain = .78/max(abs(a).max() for a in pair)
        save(name,np.concatenate(pair)*gain)
        if name=='compare':
            for k, take in zip('BC',pair,strict=True):
                save(k,take*gain)
