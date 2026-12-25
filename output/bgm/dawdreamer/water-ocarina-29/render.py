"""A29 opening study. Run from root with the music environment and a scratch path.
Salamander piano, Alexander Holm, CC BY 3.0, retuned and mixed
https://github.com/Tonejs/audio/tree/master/salamander
https://creativecommons.org/licenses/by/3.0/
"""
from pathlib import Path
import re, runpy, sys, subprocess
import xml.etree.ElementTree as ET
import mido
import numpy as np
import soundfile as sf
import imageio_ffmpeg
from scipy import signal

HERE = Path(__file__).resolve().parent
BASE = HERE.parent
SR = 44100
N = 30 * SR
add = ET.SubElement


def strings():
    # New score using only the instrument definitions of A27.
    old = BASE/'water-ocarina-27'
    score = ET.parse(old/'swell.musicxml')
    rows = [
        ['-D3','B2D3','F3E3','E3-','F3A3','G3D3','C3A2','E3G3','F3E3','D3G3','F3E3','D3-'],
        ['--','G2-','B2-','C3-','D3-','G2-','F2-','C3-','D3-','G2-','B2-','D3-']]

    for i,part in enumerate(score.findall('part')):
        attrs = part.find('measure/attributes')
        for measure in list(part):
            part.remove(measure)
        for j,row in enumerate(rows[i]):
            m = add(part,'measure',number=str(j+1))
            if j == 0:
                m.append(attrs)
            if j in (0,2,3,4,7,8,10,11):
                d = add(m,'direction')
                mark = ['pp','p','pp','pp','p','mp','p','pp'][[0,2,3,4,7,8,10,11].index(j)]
                add(add(add(d,'direction-type'),'dynamics'),mark if not i else 'pp')
                if not j:
                    add(d,'sound',tempo='60')

            notes = re.findall(r'[A-G][0-9]|-',row)
            assert len(notes)==2
            for k,key in enumerate(notes):
                n = add(m,'note')
                if key=='-':
                    add(n,'rest')
                else:
                    p = add(n,'pitch')
                    add(p,'step').text = key[0]
                    if j in (2,10) and key[0]=='B':
                        add(p,'alter').text = '-1'
                    add(p,'octave').text = key[1]
                add(n,'duration').text = '4' if k else '6'
                add(n,'type').text = 'quarter'
                if not k:
                    add(n,'dot')
                if '-' not in notes:
                    add(add(n,'notations'),'slur',type='stop' if k else 'start',number='1')
    api = runpy.run_path(str(old/'parts.py'))
    api['render'].__globals__['HERE'] = HERE
    api['render'](Path(sys.argv[1]),'shore',score,api['STRINGS'][3:])


def wind():
    # Full MIDI performance. Overlap inside slurs, release between breaths.
    line = [(10.06,69,1.46,69),(11.48,74,1.55,81),(12.99,76,.53,86),
            (13.48,71,1.19,72),(15.47,69,.54,67),(15.98,72,1.08,77),
            (17.02,67,1.56,70),(18.54,64,.74,64),
            (20.02,69,.98,73),(20.96,74,1.57,84),(22.49,76,1.05,87),
            (23.50,79,.55,88),(24.01,76,.72,79),
            (25.48,72,.57,72),(26.01,69,.53,66),(26.50,74,1.76,71)]
    events = []
    for t,key,length,v in line:
        events.extend([(mido.Message('note_on',note=key,velocity=v),t),
                       (mido.Message('note_off',note=key,velocity=0),t+length)])
    events.sort(key=lambda pair:pair[1])
    mid = mido.MidiFile(ticks_per_beat=1000)
    track = mid.add_track()
    track.append(mido.MetaMessage('set_tempo',tempo=1000000))
    track.append(mido.MetaMessage('time_signature',numerator=5,denominator=8))
    prev = 0
    for msg,t in events:
        track.append(msg.copy(time=round(t*1000)-prev))
        prev = round(t*1000)
    mid.save(HERE/'breath.mid')
    api = runpy.run_path(str(BASE/'water-ocarina-06/render.py'))
    api['prior']['events'] = events
    api['perform'].__globals__['HERE'] = HERE
    api['perform'](duration=31)


if __name__=='__main__':
    if 'wind' in sys.argv:
        wind()
    if 'strings' in sys.argv:
        strings()


def piano():
    keys = runpy.run_path(str(BASE/'water-motif-02/render.py'))
    # Onsets are seconds inside each 5/8 bar. Keep the top voice distinct.
    bars = [
        [(0.09,38,48),(.22,45,39),(.53,53,38),(.99,57,48),(1.54,64,47),(1.62,69,43)],
        [(.05,43,42),(.54,50,38),(1.04,59,38),(1.48,62,44),(1.94,64,31)],
        [(.04,34,50),(.17,41,43),(.55,50,36),(.98,57,40),(1.52,60,47),(1.61,65,42)],
        [(.05,36,38),(.49,43,36),(.95,52,36),(1.11,62,37)],
        [(.01,38,46),(.57,45,35),(1.55,53,37),(1.63,60,31)],
        [(.03,43,43),(.54,50,32),(1.58,55,32),(2.02,64,34)],
        [(.01,41,43),(.55,48,34),(1.52,57,33),(1.6,64,32)],
        [(.04,36,43),(.48,43,34),(1.01,52,31),(1.51,62,41),(2.02,67,32)],
        [(.02,38,53),(.18,45,43),(.6,53,37),(1.54,60,35)],
        [(.04,43,49),(.49,50,42),(1.02,59,38),(1.57,62,32)],
        [(.03,34,48),(.17,41,38),(.51,50,32),(1.55,57,32),(1.64,64,30)],
        [(.01,38,40),(.17,45,31),(.54,52,31),(.96,57,28)]]
    events = [(j*2.5+t,min(2.47,2.58-t),k,v) for j,bar in enumerate(bars) for t,k,v in bar]
    return keys['render'](events,32)[:N]


def tone(x,lo,hi,db):
    x = signal.sosfilt(signal.butter(2,[lo,hi],fs=SR,btype='bandpass',output='sos'),x,axis=0)
    return x * (10**(db/20)/np.sqrt(np.mean(x*x)))


def room(x):
    rng = np.random.default_rng(29)
    t = np.arange(3*SR)/SR
    ir = rng.normal(size=(len(t),2))*np.exp(-3.05*t[:,None])
    ir[:1650] = 0
    ir = signal.sosfilt(signal.butter(2,3650,fs=SR,output='sos'),ir,axis=0)
    tail = signal.oaconvolve(x,ir,axes=0)[:N]
    return tail*np.linalg.norm(x)/np.linalg.norm(tail)


def mix():
    def read(name):
        x,sr = sf.read(HERE/(name+'.wav'))
        assert sr==SR and len(x)>=N and x.shape[1]==2
        return x[:N]
    api = runpy.run_path(str(BASE/'water-ocarina-27/parts.py'))
    api['verify'].__globals__['HERE'] = HERE
    api['verify']('shore',api['STRINGS'][3:])
    t = np.arange(N)/SR
    p = tone(piano(),39,5900,-26)
    sf.write(HERE/'piano.wav',p,SR,subtype='FLOAT')
    s = tone(read('shore'),42,4800,-29)
    w = tone(read('Peruvian'),180,7800,-25)
    p *= np.interp(t,[0,8,10,19,20,27],[1.18,1.14,.83,.84,.95,.8])[:,None]
    s *= np.interp(t,[0,5,8,14,19,20,23,28],[.94,.86,1,.88,.95,.72,.93,.8])[:,None]
    x = p+s+w+room(.31*p+.19*s+.43*w)
    x *= np.interp(t,[0,28.55,29.96,30],[1,1,0,0])[:,None]
    x *= min(.84/abs(x).max(),.096/np.sqrt(np.mean(x*x)))
    assert np.isfinite(x).all() and .25<abs(x).max()<.9 and len(x)==1323000
    sf.write(HERE/'A29.wav',x,SR,subtype='PCM_24')
    subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(),'-v','error','-y','-i',str(HERE/'A29.wav'),
                    '-b:a','256k',str(HERE/'A29.mp3')],check=True)
    print(abs(x).max(),np.sqrt(np.mean(x*x)))


if __name__=='__main__' and 'mix' in sys.argv:
    mix()
