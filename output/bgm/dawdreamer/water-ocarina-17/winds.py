"""Render whole A16 inner parts as wind doublings, at concert pitch."""
import json
from pathlib import Path
import subprocess
import sys
import xml.etree.ElementTree as ET
import zipfile

HERE = Path(__file__).resolve().parent
TMP = Path(sys.argv[1])


def muse(*args):
    subprocess.run(['C:/Program Files/MuseScore 4/bin/MuseScore4.exe', *args],
                   cwd=HERE, creationflags=subprocess.CREATE_NO_WINDOW, check=True, timeout=180)


def double(name, index, uid, pack, title, sound, program):
    tree = ET.parse(HERE.parent/'water-ocarina-16/strings.musicxml')
    root = tree.getroot()
    parts = root.findall('part')
    part = parts[index]
    for a,b in zip(parts[0],part,strict=True):
        tempo = a.find("direction[sound]")
        if tempo is not None:
            b.insert(1 if b.find('attributes') is not None else 0,tempo)
    for p in parts:
        if p != part:
            root.remove(p)
    listing = root.find('part-list')
    info = listing[index]
    listing[:] = [info]
    info.find('part-name').text = title
    instrument = info.find('score-instrument')
    instrument.remove(instrument.find('ensemble'))
    instrument.find('instrument-name').text = title
    instrument.find('instrument-sound').text = sound
    info.find('.//midi-program').text = str(program)
    clef = part.find('.//clef')
    clef.find('sign').text = 'G'
    clef.find('line').text = '2'
    xml = HERE/(name+'.musicxml')
    tree.write(xml,encoding='utf-8',xml_declaration=True)
    src, mapped = TMP/(name+'.mscz'), TMP/(name+'-mapped.mscz')
    muse('-o',src,xml)
    with zipfile.ZipFile(src) as z, zipfile.ZipFile(mapped,'w') as dst:
        for entry in z.namelist():
            data = z.read(entry)
            if entry == 'audiosettings.json':
                config = json.loads(data)
                attrs = dict(museUID=uid,museCategory=pack,musePack=pack,museVendorName='Muse',
                             museName=title,playbackSetupData=sound)
                meta = dict(id=uid,type='muse_sampler_sound_pack',vendor='MuseSounds',attributes=attrs)
                config['tracks'] = [dict(instrumentId=name,partId='1',
                    out=dict(volumeDb=0,balance=0,fxChain={}),
                    soloMuteState=dict(mute=False,solo=False),
                    **{'in':dict(resourceMeta=meta,unitConfiguration={})})]
                data = json.dumps(config).encode()
            dst.writestr(entry,data)
    report = HERE/(name+'.json')
    muse('--tracks-diff',report,'-o',name+'.wav',mapped)
    ids = [(t.get('category'),t.get('soundId')) for t in
           json.loads(report.read_text(encoding='utf-8-sig'))['newTracks'] if t['partId']!='999']
    print(ids,flush=True)
    assert ids == [(pack,uid)]


def marimba():
    # Revoice the sparse A16 replies without changing their pitches or timing.
    tree = ET.parse(HERE.parent/'water-ocarina-16/flute.musicxml')
    for field in ('part-name','instrument-name'):
        tree.find('.//'+field).text = 'Marimba'
    tree.find('.//instrument-sound').text = 'pitched-percussion.marimba'
    tree.find('.//midi-program').text = '13'
    tree.write(HERE/'marimba.musicxml',encoding='utf-8',xml_declaration=True)
    muse('--tracks-diff','marimba.json','-o','marimba.wav','marimba.musicxml')
    report = json.loads((HERE/'marimba.json').read_text(encoding='utf-8-sig'))
    print(report['newTracks'],flush=True)
    assert any(t['instrumentId']=='marimba' for t in report['newTracks'])


marimba()
double('flute',1,'119','Muse Woodwinds','Flute 2','winds.flute',74)
