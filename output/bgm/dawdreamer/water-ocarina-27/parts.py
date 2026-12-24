"""Rehearse existing Slime scores at the A20 phrase tempos. No new pitches."""
from copy import deepcopy
import json
from pathlib import Path
import subprocess
import sys
import xml.etree.ElementTree as ET
import zipfile

HERE = Path(__file__).resolve().parent
OLD = HERE.parent/'water-ocarina-16'
RISE = [2.0]*4
WATER = [2.0]*8
AIR = [2.05,2.03,1.96,1.96]
THEME = [1.83,1.88,1.80,1.99,1.82,1.89,1.84,2.15]
assert abs(sum(RISE)-8)<1e-6 and sum(AIR)==8


def render(tmp, name, score, tracks):
    def muse(*args):
        subprocess.run(['C:/Program Files/MuseScore 4/bin/MuseScore4.exe',*args],cwd=HERE,
                       creationflags=subprocess.CREATE_NO_WINDOW,check=True,timeout=180)
    xml = HERE/(name+'.musicxml')
    ET.indent(score)
    score.write(xml,encoding='utf-8',xml_declaration=True)
    src, mapped = tmp/(name+'.mscz'),tmp/(name+'-mapped.mscz')
    muse('-o',src,xml)
    with zipfile.ZipFile(src) as z, zipfile.ZipFile(mapped,'w') as dest:
        for key in z.namelist():
            data = z.read(key)
            if key=='audiosettings.json':
                cfg = json.loads(data)
                cfg['tracks'] = []
                for i,(inst,uid,title,setup,pan) in enumerate(tracks,1):
                    pack = 'Muse Woodwinds' if uid=='122' else 'Muse Strings'
                    attrs = dict(museUID=uid,museCategory=pack,musePack=pack,museVendorName='Muse',
                                 museName=title,playbackSetupData=setup)
                    meta = dict(id=uid,type='muse_sampler_sound_pack',vendor='MuseSounds',attributes=attrs)
                    cfg['tracks'].append(dict(instrumentId=inst,partId=str(i),
                        out=dict(volumeDb=0,balance=pan,fxChain={}),soloMuteState=dict(mute=False,solo=False),
                        **{'in':dict(resourceMeta=meta,unitConfiguration={})}))
                data = json.dumps(cfg).encode()
            dest.writestr(key,data)
    report = HERE/(name+'.json')
    muse('--tracks-diff',report,'-o',name+'.wav',mapped)
    verify(name,tracks)


def verify(name,tracks):
    data = json.loads((HERE/(name+'.json')).read_text(encoding='utf-8-sig'))
    active = [t for t in data['newTracks'] if t['partId']!='999']
    assert [t.get('soundId') for t in active]==[t[1] for t in tracks],active
    assert all(t.get('type')=='muse_sampler_sound_pack' for t in active)
    print(name,[t['name'] for t in active],flush=True)


STRINGS = [('violins','91','Violins 1','strings.violin.section',-22),
           ('violins','92','Violins 2','strings.violin.section',16),
           ('violas','93','Violas','strings.viola.section',9),
           ('violoncellos','94','Violoncellos','strings.cello.section',-6),
           ('contrabasses','95','Contrabasses','strings.contrabass.section',0)]
BASS = ('bass-flute','122','Bass Flute','winds.flute.bass',-9)


def excerpt(file, voices, offset, durations):
    score = ET.parse(file)
    root = score.getroot()
    listing = root.find('part-list')
    parts = root.findall('part')
    selected = [parts[i] for i in voices]
    listing[:] = [listing[i] for i in voices]
    for p in parts:
        root.remove(p)
    for n,p in enumerate(selected):
        attrs = deepcopy(p[0].find('attributes'))
        p[:] = list(p)[offset:offset+len(durations)]
        if offset:
            p[0].insert(0,attrs)
        for j,(m,d) in enumerate(zip(p,durations,strict=True)):
            m.set('number',str(j+1))
            if n==0:
                direction = m.find('direction[sound]')
                if direction is None:
                    direction = deepcopy(parts[0][offset+j].find('direction[sound]'))
                    m.insert(int(j==0),direction)
                direction.find('sound').set('tempo',str(round(150/d,6)))
        root.append(p)
    return score


CODA=[1.86,1.94,1.95,2.05,2.40,2.60,3.00,3.40]
def arc(voices,bridge=False,cross=False):
    clock=THEME[4:]+CODA
    rows=[
    'A4:C5 B4:D5 E5:D5 F5:E5 D5:G5 E5:A5 G5:C6 B5:A5 A4:F4 G4:E4 A4:F4 E4:D4',
    'F4:A4 G4:B4 C5:A4 A4:D5 B4:D5 C5:E5 E5:G5 G5:E5 F4:D4 E4:C4 F4:D4 A3',
    'C4:F4 D4:G4 E4:G4 F4:A4 G4:B4 E4:A4 G4:C5 B4:E4 D4:A3 C4:G3 D4:A3 F3',
    'F3:C3 G2:D3 A2:E3 D3:A3 G2:D3 A2:E3 D3:A2 C3:G2 D3:A2 D3',
    'F3 G2 A2 D3 G2 A2 C3 A2 D3 C3 D3 D3']
    dynamics='mp mp mf mf mf f f f mf mp mp p'
    if bridge:
        clock=THEME
        rows=['F4:A4 G4:E4 D4:G4 F4 A4:C5 B4:G4 E4:A4 G4:E4',
              'D4 C4 D4 D4 F4 D4 E4 C4',
              'A3 G3 B3 A3 C4 D4 C4 G3',
              'D3:A2 C3:G2 G2:D3 D3:A2 F3:C3 G2:D3 A2:E3 A2']
        dynamics='p p mp p mp mp mp mp'
    else:
        rows=[rows[i] for i in voices]
        if voices==[3,4]:
            rows[0]='F3:C3 G2:D3 A2:E3 D3:A3 G2:D3 A2:E3 C3:G3 A2:E3 A3:F3 G3:E3 A3:F3 E3:D3'
            dynamics='mp mp mf mf mf f f f mf mf mp mp'
    if voices==[4]:
        rows=['D3 C3 G2 D3 F3 G2 A2 A2']
        clock=THEME
        dynamics='p p p p p mp mp mp'
    if cross:
        clock=[2,2.55,1.5,2.03]
        rows=['A2 A2 D3 C3']
        dynamics='pp p p pp'
    score=excerpt(OLD/'strings.musicxml',voices,4,clock)
    for v,(part,row) in enumerate(zip(score.findall('part'),rows,strict=True)):
        for j,(m,bar) in enumerate(zip(part,row.split(),strict=True)):
            for el in list(m):
                if el.tag!='attributes': m.remove(el)
            direction=ET.SubElement(m,'direction')
            dyn=ET.SubElement(ET.SubElement(direction,'direction-type'),'dynamics')
            ET.SubElement(dyn,dynamics.split()[j])
            if v==0: ET.SubElement(direction,'sound',tempo=str(150/clock[j]))
            pitches=bar.split(':')
            tied=len(pitches)==1
            for k in range(2):
                key=pitches[0 if tied else k]
                mark='stop' if k else 'start'
                n=ET.SubElement(m,'note')
                pitch=ET.SubElement(n,'pitch')
                ET.SubElement(pitch,'step').text=key[0]
                ET.SubElement(pitch,'octave').text=key[1]
                ET.SubElement(n,'duration').text='4' if k else '6'
                if tied: ET.SubElement(n,'tie',type=mark)
                ET.SubElement(n,'type').text='quarter'
                if not k: ET.SubElement(n,'dot')
                ET.SubElement(ET.SubElement(n,'notations'),'tied' if tied else 'slur',type=mark)
    return score


def tutti():
    score=excerpt(OLD/'strings.musicxml',[0,2],4,THEME)
    song=excerpt(HERE.parent/'water-ocarina-07/A07.musicxml',[0],0,THEME)
    for v,p in enumerate(score.findall('part')):
        clef=deepcopy(p[0].find('attributes/clef'))
        p[:]=deepcopy(list(song.find('part')))
        attrs=p[0].find('attributes')
        attrs.remove(attrs.find('clef'))
        attrs.append(clef)
        for j,m in enumerate(p):
            dr=m.find('direction')
            dr.find('direction-type/dynamics')[0].tag='mf' if j<6 else 'f'
            if v: dr.remove(dr.find('sound'))
            for n in m.findall('note[pitch]'):
                octave=n.find('pitch/octave')
                octave.text=str(int(octave.text)-v)
                n.set('dynamics',str(min(94,max(72,int(n.get('dynamics',75))))))
    return score

def after_air():
    score=excerpt(OLD/'bass.musicxml',[0],0,AIR)
    for j,(m,notes) in enumerate(zip(score.find('part'),[
        [('R',4),('D',6)],[('C',6),('G',4)],
        [('R',2),('D',4),('G',4)],[('F',4),('D',4),('R',2)]],strict=True)):
        for el in list(m):
            if el.tag!='attributes':m.remove(el)
        dr=ET.SubElement(m,'direction')
        ET.SubElement(ET.SubElement(ET.SubElement(dr,'direction-type'),'dynamics'),['p','p','mp','p'][j])
        ET.SubElement(dr,'sound',tempo=str(150/AIR[j]))
        for key,dur in notes:
            n=ET.SubElement(m,'note')
            if key=='R': ET.SubElement(n,'rest')
            else:
                pitch=ET.SubElement(n,'pitch')
                ET.SubElement(pitch,'step').text=key
                ET.SubElement(pitch,'octave').text='4'
            ET.SubElement(n,'duration').text=str(dur)
            ET.SubElement(n,'type').text='eighth' if dur==2 else 'quarter'
            if dur==6:ET.SubElement(n,'dot')
            if key!='R' and (j,key) in [(0,'D'),(1,'G'),(2,'D'),(3,'D')]:
                ET.SubElement(ET.SubElement(n,'notations'),'slur',type='start' if j in (0,2) else 'stop')
    return score

def sessions():
    yield 'after_air',after_air(),[BASS]
    yield 'crossing',arc([4],cross=True),[STRINGS[4]]
    yield 'tutti',tutti(),[STRINGS[0],STRINGS[2]]
    yield 'underlay',arc([4]),[STRINGS[4]]
    yield 'crest',arc([0,1,2]),STRINGS[:3]
    yield 'low_arc',arc([3,4]),STRINGS[3:]
    yield 'veil',arc([0,1,2,3],True),STRINGS[:4]
    swell=excerpt(OLD/'strings.musicxml',[3,4],4,AIR+[2]*3)
    cello,bass=swell.findall('part')
    pattern=deepcopy(bass[6].findall('note'))
    for part,keys in [(cello,'A3 G3 D3 A2'),(bass,'D3 C3 G2 D3')]:
        part[:]=list(part)[:4]
        for j,(m,key) in enumerate(zip(part,keys.split(),strict=True)):
            for el in list(m):
                if el.tag!='attributes':m.remove(el)
            dr=ET.SubElement(m,'direction')
            ET.SubElement(ET.SubElement(ET.SubElement(dr,'direction-type'),'dynamics'),['pp','p','mp','p'][j])
            if part is cello:ET.SubElement(dr,'sound',tempo=str(150/AIR[j]))
            for n in deepcopy(pattern):
                n.find('pitch/step').text=key[0]
                n.find('pitch/octave').text=key[1]
                m.append(n)
    yield 'swell',swell,STRINGS[3:]
    yield 'depth',excerpt(OLD/'strings.musicxml',[3],12,WATER),[STRINGS[3]]
    yield 'breath',excerpt(OLD/'bass.musicxml',[0],0,WATER),[BASS]
    yield 'ascent',excerpt(OLD/'strings.musicxml',range(5),8,RISE),STRINGS
    yield 'air',excerpt(OLD/'strings.musicxml',[1,3],12,AIR),[STRINGS[1],STRINGS[3]]
    for name,clock,roots in [('undertow',WATER,'D3 C3 G2 D3 F3 G3 A2 D3'),
                             ('foundation',THEME,'D3 C3 G2 D3 F3 G2 A2 D3')]:
        bass=excerpt(OLD/'strings.musicxml',[4],4,clock)
        part=bass.find('part')
        pattern=deepcopy(part[6].findall('note'))
        for j,(m,key) in enumerate(zip(part,roots.split(),strict=True)):
            for el in list(m):
                if el.tag!='attributes':
                    m.remove(el)
            direction=ET.SubElement(m,'direction')
            dyn=ET.SubElement(ET.SubElement(direction,'direction-type'),'dynamics')
            ET.SubElement(dyn,('p' if j<4 else 'mp') if name=='undertow' else ('mp' if j<4 else 'mf'))
            ET.SubElement(direction,'sound',tempo=str(150/clock[j]))
            for note in deepcopy(pattern):
                note.find('pitch/step').text=key[0]
                note.find('pitch/octave').text=key[1]
                m.append(note)
        yield name,bass,[STRINGS[4]]


if __name__=='__main__':
    for name,score,tracks in sessions():
        if len(sys.argv)==2 or name in sys.argv[2:]:
            render(Path(sys.argv[1]),name,score,tracks)
