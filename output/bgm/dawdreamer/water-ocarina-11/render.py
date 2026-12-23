"""Water A11/A12. Slime in 5/8. A09 harp and A08 lead credits apply.
Etherealwinds & Versilian Studios, Etherealwinds Harp II CE, CC BY 4.0,
https://versilian-studios.com/etherealwinds-harp/ (level, timing, decay, space).
Precisionsound Peruvian Ocarina and Muse Woodwinds Bass Flute.
"""
import json, runpy, subprocess, sys, zipfile
import xml.etree.ElementTree as ET
from pathlib import Path
import mido
import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
TWELVE = HERE.parent/'water-ocarina-12'
TWELVE.mkdir(exist_ok=True)
old = runpy.run_path(str(HERE.parent/'water-ocarina-09/render.py'))
starts, sr, match, loud = (old[k] for k in ('starts','sr','match','loud'))
# Written pitches. Bass flute sounds an octave lower. Negative space at
# the beginning allows the character and the game theme to enter alone.
flute = ['-10','-2 C4 G2 A2','G4 -6','-2 D4 F2 E2',
         'F4 -6','-2 G4 B2 G2','A6 E2 -2','D8 -2']
theme = ['D2 A3 c3 A2','B6 G3 -1','D2 A3 d3 c2','A8 -2',
         'F3 G2 A3 F2','G3 A2 B3 G2','c3 A2 G2 F1 E2','D8 -2']
levels = [[62,78,93,66],[79,62],[60,76,95,76],[69],
          [57,66,78,60],[63,74,85,65],[94,79,70,62,56],[60]]
keys = old['src']['KEYS']
tag = ET.SubElement


def score(low):
    title = 'Bass Flute' if low else 'Ocarina'
    root=ET.Element('score-partwise',version='4.0')
    p=tag(tag(root,'part-list'),'score-part',id='P1')
    tag(p,'part-name').text=title
    ins=tag(p,'score-instrument',id='P1-I1')
    tag(ins,'instrument-name').text=title
    tag(ins,'instrument-sound').text='wind.flutes.flute.bass' if low else 'wind.flutes.ocarina'
    mid=tag(p,'midi-instrument',id='P1-I1')
    tag(mid,'midi-channel').text='1'
    tag(mid,'midi-program').text='74' if low else '80'
    part=tag(root,'part',id='P1')
    events=[]
    for i,line in enumerate(flute if low else theme):
        bar=tag(part,'measure',number=str(i+1))
        if not i:
            attr=tag(bar,'attributes')
            tag(attr,'divisions').text='4'
            meter=tag(attr,'time')
            tag(meter,'beats').text='5'
            tag(meter,'beat-type').text='8'
            clef=tag(attr,'clef')
            tag(clef,'sign').text='G'
            tag(clef,'line').text='2'
            if low:
                tr=tag(attr,'transpose')
                tag(tr,'diatonic').text='0'
                tag(tr,'chromatic').text='0'
                tag(tr,'octave-change').text='-1'
        step=(starts[i+1]-starts[i])/10
        direction=tag(bar,'direction')
        tag(tag(direction,'direction-type'),'words').text=' '
        tag(direction,'sound',tempo=str(round(15/step,5)))
        if (low and i in (1,3,5,7)) or (not low and i%2==0):
            dyn=tag(bar,'direction',placement='below')
            tag(tag(tag(dyn,'direction-type'),'dynamics'),
                ('mp' if i==5 else 'p') if low else ['mp','mf','mp','mf'][i//2])
        pos=0
        tokens=line.split()
        for j,token in enumerate(tokens):
            key,n=token[0],int(token[1:])
            note=tag(bar,'note')
            if key=='-':
                tag(note,'rest',**({'measure':'yes'} if n==10 else {}))
            else:
                pitch=tag(note,'pitch')
                tag(pitch,'step').text=key.upper()
                tag(pitch,'octave').text=str(keys[key]//12-1+(not low))
                begin=(low and i in (1,3,5) and j==1) or (not low and i%2==0 and j==0)
                end=(low and ((i in (2,4) and j==0) or (i==6 and j==1))) or (
                    not low and i in (1,3,7) and j==len(tokens)-2)
                if not low:
                    v=levels[i][j]
                    note.set('dynamics',str(round(v*100/90)))
                    events.extend([(starts[i]+pos*step,keys[key],v),
                                   (starts[i]+(pos+n)*step+(-.07 if end else .023),keys[key],0)])
            tag(note,'duration').text=str(n)
            if n!=10:
                tag(note,'type').text={1:'16th',2:'eighth',3:'eighth',4:'quarter',
                                       5:'quarter',6:'quarter',8:'half'}[n]
                if n in (3,6):
                    tag(note,'dot')
            if key!='-' and (begin or end):
                marks=tag(note,'notations')
                tag(marks,'slur',type='start' if begin else 'stop',number='1')
                if end and i!=7 and not low:
                    tag(tag(marks,'articulations'),'breath-mark')
            pos+=n
        assert pos==10
    ET.indent(root)
    ET.ElementTree(root).write(HERE/'bass.musicxml' if low else TWELVE/'lead.musicxml',
                               encoding='utf-8',xml_declaration=True)
    return sorted(events)


def bass(scratch):
    score(True)
    exe = 'C:/Program Files/MuseScore 4/bin/MuseScore4.exe'
    subprocess.run([exe,'-o',scratch/'source.mscz','bass.musicxml'],cwd=HERE,
                   creationflags=subprocess.CREATE_NO_WINDOW,check=True,timeout=60)
    attrs=dict(museUID='122',museCategory='Muse Woodwinds',musePack='Muse Woodwinds',
               museVendorName='Muse',museName='Bass Flute',playbackSetupData='winds.flute.bass')
    meta=dict(id='122',type='muse_sampler_sound_pack',vendor='MuseSounds',attributes=attrs)
    with zipfile.ZipFile(scratch/'source.mscz') as z, zipfile.ZipFile(scratch/'mapped.mscz','w') as out:
        for entry in z.namelist():
            data=z.read(entry)
            if entry=='audiosettings.json':
                setting=json.loads(data)
                track={'instrumentId':'bass-flute','partId':'1','in':dict(resourceMeta=meta,unitConfiguration={}),
                       'out':dict(balance=0,fxChain={},volumeDb=0),'soloMuteState':dict(mute=False,solo=False)}
                setting['tracks']=[track]
                data=json.dumps(setting).encode()
            out.writestr(entry,data)
    subprocess.run([exe,'--tracks-diff','bass.json','-o','bass.wav',scratch/'mapped.mscz'],
                   cwd=HERE,creationflags=subprocess.CREATE_NO_WINDOW,check=True,timeout=80)
    tracks=json.loads((HERE/'bass.json').read_text(encoding='utf-8-sig'))['newTracks']
    print(tracks)
    assert [(t.get('category'),t.get('soundId')) for t in tracks if t['partId']=='1']==[('Muse Woodwinds','122')]


if __name__=='__main__' and 'bass' in sys.argv:
    bass(Path(sys.argv[-1]))


def ocarina():
    player=runpy.run_path(str(HERE.parent/'water-ocarina-06/render.py'))
    seq=score(False)
    assert [p for t,p,v in seq if v]==[62,69,72,69,71,67,62,69,74,72,69,
                                       65,67,69,65,67,69,71,67,72,69,67,65,64,62]
    events=[(mido.Message('note_on' if v else 'note_off',note=p,velocity=v),t) for t,p,v in seq]
    midi=mido.MidiFile(ticks_per_beat=500)
    tr=midi.add_track()
    tick=0
    for msg,t in events:
        nxt=round(t*1000)
        tr.append(msg.copy(note=msg.note+12,time=nxt-tick))
        tick=nxt
    midi.save(TWELVE/'lead.mid')
    player['prior']['events']=events
    player['perform'].__globals__['HERE']=TWELVE
    player['perform']()
    (TWELVE/'Upper.wav').replace(TWELVE/'dry-lead.wav')


if __name__=='__main__' and 'lead' in sys.argv:
    ocarina()


def harp(sings, *, dry_only=False):
    # Time in tenths of a bar. Keep the 3+2 accents below the melody.
    part=[[(0,k,v)] for k,v in zip([50,48,43,50,53,43,45,38],[57,52,51,49,52,53,50,52])]
    if sings:
        for i,line in enumerate(theme):
            pos=0
            for j,token in enumerate(line.split()):
                if token[0]!='-':
                    part[i].append((pos+.12,keys[token[0]],levels[i][j]))
                pos+=int(token[1:])
        for i,extra in [(1,[(3,55,38)]),(3,[(4,57,42),(7,65,50),(8,64,41)]),
                        (7,[(1,45,42),(2,53,40),(4,57,37)])]:
            part[i].extend(extra)
    else:
        # A-D-E-B is the water character's call, now in the harp.
        for i,phrase in enumerate([
            [(1,57,57),(3,62,64),(5,64,68),(7,59,54)],
            [(2,55,40),(5,64,47),(7,62,43),(8,60,37)],
            [(1,57,51),(3,62,58),(5,64,62),(7,59,49)],
            [(2,57,48),(5,65,55),(7,69,56),(9,64,38)],
            [(2,60,42),(4,65,48),(6,69,52),(8,60,35)],
            [(2,50,38),(4,59,44),(6,62,49),(8,55,37)],
            [(1,57,52),(3,62,59),(5,64,65),(7,59,47)],
            [(1,45,41),(2,53,47),(4,57,51),(5,62,54),(6,69,39)]]):
            part[i].extend(phrase)
    rr={}
    out=np.zeros((18*sr,2))
    for i,bar in enumerate(part):
        for pos,k,v in bar:
            note='C C# D D# E F F# G G# A A# B'.split()[k%12]+str(k//12-2)
            rr[k]=3-rr.get(k,2)
            path=Path('production/.local/instruments/Harp/Samples')/f'EWHarp_Normal_{note}_v2_RR{rr[k]}.wav'
            x,r=sf.read(path,always_2d=True)
            assert r==sr
            start=round(sr*(starts[i]+pos*(starts[i+1]-starts[i])/10+.012))
            power=abs(x).max(axis=1)
            x=x[max(0,int(np.argmax(power>.04*power.max()))-140):][:len(out)-start]
            x *= (.084/np.sqrt(np.mean(x[:sr//6]**2)))*(v/64)**1.38
            t=np.arange(len(x))/sr
            x *= np.exp(-np.maximum(t-(.56 if i<7 else 1.25),0)/(.48 if i<7 else .85))[:,None]
            out[start:start+len(x)] += x
    if dry_only:
        return out
    return match(out+.16*match(old['take']['space'](out),loud(out)),-26 if sings else -28.5)


def mix():
    tracks=json.loads((HERE/'bass.json').read_text(encoding='utf-8-sig'))['newTracks']
    assert tracks[0]['soundId']=='122' and tracks[0]['category']=='Muse Woodwinds'
    bassline,r=sf.read(HERE/'bass.wav')
    assert r==sr and len(bassline)>=18*sr
    bassline=match(bassline[:18*sr],-33)
    dry,r=sf.read(TWELVE/'dry-lead.wav')
    assert r==sr and dry.shape==bassline.shape
    pitches=[]
    for t,key,v in score(False):
        if not v:
            continue
        w=dry[round((t+.065)*sr):round((t+.161)*sr)].mean(axis=1)
        hz=np.argmax(abs(np.fft.rfft(w*np.hanning(len(w)),sr)))
        pitches.append(float(1200*np.log2(hz/440)-100*(key+12-69)))
    assert len(pitches)==25 and max(map(abs,pitches))<45, pitches
    gain=np.interp(np.arange(len(dry))/sr,
                   [0,.7,2.2,3.6,4.8,5.6,6.2,7.2,7.5,9.3,10.6,11.4,12.9,13.6,14.8],
                   [-1,0,.5,-3,0,-1,.8,-5,-2,0,.6,1,-1,.5,-7])
    dry=match(dry*10**(gain[:,None]/20),-21)
    lead=match(dry+match(old['ref']['reflections'](dry),-31),-23.5)
    lead+=match(old['take']['space'](dry),-30.5)
    _,water=old['lead']()
    all_takes=[sf.read(p/'upper.wav')[0] for p in (old['HERE'],old['TEN'])]
    for path,voice,sings in [(HERE,water,True),(TWELVE,lead,False)]:
        h=harp(sings)
        sf.write(path/'harp.wav',h,sr,subtype='FLOAT')
        y=voice+h+bassline
        width=.93 if sings else .73
        y=match(width*y+(1-width)*y.mean(axis=1,keepdims=True),-20)
        y[-sr//2:]*=np.linspace(1,0,sr//2)[:,None]
        sf.write(path/'upper.wav',y,sr,subtype='PCM_24')
        sf.write(path/'upper.mp3',y,sr)
        all_takes.append(y)
    path=HERE/'A09-A10-A11-A12.mp3'
    sf.write(path,np.concatenate(all_takes),sr)
    decoded,r=sf.read(path)
    assert decoded.shape==(72*sr,2) and r==sr and np.isfinite(decoded).all()
    result=[]
    for x in np.split(decoded,4):
        corr=float(np.corrcoef(x.T)[0,1])
        assert corr>.5 and .1<abs(x).max()<.98
        assert all(np.std(chunk)>.001 for chunk in np.split(x[:15*sr],15))
        result.append(dict(lufs=loud(x),peak=float(abs(x).max()),correlation=corr))
    print(result)
    assert np.ptp([row['lufs'] for row in result])<.1
    (HERE/'check.json').write_text(json.dumps(dict(mixes=result,ocarina_cents=pitches),indent=2))


if __name__=='__main__' and 'mix' in sys.argv:
    mix()
