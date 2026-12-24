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
RISE = [1.64,1.53,1.45,1.38,1.36,1.4,1.52,1.72]
WATER = [2.0]*8
AIR = [2.05,2.03,1.96,1.96]
THEME = [1.83,1.88,1.80,1.99,1.82,1.89,1.84,2.15]
assert abs(sum(RISE)-12)<1e-6 and sum(AIR)==8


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
    yield 'ascent',excerpt(OLD/'strings.musicxml',range(5),4,RISE),STRINGS
    yield 'air',excerpt(OLD/'strings.musicxml',[1,3],12,AIR),[STRINGS[1],STRINGS[3]]
    # Hand the original A07 water melody to the first violins for eight bars.
    song = excerpt(HERE.parent/'water-ocarina-07/A07.musicxml',[0],0,THEME)
    listing = song.getroot().find('part-list')
    listing[0] = ET.parse(OLD/'strings.musicxml').find('part-list')[0]
    yield 'solo',song,[STRINGS[0]]


if __name__=='__main__':
    for name,score,tracks in sessions():
        if len(sys.argv)==2 or name in sys.argv[2:]:
            render(Path(sys.argv[1]),name,score,tracks)
