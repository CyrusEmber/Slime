"""Export complete inner parts from the existing score at the A18 tempo."""
from pathlib import Path
import json
import subprocess
import sys
import xml.etree.ElementTree as ET
import zipfile

HERE = Path(__file__).resolve().parent
ORIG = HERE.parent/'water-ocarina-16'
TMP = Path(sys.argv[1])
WATER = [0,2.21,4.47,6.55,9.16,11.32,13.54,15.72,18.20]


def muse(*args):
    subprocess.run(['C:/Program Files/MuseScore 4/bin/MuseScore4.exe',*args],
                   cwd=HERE,creationflags=subprocess.CREATE_NO_WINDOW,check=True,timeout=180)


def export(name, index, inst, uid, pack, title, setup):
    if '--only' in sys.argv and name != sys.argv[sys.argv.index('--only') + 1]:
        return
    wind = inst=='bass-flute'
    counter = name in ('flute','descant')
    tree = ET.parse(HERE.parent/'water-ocarina-12/lead.musicxml' if counter else
                    ORIG/('bass.musicxml' if wind else 'strings.musicxml'))
    root = tree.getroot()
    parts = root.findall('part')
    part = parts[index]
    if index:
        for src,dst in zip(parts[0],part,strict=True):
            direction = src.find('direction[sound]')
            assert direction is not None
            dst.insert(int(dst.find('attributes') is not None),direction)
    for other in parts:
        if other is not part:
            root.remove(other)
    items = root.find('part-list')
    items[:] = [items[index]]
    if counter:
        # Existing eight-bar Slime variation, with its own slurs and breaths.
        strings = name=='descant'
        for field in ('part-name','instrument-name'):
            items.find('.//'+field).text = 'Violins' if strings else 'Flute'
        items.find('.//instrument-sound').text = 'strings.group.violin' if strings else 'wind.flutes.flute'
        items.find('.//midi-program').text = '41' if strings else '74'
        if strings:
            ET.SubElement(items.find('.//score-instrument'),'ensemble').text='14'
    if wind:
        part[:] = list(part)[:8]
    if wind or name=='cello':
        for m, start, end in zip(part,WATER,WATER[1:]):
            m.find('direction/sound').set('tempo',str(round(150/(end-start),6)))
    score = HERE/(name+'.musicxml')
    tree.write(score,encoding='utf-8',xml_declaration=True)
    src, mapped = TMP/(name+'.mscz'),TMP/(name+'-mapped.mscz')
    muse('-o',src,score)
    with zipfile.ZipFile(src) as z, zipfile.ZipFile(mapped,'w') as dest:
        for key in z.namelist():
            data = z.read(key)
            if key=='audiosettings.json':
                cfg = json.loads(data)
                attrs = dict(museUID=uid,museCategory=pack,musePack=pack,museVendorName='Muse',
                             museName=title,playbackSetupData=setup)
                meta = dict(id=uid,type='muse_sampler_sound_pack',vendor='MuseSounds',attributes=attrs)
                cfg['tracks'] = [dict(instrumentId=inst,partId='1',
                    out=dict(volumeDb=0,balance=0,fxChain={}),soloMuteState=dict(mute=False,solo=False),
                    **{'in':dict(resourceMeta=meta,unitConfiguration={})})]
                data = json.dumps(cfg).encode()
            dest.writestr(key,data)
    report = HERE/(name+'.json')
    muse('--tracks-diff',report,'-o',name+'.wav',mapped)
    tracks = json.loads(report.read_text(encoding='utf-8-sig'))['newTracks']
    ids = [(t.get('category'),t.get('soundId')) for t in tracks if t['partId']!='999']
    print(name,ids,flush=True)
    assert ids==[(pack,uid)]


if __name__=='__main__' and '--counter' not in sys.argv:
    export('cello',3,'violoncellos','94','Muse Strings','Violoncellos','strings.cello.section')
    export('bass_flute',0,'bass-flute','122','Muse Woodwinds','Bass Flute','winds.flute.bass')
    export('violin',0,'violins','91','Muse Strings','Violins 1','strings.violin.section')
    export('viola',2,'violas','93','Muse Strings','Violas','strings.viola.section')
if __name__=='__main__':
    export('flute',0,'flute','119','Muse Woodwinds','Flute 2','winds.flute')
    export('descant',0,'violins','91','Muse Strings','Violins 1','strings.violin.section')
