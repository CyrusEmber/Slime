"""Local playback of the project's A07, A09, A16 and A17 parts.

Alexander Holm Salamander (CC BY 3.0), Etherealwinds Harp II CE (CC BY 4.0),
Versilian VCSL Marimba (CC0). See docs/design/music/water.md.
"""
from pathlib import Path
import runpy
import xml.etree.ElementTree as ET
import numpy as np
import soundfile as sf
from parts import HERE, WATER, THEME, RISE

LIB = Path('production/.local/instruments')
SR = 44100
SOURCE = runpy.run_path(str(HERE.parent/'water-ocarina-16/render.py'))
KEYS = SOURCE['old']['src']['piano']
assert KEYS['PIANO']==LIB/'Salamander' and KEYS['SR']==SR


def store(name, audio):
    assert np.isfinite(audio).all() and .001<abs(audio).max()<1
    sf.write(HERE/(name+'.wav'),audio,SR,subtype='FLOAT')


def keys():
    # Play the existing broken-chord voicings with the project's piano patch.
    bars = SOURCE['ripple_bars']()
    def passage(first, durations, touch):
        events = []
        for time,d,row in zip(np.cumsum([0]+durations[:-1]),durations,
                              bars[first-8:first-8+len(durations)],strict=True):
            pitches = list(map(int,row.split()))
            offsets = {2:[0,6],3:[0,4,7],4:[0,2,5,8],5:[0,2,4,6,8]}[len(pitches)]
            for j,(offset,k) in enumerate(zip(offsets,pitches,strict=True)):
                length = min(2.25,d*(1-offset/10)*.95)
                events.append((time+d*offset/10+.014,length,k,touch*[1,.81,.90,1,.94][j]))
        return KEYS['render'](events,int(np.ceil(sum(durations)))+4)

    store('dive_keys',passage(8,[1.83,1.88,1.91,1.98],43))
    store('water_keys',passage(12,WATER,41))
    store('rise_keys',passage(28,RISE,54))
    landing()
    accompaniment()


def notes(path, start, durations):
    part = ET.parse(path).find('part')
    count = int(part.findtext('measure/attributes/divisions'))*2.5
    time = 0
    for bar,d in zip(part[start:start+len(durations)],durations,strict=True):
        pos = 0
        for note in bar.findall('note'):
            p = note.find('pitch')
            if p is not None:
                key = 12*(1+int(p.findtext('octave')))+'C D EF G A B'.index(p.findtext('step'))
                assert p.find('alter') is None
                yield time+pos*d/count,key,float(note.get('dynamics','68'))*.9
            pos += int(note.findtext('duration'))
        assert pos==count
        time += d


def trim(x):
    peak = abs(x).max(axis=1)
    return x[max(0,np.argmax(peak>peak.max()*.04)-135):]


def harp():
    # Revoice the second half of the water melody at the existing timings.
    out = np.zeros((14*SR,2))
    rr = {}
    for t,k,v in notes(HERE.parent/'water-ocarina-07/A07.musicxml',4,WATER[4:]):
        rr[k] = 3-rr.get(k,2)
        note = 'C C# D D# E F F# G G# A A# B'.split()[k%12]+str(k//12-2)
        path = LIB/'Harp/Samples'/f'EWHarp_Normal_{note}_v2_RR{rr[k]}.wav'
        x,r = sf.read(path,always_2d=True)
        assert r==SR
        i = round(t*SR)
        x = trim(x)[:len(out)-i]
        x *= .053/x[:SR//6].std()*(v/64)**1.35
        x *= np.exp(-np.maximum(np.arange(len(x))/SR-.85,0)/.75)[:,None]
        out[i:i+len(x)] += x
    store('harp_lead',out)


def marimba():
    # Sample filenames use C3 for middle C. Measure actual tuning before use.
    samples = {}
    for path in sorted((LIB/'VCSL-Marimba').glob('Marimba_hit_Outrigger_*_soft_01.wav')):
        note = path.stem.split('_')[3]
        root = 12*(2+int(note[1]))+'C D EF G A B'.index(note[0])
        if not 55<=root<=83:
            continue
        x,r = sf.read(path,always_2d=True)
        x = trim(x)
        w = x[:int(.52*r)].mean(axis=1)
        hz = np.argmax(abs(np.fft.rfft(w*np.hanning(len(w)),r*4)))/4
        measured = 69+12*np.log2(hz/440)
        assert abs(measured-root)<.4,(note,measured)
        samples[root] = x,r,measured
    out = np.zeros((24*SR,2))
    groups = [(62,65,69),(67,64),(59,62,67,69),(65,69,62),
              (69,72),(67,71,74,76),(69,72,64),(76,74)]
    accents = {2:[(.6,61),(1.4,54)],3:[(.4,61),(.8,54),(1.2,58)],
               4:[(.2,55),(.6,59),(1,53),(1.4,56)]}
    for bar,group in enumerate(groups):
        offset = sum(WATER[:bar])
        for k,(t,v) in zip(group,accents[len(group)],strict=True):
            root = min(samples,key=lambda n:abs(k-n))
            x,r,measured = samples[root]
            ratio = (r/SR)*2**((k-measured)/12)
            a = np.arange(2*SR)*ratio
            wave = np.column_stack([np.interp(a,np.arange(len(x)),c,right=0) for c in x.T])
            wave *= .05/wave[:SR//8].std()*(v/64)**1.2
            wave *= np.exp(-np.maximum(np.arange(len(a))/SR-.22,0)/.35)[:,None]
            i = round((offset+t)*SR)
            out[i:i+len(wave)] += wave
    store('marimba',out)


def distant_harp():
    from parts import CODA
    for name,clock,figures in [

        ('last_harp',CODA[4:],[(0,1,[57,62,65]),(1,1.5,[55,60,64]),(2,1,[57,62,65]),(3,.8,[57,62])])]:
        out=np.zeros((21*SR,2))
        for j,pos,keys in figures:
            for a,k in enumerate(keys):
                t=sum(clock[:j])+clock[j]*(pos+a*.56)/5
                note='C C# D D# E F F# G G# A A# B'.split()[k%12]+str(k//12-2)
                x,r=sf.read(LIB/'Harp/Samples'/f'EWHarp_Normal_{note}_v2_RR{1+j%2}.wav',always_2d=True)
                assert r==SR
                i=round(t*SR)
                x=trim(x)[:len(out)-i]
                x*=.04/x[:SR//6].std()*(.92**a)
                x*=np.exp(-np.maximum(np.arange(len(x))/SR-.67,0)/1.04)[:,None]
                out[i:i+len(x)]+=x
        store(name,out)


def accompaniment():
    from parts import CODA
    clock=THEME*2+CODA[:4]
    prep=[[50,57,65],[48,55,64],[43,50,59,62],[50,57,65],
          [53,60,65,69],[43,50,59,62],[45,52,60,64],[45,52,55,64]]
    main=[[50,57,65,69,64],[48,55,62,64,67],[43,50,59,62,69],[50,57,65,69],
          [53,60,65,69,72],[43,50,59,62,67],[45,52,60,64,69],[50,57,65,69],
          [43,50,59,62,67],[45,52,60,64,69],[48,55,64,67,72],[45,52,59,64,69]]
    piano=[]
    rr={}
    h=np.zeros((44*SR,2))
    for j,(t,span,row) in enumerate(zip(np.cumsum([0]+clock[:-1]),clock,prep+main,strict=True)):
        if j in [0,2,4,6,8,10,12,13,14,15,16,17,18,19]:
            for a,k in enumerate(row[:3]):
                piano.append((t+.02+a*.014,span*.89,k,(35 if j<8 else 42)-a*2))
        steps={3:[0,2,3.5],4:[0,1,2.5,4],5:[0,1,2,3,4]}[len(row)]
        for a,(k,step) in enumerate(zip(row,steps)):
            rr[k]=3-rr.get(k,2)
            note='C C# D D# E F F# G G# A A# B'.split()[k%12]+str(k//12-2)
            x,r=sf.read(LIB/'Harp/Samples'/f'EWHarp_Normal_{note}_v2_RR{rr[k]}.wav',always_2d=True)
            assert r==SR
            i=round((t+step*span/5+.007)*SR)
            x=trim(x)[:min(3*SR,len(h)-i)]
            x*=.043/x[:SR//6].std()*[.76,.92,1,.96,.81][a]*(.76 if j<8 else 1)
            x*=np.exp(-np.maximum(np.arange(len(x))/SR-.39,0)/.52)[:,None]
            h[i:i+len(x)]+=x
    store('flow',h)
    store('chords',KEYS['render'](piano,44))


def landing():
    from parts import CODA
    events=[]
    bars=[[],[],[],[],[50,57,65,69],[48,55,64,67],[50,57,65,64],[50,57,62]]
    for t,span,chord,v in zip(np.cumsum([0]+CODA[:-1]),CODA,bars,[65,69,74,70,60,55,48,41]):
        for j,k in enumerate(chord):
            offset=j*.2*span
            events.append((t+offset,min(2.35,span-offset+.12),k,v*[1,.82,.89,.95,.9][j]))
    store('landing_keys',KEYS['render'](events,24))


if __name__=='__main__':
    keys()
    harp()
    marimba()
    distant_harp()
