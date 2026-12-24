"""Water A21, 103 seconds. Run after parts.py, takes.py and instruments.py."""
import json
import runpy
from pathlib import Path
import numpy as np
import soundfile as sf
from parts import HERE, sessions, verify

V18 = runpy.run_path(str(HERE.parent/'water-ocarina-18/render.py'))
sr, idx, gain, match, loud, room, reflection, phrase, read, level = (
    V18[k] for k in ('sr','idx','gain','match','loud','room','reflection','phrase','read','level'))


def local(name):
    return read(name,HERE)


def checked(name,uid,version):
    folder = HERE.parent/f'water-ocarina-{version}'
    report = json.loads((folder/(name+'.json')).read_text(encoding='utf-8-sig'))
    active = [t for t in report['newTracks'] if t['partId']!='999']
    assert [t.get('soundId') for t in active]==[str(uid)],active
    assert active[0]['type']=='muse_sampler_sound_pack'
    return read(name,folder)


def soften(x,hz):
    size = 1 << (len(x)+sr//2).bit_length()
    freq = np.fft.rfftfreq(size,1/sr)
    return np.fft.irfft(np.fft.rfft(x,size,axis=0)/(1+(freq/hz)**4)[:,None],
                        axis=0,n=size)[:len(x)]


def mix():
    for name,_,tracks in sessions():
        verify(name,tracks)
    hi,lo = local('Upper'),local('Peruvian')
    inner = checked('viola',93,19)
    flute = checked('flute',119,17)
    descant = checked('descant',91,19)
    cello = checked('cello',94,19)
    assert hi.shape==lo.shape==(114*sr,2)
    out = np.zeros((103*sr,2))
    # One clock for every instrument, with a separate balance for each depth.
    water = [(0,0),(14.7,0),(17,.16),(20,.68),(22.8,1),(37,1),
             (39,.95),(42,.72),(45,.37),(48,.1),(50.8,0)]

    def add(x,t,scale=1,attack=.004,release=.32):
        i = idx(t)
        y = x[:len(out)-i]
        end = len(y)/sr
        assert end>attack+release
        out[i:i+len(y)] += y*scale*gain(y,[(0,0),(attack,1),(end-release,1),(end,0)])

    def stage(x,t,db,*,cut=1800,near=-9,deep=-2,pan=0,shape=None,attack=.004):
        # Decay continues when the next player takes over. Attacks gradually
        # re-emerge above the late return over the whole eight-bar ascent.
        x = np.pad(x,((0,2*sr),(0,0)))
        direct = level(x,db)
        distance = gain(x,[(a-t,b) for a,b in water])
        if shape:
            direct *= gain(x,shape)
        dry = direct*np.array([1-pan,1+pan])
        wet = room(direct)
        if distance.max()>0:
            shade = soften(dry,cut)
            dry = dry*(1-distance)+shade*distance
            wet = wet*(1-distance)+soften(wet,cut*.82)*distance
        reverb = level(wet,db)
        presence = 1-distance*(.23 if deep<0 else .43)
        mix = dry*presence + reverb*10**((near+(deep-near)*distance)/20)
        add(mix,t,attack=attack)

    def sing(take,start,length,t,db,shape=None):
        take = phrase(take,start,length,.12)
        take = level(take,-22)
        take += level(reflection(take),-32)
        stage(take,t,db,cut=1290,near=-7.8,deep=-1.6,shape=shape)

    # Surface and four descending bars. Let the harp ring after it stops.
    add(read('surface')+read('harp'),0)
    add(read('bass_room')[:idx(15.19)],0,release=.37)
    sing(hi,0,8.1,15.2,-23.5,[(0,.91),(2,1.02),(6,.89)])
    stage(local('dive_keys'),15.2,-31.2,cut=1650,near=-8,deep=-2.5,pan=.08)

    # Sixteen seconds submerged. The cello and bass flute share the back row.
    bed = local('depth') + .64*local('breath')[:len(local('depth'))]
    # Restrict the extra distant return to the pitched bass and low mids.
    cloud = room(soften(bed,215)-soften(bed,54))
    add(level(cloud,-30.5)*gain(cloud,[(0,.14),(3,.54),(6,1.08),(7.9,1.2),
                                     (9,.67),(13,.52),(16,.26),(18,0)]),22.8)
    stage(local('depth'),22.8,-32,cut=890,near=-6,deep=1.1,pan=.09)
    stage(local('breath'),22.8,-34,cut=1120,near=-6,deep=1.4,pan=-.12)
    stage(local('water_keys'),22.8,-31.5,cut=1450,deep=-3.8,pan=.06,
          shape=[(0,1.02),(6,1),(8,.83),(13,.86),(15.7,1.13)])
    stage(local('marimba'),22.8,-30.5,cut=3100,deep=-6,pan=-.16,
          shape=[(0,.98),(6,1),(9,1.08),(13,1.08),(15,.87)])
    sing(lo,11,7.99,22.8,-23.7,[(0,.96),(4,1.06),(7,.97),(8,.75)])
    stage(local('harp_lead'),30.8,-23.5,cut=2850,deep=-4.4,pan=.10,
          shape=[(0,1.02),(4,.95),(7,1.06),(7.9,.88)])

    # The same return gradually clears for the piano, strings and both registers.
    stage(local('rise_keys'),38.8,-29.7,cut=1580,near=-10,deep=-2.6,pan=.05)
    stage(local('ascent'),38.8,-26.4,cut=1560,near=-12,deep=-1.5,
          shape=[(0,1.75),(4,1.57),(5.5,1.32),(6,.75),(8,.98),(10,1.03),(12,.85)])
    sing(lo,34,6.24,38.8,-23.8)
    sing(hi,51,6.0,44.8,-23.4,[(0,.82),(2,1),(4,1.03),(5.95,.83)])
    # A full four bars with only the call and two sustained string parts.
    stage(local('air'),50.8,-27,near=-10,shape=[(0,.91),(4,1.07),(7.8,.83)])
    sing(hi,63,7.97,50.8,-23.1)

    # The violins carry the complete theme without ocarina or harp.
    stage(local('solo'),58.8,-23.7,near=-9,pan=-.085,attack=.26,
          shape=[(0,.48),(.75,.68),(2,1.01),(5,1.17),(7.5,.98),(8.9,.74),(9.36,.44),(9.94,.48),(10.9,.72),
                 (11.21,.64),(12,.67),(13,1.05),(14.8,1.12)])
    stage(local('first_keys'),58.8,-28.3,near=-11,pan=.09)
    stage(phrase(inner,25.18,13.04,.28),58.78,-31.1,near=-12,pan=.14)
    stage(phrase(flute,25.18,15.2,.23),58.78,-31.7,near=-9,pan=.15,
          shape=[(0,.61),(5,.79),(8,1.21),(13,.96)])

    # The suspended A in the piano is joined by the orchestral pickup.
    strings = read('ensemble')
    resolve = strings[idx(23.42):]
    add(resolve*gain(resolve,[(0,1.02),(16.7,1.02),(17.25,1.72),(20,1.9)]),
        72.22,attack=.84,release=1.26)
    add(read('bass_room')[idx(66.4):],72.8,.90,attack=1.1,release=.88)
    stage(local('tutti_keys'),74.0,-28,near=-10,pan=.07)
    sing(hi,82,15.7,74.0,-21.4,[(0,.98),(5,.9),(7.5,1.05),(10,.97),(14,1.08)])
    stage(descant,74.0,-29.3,near=-12,pan=.12,
          shape=[(0,.52),(5,.71),(8,.95),(11,1.11),(14,1)])
    add(level(cello[idx(26.16):],-30.3),73.96,release=1.4)
    tail = phrase(strings,38.2,9.8,.45)
    add(level(room(tail),-32.7),87.0,release=1.3)
    stage(local('landing_keys'),89.2,-30.1,near=-7.5,pan=.05,
          shape=[(0,1.13),(2,.98),(4.5,.7)])
    # Answer the resolving chord with the quiet end of the descent.
    sing(lo,105,5.63,93.8,-26.1)
    add(read('ripples')[idx(82.78):],93.78,1.02,attack=.022,release=.84)
    low = out[idx(22):idx(41)]
    warm = soften(low,145)-soften(low,50)
    low += warm*gain(low,[(0,0),(2,.28),(5,1.03),(7.7,1.52),(9.3,1.15),(12,.48),(16,.23),(19,0)])
    width = gain(out,[(0,.93),(15,.93),(23,.71),(38,.71),(50.8,.88),(74.0,.82),(93.0,.81),(103,.88)])
    out = out*width+out.mean(axis=1,keepdims=True)*(1-width)
    out[-sr:] *= np.linspace(1,0,sr)[:,None]
    out *= gain(out,[(0,1),(19,1),(22.8,1.065),(38.8,1.065),(44,1)])
    return match(out,-20)


def export(x):
    print('peak',abs(x).max(),'corr',np.corrcoef(x.T)[0,1],flush=True)
    assert abs(x).max()<.97
    for ext in ('wav','mp3'):
        path = HERE/('A21.'+ext)
        sf.write(path,x,sr,subtype='PCM_24' if ext=='wav' else None)
        y,rate = sf.read(path)
        assert rate==sr and y.shape==(sr*103,2) and np.isfinite(y).all()
        stats = loud(y),abs(y).max(),np.corrcoef(y.T)[0,1]
        print(ext,stats,flush=True)
        assert abs(stats[0]+20)<.2 and stats[1]<.98 and stats[2]>.5
        assert min(y[i*sr:(i+1)*sr].std() for i in range(99))>.0006
        assert abs(y[-100:]).max()<.001


if __name__=='__main__':
    export(mix())
