"""A18. Mix whole phrases of the Water theme. Credits in docs/design/music/water.md."""
from pathlib import Path
import json
import runpy
import subprocess
import sys

import imageio_ffmpeg
import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
OLD = HERE.parent/'water-ocarina-16'
WINDS = HERE.parent/'water-ocarina-17'
source = runpy.run_path(str(OLD/'render.py'))
sr, loud, match = (source[k] for k in ('sr','loud','match'))
room = source['old']['take']['space']
reflection = source['old']['ref']['reflections']


def idx(t):
    return round(t*sr)


def read(name, folder=HERE):
    x, rate = sf.read(folder/(name+'.wav'))
    assert rate==sr and x.shape[1]==2 and np.isfinite(x).all() and x.std()>.0001
    return x


def gain(x, points):
    return np.interp(np.arange(len(x))/sr,*np.array(points).T)[:,None]


def level(x, target):
    padded = np.pad(x,((0,(-len(x))%(sr//10)),(0,0)))
    return match(padded,target)[:len(x)]


def phrase(x, start, length, fade=.06):
    clip = x[idx(start):idx(start+length)].copy()
    assert len(clip)==idx(length)
    clip[-idx(fade):] *= np.linspace(1,0,idx(fade))[:,None]
    return np.pad(clip,((0,3*sr),(0,0)))


def underwater(x):
    # Slightly different reflection paths in the two ears. Keep a clear centre.
    n = 1 << (len(x)+sr).bit_length()
    def dark(y, cutoff):
        hz = np.fft.rfftfreq(n,1/sr)[:,None]
        return np.fft.irfft(np.fft.rfft(y,n,axis=0)/(1+(hz/cutoff)**6),n,axis=0)[:len(y)]
    body = dark(x,1200)
    early = dark(reflection(body),1000)
    late = dark(room(body+level(early,-33)),1150)
    return level(body,-26)+level(early,-31)+level(late,-26.5)


def voice(x, volume, depth=None):
    direct = level(x,-22)
    air = direct+level(reflection(direct),-31)+level(room(direct),-30)
    if depth:
        wet = gain(x,depth)
        air = air*(1-wet)+underwater(direct)*wet
    return level(air,volume)


def slow_harp():
    # The alternate A11 accompaniment already carries the water call.
    # Stretch the whole performance to the slower underwater pulse.
    path = HERE/'slow-harp.wav'
    if not path.exists() or '--stems' in sys.argv:
        x = source['a']['harp'](False)
        result = subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(),'-v','error','-f','f32le',
            '-ar',str(sr),'-ac','2','-i','pipe:0','-af',
            'rubberband=tempo=0.835164835:transients=crisp:channels=together',
            '-f','f32le','pipe:1'],input=x.astype('<f4').tobytes(),stdout=subprocess.PIPE,check=True)
        stretched = np.frombuffer(result.stdout,'<f4').reshape(-1,2)
        assert 21*sr<len(stretched)<22*sr
        sf.write(path,stretched,sr,subtype='FLOAT')
    return read('slow-harp')


def mix():
    if '--stems' in sys.argv or not (HERE/'bass_room.wav').exists():
        source['mix'](stems=HERE)
    for name in ('flute','marimba'):
        tracks = json.loads((WINDS/(name+'.json')).read_text(encoding='utf-8-sig'))['newTracks']
        active = [t for t in tracks if t['partId']!='999']
        assert len(active)==1 and active[0]['instrumentId']==name
        if name=='flute':
            assert active[0].get('soundId')=='119'
    high, low = read('Upper'),read('Peruvian')
    assert len(high)==len(low)==96*sr
    out = np.zeros((89*sr,2))

    def add(x, time, start=0, end=None, scale=1, attack=.004, release=.3):
        pos = idx(time)
        y = x[idx(start):idx(end) if end is not None else None][:len(out)-pos]
        duration = len(y)/sr
        assert duration>attack+release
        env = gain(y,[(0,0),(attack,1),(duration-release,1),(duration,0)])
        out[pos:pos+len(y)] += y*env*scale

    ripples, bass = read('ripples'),read('bass_room')
    harp = read('harp')
    # The end of the original performance rings into the descent.
    add(read('surface')+harp,0)
    add(bass,0,0,15.19,release=.36)
    add(ripples,15.11,19.07,23.58,attack=.11,release=.55)
    add(bass,15.11,19.07,23.58,.87,.17,.54)
    dive = phrase(read('Upper',OLD),3.96,5.3)
    add(voice(dive,-24,[(0,.06),(1,.27),(3.55,1)]),15.2)
    # Carry the piano across both ends of the submerged passage.
    add(read('keys'),15.45,19.16,47,.47,.5,2.4)
    slow = slow_harp()
    add(level(slow,-33.5)+level(room(slow),-35),20.2)
    depth = [(0,.98),(8,1),(11,.91),(16,.62),(18,.42)]
    add(voice(phrase(low,0,18.7),-24.1,depth),20.2)
    mallet = read('marimba',WINDS)[idx(25):idx(35)]
    sums = np.cumsum(np.pad(mallet,((18,0),(0,0))),axis=0)
    soft = (sums[18:]-sums[:-18])/18
    add(level(soft,-42)+level(room(soft),-40),22.16)

    # One uninterrupted string and flute performance across the ascent and
    # the first crest. A second pickup under the cadence prepares the return.
    strings = read('ensemble')
    flute = level(read('flute',WINDS),-31.5)
    arc = [(10,.42),(13.2,.78),(20,.9),(24,.78),(25.2,.35),
           (31,.37),(32.7,.42),(36,.54),(39.6,.51),(41,.3)]
    add(strings*gain(strings,arc),35.8,10.6,41.2,1,2.85,1.12)
    add(flute,37.3,12.1,41.35,.75,1.4,1.16)
    swell = phrase(ripples,55.05,12.54,.14)
    add(swell+level(room(swell),-36),37.85,scale=.92,attack=.82)
    add(bass,37.85,55.05,67.59,.78,.85,.19)
    rise = voice(phrase(low,22,8.52),-23.8,[(0,.46),(3,.27),(7,0)])
    add(rise,38.4)
    pickup = phrase(high,52.50,3.74,.15)
    add(voice(pickup,-23.6)+level(room(pickup),-34),46.58)

    # First crest: A16's alternative four-bar cadence, then the lower
    # register continues beneath the growing violin line.
    add(harp,50.4,scale=.78)
    add(voice(phrase(high,34,7.85),-22.6),50.4)
    add(voice(phrase(low,52.50,7.91),-21.6),57.9)
    add(bass,50.26,67.46,75.1,.71,.17,.44)
    # The low pickup enters before the high theme, across the previous D.
    add(strings,63.92,23.52,48,1.02,1.27,1.6)
    add(flute,64.1,23.7,48,1.02,1.45,1.7)
    add(ripples,63.96,65.96,90.6,1,1.25,.8)
    add(bass,64.35,66.35,90.6,.95,1.1,.76)
    add(voice(phrase(high,64,15.85),-21.2),65.6)
    # Let the last sustained D open onto a quiet descending two-bar reply.
    ending = voice(phrase(low,88,5.52),-26.4)
    add(ending,80.94,release=1.65)
    width = gain(out,[(0,.93),(15,.93),(20,.71),(34,.71),(48,.84),(65,.84),(80,.81),(89,.9)])
    result = out*width+out.mean(axis=1,keepdims=True)*(1-width)
    result[-sr:] *= np.linspace(1,0,sr)[:,None]
    return match(result,-20)


def export(x):
    print('peak',abs(x).max(),'corr',np.corrcoef(x.T)[0,1],flush=True)
    assert abs(x).max()<.97
    for ext in ('wav','mp3'):
        path = HERE/('A18.'+ext)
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
