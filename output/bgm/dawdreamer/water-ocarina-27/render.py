"""Water A27, 109 seconds. Run after parts.py, takes.py and instruments.py."""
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
    descant = checked('descant',91,19)
    cello = checked('cello',94,19)
    assert hi.shape==lo.shape==(125*sr,2)
    out = np.zeros((109*sr,2))
    # One clock for every instrument, with a separate balance for each depth.
    water = [(0,0),(14.7,0),(17,.16),(20,.68),(22.8,1),(37,1),
             (39,.94),(41,.63),(43,.32),(45,.09),(46.8,0)]

    def add(x,t,scale=1,attack=.004,release=.32):
        i = idx(t)
        y = x[:len(out)-i]
        end = len(y)/sr
        assert end>attack+release
        out[i:i+len(y)] += y*scale*gain(y,[(0,0),(attack,1),(end-release,1),(end,0)])

    def stage(x,t,db,*,cut=1800,near=-9,deep=-2,pan=0,shape=None,attack=.004):
        # Decay continues when the next player takes over. Attacks gradually
        # re-emerge above the late return over the whole four-bar ascent.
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
        mix = dry*presence + reverb*10**((near+(deep-near-3.6)*distance)/20)
        add(mix,t,attack=attack)

    def sing(take,start,length,t,db,shape=None):
        take = phrase(take,start,length,.12)
        take = level(take,-22)
        if t in (38.8,46.8):
            take += level(reflection(take),-38)
            stage(take,t,db,cut=3900,near=-13,deep=-6,shape=shape)
            return
        take += level(reflection(take),-32)
        stage(take,t,db,cut=1290,near=-7.8,deep=-1.6,shape=shape)

    # Surface and four descending bars. Let the harp ring after it stops.
    add(read('surface')+read('harp'),0)
    add(read('bass_room')[:idx(15.19)],0,release=.37)
    sing(hi,0,8.1,15.2,-23.5,[(0,.91),(2,1.02),(6,.89)])
    stage(local('dive_keys'),15.2,-31.2,cut=1650,near=-8,deep=-2.5,pan=.08)

    # Sixteen seconds submerged. The cello and bass flute share the back row.
    stage(local('undertow'),22.8,-26.9,cut=650,near=-9,deep=-3.7,
          shape=[(0,.82),(2,1.08),(5,1.1),(7,1.18),(8,1),(11,1.07),(15,.97)],attack=.22)
    stage(local('depth'),22.8,-32,cut=890,near=-6,deep=1.1,pan=.09)
    stage(local('breath'),22.8,-34,cut=1120,near=-6,deep=1.4,pan=-.12)
    stage(local('water_keys'),22.8,-31.5,cut=1450,deep=-3.8,pan=.06,
          shape=[(0,1.02),(6,1),(8,.83),(13,.86),(15.7,1.13)])
    stage(local('marimba'),22.8,-27.2,cut=4600,deep=-9,pan=-.19,
          shape=[(0,.98),(6,1),(9,1.08),(13,1.08),(15,.87)])
    sing(lo,11,16,22.8,-23.4,[(0,.98),(4,1.06),(7,.97),(8,.93),(12,1),(15.88,.79)])
    stage(local('harp_lead'),30.8,-29.8,cut=2850,deep=-4.4,pan=.10,
          shape=[(0,1.02),(4,.95),(7,1.06),(7.9,.88)])

    # The same return gradually clears for the piano, strings and both registers.
    stage(local('rise_keys'),38.8,-29.7,cut=1580,near=-10,deep=-2.6,pan=.05)
    stage(local('ascent'),38.8,-27.5,cut=1560,near=-12,deep=-1.5,
          shape=[(0,.48),(1.8,.85),(4,1),(6,.90),(8,.78)],attack=.16)
    sing(hi,53,8,38.8,-22.6,[(0,.94),(2,1.01),(4,1.02),(6.8,.93),(7.94,.65)])
    # A full four bars with a low string swell under the call.
    stage(local('crossing'),42.8,-33.4,near=-10,cut=800,deep=-4,attack=.36,
          shape=[(0,.18),(1.9,.48),(3.6,.7),(4.3,.76),(5.35,1),(6.4,.74),(8,.13)])
    stage(local('after_air'),46.8,-33.7,near=-6.5,pan=.13,
          shape=[(0,.3),(.85,.56),(2,.94),(4,1),(6,.84),(7.95,.43)])
    stage(local('air'),46.8,-27,near=-10,shape=[(0,.91),(4,1.07),(7.8,.83)])
    stage(local('swell'),46.8,-30.4,near=-10,attack=.42,
          shape=[(0,.09),(1.8,.43),(3.9,.98),(5.1,1.13),(6.1,.81),(7.8,.16),(8.6,0)])
    sing(hi,63,7.97,46.8,-22.4,[(0,1.14),(1.7,1.02),(5,1),(7.9,.87)])

    # A sparse answer in the upper register leaves room for the full theme.
    sing(hi,98,15.12,54.8,-24.1,[(0,.91),(3,.93),(6,.98),(9,1.04),(12,1.12),(14.8,.92)])
    stage(local('veil'),54.8,-26.6,near=-11,pan=-.12,
          shape=[(0,.87),(3,.93),(7,.92),(11,1),(13.4,1.03),(15,.72)])
    stage(local('underlay'),54.8,-31.6,near=-11,attack=.18,
          shape=[(0,.66),(3,.95),(7,1.06),(10,.95),(13,.76),(15,.64)])
    stage(local('flow'),54.8,-27.8,near=-6.6,pan=-.17,
          shape=[(0,.97),(7,.96),(14,1.05),(16,.9),(27,1.03),(34,1.19),(38.3,1.01),(40,.23)])
    stage(local('chords'),54.8,-35.5,near=-10,pan=.09)

    # The suspended A in the piano is joined by the orchestral pickup.
    strings = read('ensemble')
    resolve = strings[idx(23.42):]
    add(resolve*gain(resolve,[(0,1.02),(10,1),(15,.67),(17,.42),(18.6,0)]),
        68.22,attack=.84,release=1.26)
    add(read('bass_room')[idx(66.4):idx(83.8)],68.8,.90,attack=1.1,release=.88)
    stage(local('tutti'),70,-23.7,near=-11,pan=-.085,
          shape=[(0,1.04),(4,1.07),(7,1.12),(10,1.2),(11.1,.86),(13,.92),(14.3,.73),(15.3,.74)])
    stage(local('foundation'),70,-26.1,near=-12,attack=.21,
          shape=[(0,.76),(3,1),(8,1.12),(13,1),(15,.81)])
    sing(hi,82,15.21,70.0,-22.1,[(0,.98),(5,.9),(7.5,1.05),(10,.97),(14,1.08)])
    sing(hi,115,7.82,85.2,-22.5,[(0,.89),(1.8,1),(4.1,1.03),(5.8,1),(7.7,.74)])
    stage(descant,70.0,-31.5,near=-12,pan=.12,
          shape=[(0,.52),(5,.71),(8,.95),(11,1.11),(14,1)])
    add(level(cello[idx(26.16):idx(42.1)],-28.4),69.96,release=1.4)
    # Four rising bars, then staggered releases over a shared long decay.
    def recede(x,t,db,curve,pan,low=False):
        x = level(np.pad(x,((0,3*sr),(0,0))),db)
        x *= gain(x,curve)
        if low:
            x = .68*x+.32*x.mean(axis=1,keepdims=True)
        x *= np.array([1-pan,1+pan])
        far = gain(x,[(93-t,0),(99-t,.17 if low else .33),(105-t,1)])
        late = level(room(x),db-10.5)
        mix = (1-far)*x+far*.65*soften(x,1400)+late*(.63+.56*far)
        add(mix,t,attack=.08,release=2.3)
    recede(local('crest'),77.5,-22.6,[(0,.5),(3,.66),(4,.58),(6,.62),
           (7.6,1.12),(9.6,1.18),(11.6,1.09),(13,1.18),(15,1.06),(16,1.12),
           (18,1.08),(20.36,.66),(21.45,.91),(22.3,.9),(25,.58),(27,.38)],-.06)
    recede(local('low_arc'),77.5,-25.1,[(0,.56),(4,.68),(7,1.03),(9,1.28),
           (11,1.08),(14,1.16),(16,1.25),(18,1.27),(20.4,1.03),(21.6,1.51),(24,1.34),(27,.86)],.055,True)
    recede(local('landing_keys'),85.2,-29.6,[(0,.9),(8,.94),(13,.98),(17,.94),(20,.78)],.09)
    recede(local('last_harp'),93,-31,[(0,.89),(2,.95),(4.9,.65),(6.3,.79),(9,.59),(12,.28),(15,0)],-.17)
    width = gain(out,[(0,.93),(15,.93),(23,.71),(38,.71),(45.9,.73),(46.7,.64),(47.03,.99),(52,.92),(69.5,.77),(70.3,.76),(83,.76),(85,.70),(90,.69),(105,.69),(109,.72)])
    out = out*width+out.mean(axis=1,keepdims=True)*(1-width)
    out[-sr:] *= np.linspace(1,0,sr)[:,None]
    out *= gain(out,[(0,1),(19,1),(22.8,1.065),(38.8,1.065),(44,1),(46.4,.88),(46.73,.83),(47.14,1.02),(49,1),(67.6,1),(69.82,1.11),(70.08,1.045),(71.4,1.1),(77,1.1),(78,1),(83,1.02),(85.2,1.17),(90,1.23),(92,1.25),(93.8,1.60),(97,1.66),(99,1.58),(102,1.4),(105,1.15)])
    return match(out,-20)


def export(x):
    print('peak',abs(x).max(),'corr',np.corrcoef(x.T)[0,1],flush=True)
    assert abs(x).max()<.97
    for ext in ('wav','mp3'):
        path = HERE/('A27.'+ext)
        sf.write(path,x,sr,subtype='PCM_24' if ext=='wav' else None)
        y,rate = sf.read(path)
        assert rate==sr and y.shape==(sr*109,2) and np.isfinite(y).all()
        stats = loud(y),abs(y).max(),np.corrcoef(y.T)[0,1]
        print(ext,stats,flush=True)
        assert abs(stats[0]+20)<.2 and stats[1]<.98 and stats[2]>.5
        assert min(y[i*sr:(i+1)*sr].std() for i in range(104))>.0006
        assert abs(y[-100:]).max()<.001


if __name__=='__main__':
    export(mix())
