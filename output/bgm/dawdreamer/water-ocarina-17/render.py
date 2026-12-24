"""A17, phrase edit of A16. See docs/design/music/water.md for credits."""
from pathlib import Path
import json
import runpy
import sys

import numpy as np
import soundfile as sf

here = Path(__file__).resolve().parent
prev = here.parent/'water-ocarina-16'
a16 = runpy.run_path(str(prev/'render.py'))
sr, match, loud = (a16[k] for k in ('sr','match','loud'))
room = a16['old']['take']['space']
if '--stems' in sys.argv or not (here/'harp.wav').exists():
    a16['mix'](stems=here)


def read(name, folder=here):
    x, rate = sf.read(folder/(name+'.wav'))
    assert rate == sr and x.shape[1] == 2 and np.isfinite(x).all() and x.std() > .0001
    return x


def frame(t):
    return round(sr*t)


def level(x, db):
    y = np.pad(x, ((0,(-len(x))%(sr//10)),(0,0)))
    return match(y,db)[:len(x)]


def curve(x, points):
    return np.interp(np.arange(len(x))/sr,*np.array(points).T)[:,None]


out = np.zeros((frame(89),2))


def place(x, at, start, end, gain=1, attack=.06, release=.35):
    i = frame(at)
    y = x[frame(start):frame(end)][:len(out)-i]
    assert len(y) > frame(attack+release)
    dur = len(y)/sr
    env = curve(y, [(0,0),(attack,1),(dur-release,1),(dur,0)])
    out[i:i+len(y)] += y * gain * env


def mix():
    for name, instrument in [('flute','flute'),('marimba','marimba')]:
        tracks = json.loads((here/(name+'.json')).read_text(encoding='utf-8-sig'))['newTracks']
        active = [t for t in tracks if t['partId']!='999']
        assert len(active)==1 and active[0]['instrumentId']==instrument
        if name=='flute':
            assert active[0]['soundId']=='119'

    bed = read('bed')
    keys = read('keys')
    strings = read('ensemble')
    harp = read('harp')
    voice = read('surface')
    flute = level(read('flute'),-31)
    # A16's first eight measures. Carry the decay independently over the dive.
    place(bed,0,0,15.2,1,.001,.11)
    place(voice+harp,15.09,15.09,18,1,.11,.8)
    # Start at the second half of the descent. Let the piano decay past the
    # underwater section, with the next string pickup already underneath.
    place(bed,15.14,19.10,43.85,1,.12,1.6)
    place(keys,15.14,19.10,44.2,.72,.2,1.6)
    place(bed,37.74,54.90,67.59,1,1.15,.15)
    place(strings,36.94,11.7,25.19,.84,2.2,.14)
    place(flute,37.74,12.50,25.19,.78,1.6,.15)

    # Full two-bar low phrase followed by the four-bar high answer from A07.
    low = level(read('Peruvian',prev),-25)
    low += level(room(low),-29)
    place(low,38.37,3.89,10.4,1,.12,1.8)
    place(voice,42.32,7.38,17.99,.92,.16,1.7)

    # Keep the second half of the first cadence ringing below the next pickup.
    place(bed,50.32,67.48,84.30,.92,.14,1.55)
    first = strings*curve(strings,[(25,.31),(32,.42),(37,.52),(40,.69)])
    place(first,50.32,25.08,41.8,1,.14,1.45)
    place(harp,50.44,0,18,.49,.005,1.3)
    place(flute,50.32,25.08,41.7,.83,.13,1.6)
    place(bed,65.52,67.48,90.6,1,.14,1.2)
    place(strings,65.52,25.08,48.1,1.04,.14,1.7)
    place(flute,65.52,25.08,48.1,1.15,.14,2.5)
    lower = level(read('Peruvian',here.parent/'water-ocarina-07'),-27)
    place(lower+level(room(lower),-36),65.64,0,18,1,.005,1.7)

    # Opening call, soft and near, over the resolving string chord.
    farewell = (voice+harp)[:frame(3.69)].copy()
    farewell[-frame(.18):] *= np.linspace(1,0,frame(.18))[:,None]
    tail = np.pad(farewell,((0,2*sr),(0,0)))
    place(tail+level(room(tail),-34),82.44,0,5.69,.64,.005,.95)

    # Soften the mallet and send more to the room than to the direct signal.
    mallet = read('marimba')
    filt = np.cumsum(np.pad(mallet,((13,0),(0,0))),axis=0)
    soft = (filt[13:]-filt[:-13])/13
    distant = level(soft,-41)+level(room(soft),-39)
    place(distant,21.04,25,45,1,.4,1.5)
    place(distant,85.24,82.65,86.40,.58,.2,1)

    width = curve(out,[(0,.93),(15,.93),(20,.70),(37,.70),(50,.83),(65,.80),(81,.78),(89,.88)])
    master = out*width + out.mean(axis=1,keepdims=True)*(1-width)
    master[-sr:] *= np.linspace(1,0,sr)[:,None]
    master = match(master,-20)
    print('peak',abs(master).max(), 'corr',np.corrcoef(master.T)[0,1],flush=True)
    assert abs(master).max()<.97
    for ext in ('wav','mp3'):
        path = here/('A17.'+ext)
        sf.write(path,master,sr,subtype='PCM_24' if ext=='wav' else None)
        x = read('A17') if ext=='wav' else sf.read(path)[0]
        assert sf.info(path).samplerate==sr and x.shape==out.shape and np.isfinite(x).all()
        stats = loud(x),abs(x).max(),np.corrcoef(x.T)[0,1]
        print(ext,stats,flush=True)
        assert abs(stats[0]+20)<.2 and stats[1]<.98 and stats[2]>.5
        assert min(x[i*sr:(i+1)*sr].std() for i in range(86))>.0006
        assert abs(x[-100:]).max()<.001


if __name__=='__main__':
    mix()
