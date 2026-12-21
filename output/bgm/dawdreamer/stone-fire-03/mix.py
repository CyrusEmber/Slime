"""Stone and fire quartets. Keep the opening unaccompanied."""
import sys
import numpy as np
from orchestra import HERE, PARTS, bars, score

sys.path.insert(0,str(HERE.parent/'stone-fire-02'))
import duet

first, SR = duet.first, duet.SR
sf, keys, rms = first.sf, first.keys, first.trio.rms
VOICES = {'stone': ('marimba','horn'), 'fire': ('clarinet','cello')}


def plucks(kind):
    stone = kind == 'stone'
    omit = {1,2,3,35} if stone else {1,2,5,31}
    for event in duet.part(kind):
        if event[0] not in omit:
            yield event
    if stone:
        yield 3,0,41,61,.54
        yield 3,3,48,42,.22
        yield 35,0,41,54,.71
    else:
        yield 5,0,50,50,.22
        yield 5,4,53,42,.14
        yield 31,0,53,51,.18
        yield 31,3,60,45,.12


def voice(label, target, pan, anchors):
    x, rate = sf.read(HERE/(label+'-lead.wav'),dtype='float32',always_2d=True)
    assert 120*rate <= len(x) <= 124*rate
    y = np.zeros((first.N,2),np.float32)
    start = round(first.START*SR)
    center = x[:,np.argmax(np.mean(x*x,axis=0))]
    for i in range(2):
        y[start:,i] = np.interp(np.arange(first.N-start)*rate/SR,
                                np.arange(len(x)),.35*x[:,i]+.65*center)
    # Ride the active half-second windows without raising room tails in the rests.
    levels = np.sqrt(np.mean(y.reshape(-1,SR//2,2)**2,axis=(1,2)))
    active = np.zeros(len(levels),bool)
    for i,t,key,n,*_ in score.elements.tokens(bars(PARTS[label][-1])):
        if key != 'r':
            active[i*3+t//2:i*3+(t+n+1)//2] = True
    reference = np.median(levels[active])
    assert reference > .0001
    smooth = np.convolve(levels,[.17,.66,.17],'same')
    gain = np.clip((reference/np.maximum(smooth,.0001))**.58,.38,1.85)
    y *= np.interp(np.arange(len(y)),(np.arange(len(gain))+.5)*SR/2,gain)[:,None]
    y *= target/np.sqrt(np.mean((levels[active]*gain[active])**2))
    y *= np.interp(np.arange(len(y)),[(b-1)*1.5*SR for b,_ in anchors],
                   [g for _,g in anchors])[:,None]
    if label in ('marimba','clarinet'):
        dry = y[start:start+3*SR]
        # The detached D and the C after the leap were soft in these samples.
        d,c = (1.8,1.78) if label=='marimba' else (3.85,2.62)
        dry *= np.interp(np.arange(3*SR)/SR,[0,.18,.235,.7,.76,1.17,1.24],
                         [d,d,1,1,c,c,1])[:,None]
        scale = .065/rms(dry)
        dry *= scale
        y[start+3*SR:start+4*SR] *= np.linspace(scale,1,SR)[:,None]
    y *= [1-pan,1+pan]
    return y


def mix(kind):
    lead, pluck, pan = duet.stems(kind,plucks(kind))
    # Silence the old violin pickup and its release before the first new answer.
    lead[:3*SR] = 0
    lead[3*SR:4*SR] *= np.linspace(0,1,SR)[:,None]
    if kind == 'stone':
        reply = voice('marimba',.036,.17,[(1,1),(9,.84),(23,.88),(25,1.6),(36,1.46),
                    (41,.95),(48,.94),(51,.73),(58,.86),(66,1.1),(69,1.2),(75,.93),(80,.7)])
        low = voice('horn',.041,-.18,[(1,.79),(20,.88),(30,.76),(41,.82),
                    (48,.92),(51,1.14),(58,1.07),(66,.85),(80,.69)])
    else:
        reply = voice('clarinet',.042,-.16,[(1,1),(5,1.29),(10,.87),(20,.92),(25,.97),
                    (27,1.65),(31,1.74),(33,.85),(48,.87),(51,.79),(59,.96),(67,1.2),(76,.81)])
        low = voice('cello',.046,.18,[(1,.86),(9,1),(21,.91),(26,.79),(36,.9),(46,1.1),
                    (51,1.09),(60,1),(70,.89),(80,.7)])
    pluck *= [1-pan,1+pan]
    pluck *= np.interp(np.arange(len(pluck))/SR,[60,72,75,87,91],[1,.9,.83,.83,1])[:,None]
    bed = first.room(pluck)
    out = np.tanh((lead+bed+reply+low)*1.35)
    out *= np.interp(np.arange(len(out))/SR,[61,70,73.5,75,76],[1,.88,.82,1,1])[:,None]
    out[-3*SR:] *= np.linspace(1,0,3*SR)[:,None]**1.4
    out *= min(.092/rms(out),.87/abs(out).max())
    assert np.isfinite(out).all()
    print(kind, 'dB: lead / pluck /', *VOICES[kind], '/ mix')
    for a,b in [(0,3),(3,12),(12,36),(36,48),(48,60),(60,72),(72,75),(75,87),(87,99),(99,111),(111,122)]:
        print(a,b,[round(float(20*np.log10(rms(x[a*SR:b*SR])+1e-8)),1)
                   for x in (lead,bed,reply,low,out)])
    keys.export(kind+'.mp3',[out],.10)
    keys.export(kind+'.ogg',[out],.21)
    return out


if __name__ == '__main__':
    keys.HERE = HERE
    takes = [mix(k) for k in VOICES]
    keys.export('stone-fire.mp3',takes,.10)
    clips = []
    for take in takes:
        clip = take[66*SR:96*SR].copy()
        clip[:SR] *= np.linspace(0,1,SR)[:,None]
        clip[-2*SR:] *= np.linspace(1,0,2*SR)[:,None]
        clips.append(clip)
    keys.export('arrivals.mp3',clips,.10)
    excerpts = []
    for take in takes:
        intro = take[:6*SR].copy()
        intro[-SR:] *= np.linspace(1,0,SR)[:,None]
        theme = take[72*SR:90*SR].copy()
        theme[:SR] *= np.linspace(0,1,SR)[:,None]
        theme[-2*SR:] *= np.linspace(1,0,2*SR)[:,None]
        excerpts.extend([intro,theme])
    keys.export('six-and-full.mp3',excerpts,.10)
