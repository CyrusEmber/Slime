"""A19, full-length listening mix. See docs/design/music/water.md for sources."""
from pathlib import Path
import json
import runpy
import sys

import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
LAST = HERE.parent/'water-ocarina-18'
old = runpy.run_path(str(LAST/'render.py'))
sr,idx,read,gain,level,match,loud,voice,phrase,room = (
    old[k] for k in ('sr','idx','read','gain','level','match','loud','voice','phrase','room'))


def part(name, uid, folder=HERE):
    data = json.loads((folder/(name+'.json')).read_text(encoding='utf-8-sig'))
    active = [t for t in data['newTracks'] if t['partId']!='999']
    assert len(active)==1 and active[0].get('soundId')==str(uid)
    return read(name,folder)


def mix():
    out = np.zeros((89*sr,2))

    def add(x, time, start=0, end=None, scale=1, attack=.004, release=.3):
        pos = idx(time)
        y = x[idx(start):idx(end) if end is not None else None][:len(out)-pos]
        duration = len(y)/sr
        assert duration>attack+release
        env = gain(y,[(0,0),(attack,1),(duration-release,1),(duration,0)])
        out[pos:pos+len(y)] += y*env*scale

    high, low = read('Upper'),read('Peruvian')
    bass, harp, ripples = read('bass_room'),read('harp'),read('ripples')
    strings = read('ensemble')
    flute = level(part('flute',119,old['WINDS']),-31.5)
    cello = part('cello',94)
    viola = part('viola',93)
    violin = part('violin',91)
    if '--piano' in sys.argv or not (HERE/'grand.wav').exists():
        runpy.run_path(str(HERE/'piano.py'))['conform']()
    grand = read('grand',HERE)
    assert grand.shape==out.shape
    # The sustained bass of the quiet piano take carries farther than its
    # moving bass. Ease it back before the rising arpeggios enter.
    grand *= gain(grand,[(0,.58),(33,.58),(42,.97),(50,1),(57,1),(61,1.06),(66,.95)])
    add(grand,0)
    add(level(room(grand),-39),0)

    # Keep the opening. Piano enters under the last held D before the dive.
    add(read('surface')+harp,0)
    add(bass,0,0,15.19,release=.36)
    add(ripples,15.11,19.07,23.58,attack=.11,release=.55)
    add(bass,15.11,19.07,23.58,.87,.17,.54)
    add(voice(phrase(read('Upper',old['OLD']),3.96,5.3),-24,
              [(0,.06),(1,.27),(3.55,1)]),15.2)
    add(read('keys'),15.45,19.16,47,.32,.5,2.4)

    # Rejoin the bass flute and the cello under the slow ocarina.
    submerged = level(phrase(cello,0,18.2,.43),-34.5)
    add(submerged+level(room(submerged),-39),20.2)
    add(level(part('bass_flute',122),-34),20.2)
    slow = read('slow-harp')
    add(level(slow,-34.8)+level(room(slow),-36),20.2)
    add(voice(phrase(low,0,18.7),-24.1,[(0,.98),(8,1),(11,.91),(16,.62),(18,.42)]),20.2)
    mallet = read('marimba',old['WINDS'])[idx(25):idx(35)]
    sums = np.cumsum(np.pad(mallet,((8,0),(0,0))),axis=0)
    soft = (sums[8:]-sums[:-8])/8
    add(level(soft,-37.5)+level(room(soft),-40),22.16)

    # A shared pickup. Let the ensemble give way to independent inner
    # voices on the first crest, leaving the piano's D pedal exposed.
    arc = [(10,.4),(13.2,.81),(16.9,.83),(17.2,.60),(19.6,.94),(24,.84),(25.2,.33)]
    add(strings*gain(strings,arc),35.8,10.6,25.2,1,2.85,.47)
    add(flute,37.3,12.1,25.2,.77,1.4,.47)
    swell = phrase(ripples,55.05,12.54,.14)
    add(swell+level(room(swell),-36),37.85,scale=.79,attack=.82)
    add(bass,37.85,55.05,67.59,.85,.85,.19)
    add(voice(phrase(low,22,8.52),-23.8,[(0,.46),(3,.27),(7,0)]),38.4)
    pickup = phrase(high,52.50,3.74,.15)
    add(voice(pickup,-23.6)+level(room(pickup),-34),46.58)

    # D pedal -> F, G, Am7, Asus. Keep the old tonic bass out of the cadence.
    add(level(phrase(viola,25.16,15.20,.29),-30),50.36)
    lead_strings = level(phrase(violin,25.16,15.20,.28),-26.8)
    add(lead_strings*gain(lead_strings,[(0,.81),(5,.89),(7.5,.64),(11,.77),(13,.92),(15,.48)]),50.36)
    add(level(part('flute',119),-33.5),50.4)
    add(voice(phrase(high,34,7.85),-22.6),50.4)
    add(voice(phrase(low,52.50,7.91),-20.4),57.9)
    add(bass,57.84,75.04,80.65,.76,.14,.37)
    add(ripples,57.84,75.04,80.65,.59,.13,.38)

    # Second crest. Let the moving cello and full bass arrive on the downbeat.
    # The upper strings play the Slime variation across the water melody.
    add(strings,63.83,23.43,48,1.05,.84,1.6)
    add(flute,64.1,23.7,48,1,1.45,1.7)
    add(ripples,63.96,65.96,90.6,.91,1.25,.8)
    add(bass,64.35,66.35,90.6,.97,1.1,.76)
    add(voice(phrase(high,64,15.85),-21.2),65.6)
    descant = level(part('descant',91),-28.5)
    add(descant*gain(descant,[(0,.67),(6,.85),(10,1.07),(14,1.13),(17,.6)]),65.6)
    # 18.20 s in the new cello take vs 17.20 s in the A16 take.
    add(level(cello[idx(26.16):],-29.8),65.56,release=1.5)
    tail = phrase(strings,38.2,9.8,.5)
    add(level(room(tail),-33),78.6,release=1.5)
    add(voice(phrase(low,88,5.52),-26.4),80.94,release=1.65)
    width = gain(out,[(0,.93),(15,.93),(20,.71),(34,.71),(48,.84),(65,.84),(80,.81),(89,.9)])
    result = out*width+out.mean(axis=1,keepdims=True)*(1-width)
    result[-sr:] *= np.linspace(1,0,sr)[:,None]
    return match(result,-20)


def export(x):
    print('peak',abs(x).max(),'corr',np.corrcoef(x.T)[0,1],flush=True)
    assert abs(x).max()<.97
    for ext in ('wav','mp3'):
        path = HERE/('A19.'+ext)
        sf.write(path,x,sr,subtype='PCM_24' if ext=='wav' else None)
        y,rate = sf.read(path)
        assert rate==sr and y.shape==(sr*89,2) and np.isfinite(y).all()
        stats = loud(y),abs(y).max(),np.corrcoef(y.T)[0,1]
        print(ext,stats,flush=True)
        assert abs(stats[0]+20)<.2 and stats[1]<.98 and stats[2]>.5
        assert min(y[i*sr:(i+1)*sr].std() for i in range(86))>.0006
        assert abs(y[-100:]).max()<.001


if __name__=='__main__':
    export(mix())
