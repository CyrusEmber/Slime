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


def sessions():
    yield 'depth',excerpt(OLD/'strings.musicxml',[3],12,WATER),[STRINGS[3]]
    yield 'breath',excerpt(OLD/'bass.musicxml',[0],0,WATER),[BASS]
    yield 'ascent',excerpt(OLD/'strings.musicxml',range(5),8,RISE),STRINGS
    yield 'air',excerpt(OLD/'strings.musicxml',[1,3],12,AIR),[STRINGS[1],STRINGS[3]]
    # Hand the original A07 water melody to the first violins for eight bars.
    song = excerpt(HERE.parent/'water-ocarina-07/A07.musicxml',[0],0,THEME)
    listing = song.getroot().find('part-list')
    listing[0] = ET.parse(OLD/'strings.musicxml').find('part-list')[0]
    for j,m in enumerate(song.find('part')):
        if j in (5,6):
            m.find('direction/direction-type/dynamics')[0].tag='mp'
            for note in m.findall('note'):
                note.set('dynamics',str(min(69,int(note.get('dynamics','64')))))
    yield 'solo',song,[STRINGS[0]]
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
