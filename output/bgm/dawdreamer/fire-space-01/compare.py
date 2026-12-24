"""Six level-matched stereo perspectives on the first eight bars of Starfire 16."""
from pathlib import Path
import runpy
import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
source = runpy.run_path(str(ROOT/"fire-balance-01/compare.py"))
p, q, SR, N, read, db = (source[k] for k in ("p","q","SR","N","read","db"))
p.HERE = HERE
LABELS = ("A-original","B-cabin","C-clearing","D-depth","E-motion","F-clearing-depth")


def rms(x):
    return np.sqrt(np.mean(x*x))


def parts():
    v = source["v"]
    prev, recipe, start = v["prev"],v["recipe"],v["START"]
    prev["orchestral"].__globals__["HERE"] = ROOT/"fire-15"
    recipe["new_take"].__globals__["HERE"] = ROOT/"fire-13-arrange"
    targets = np.array(prev["LEVELS"]["clarinet"],float)
    targets[[0,2,4,6]] *= .96
    reed, cello = [np.zeros((N,2)) for _ in range(2)]
    reed[start:] = prev["orchestral"]("clarinet",targets)[:N-start]
    cello[start:] = recipe["new_take"]("cello")[:N-start]
    picks = v["banjo"]()[:N]
    attacks = [(i,at) for i,bar in enumerate(v["rhythm"]["M"]) for at,_,_,_ in bar]
    piano = recipe["extra_piano"]()[:N].astype(float)
    picks = source["soften"](picks,attacks,3.5,q.measure(picks)[0]-2)
    stems = [reed*db(1.5),picks,cello,piano]
    ref = read(ROOT/"fire-16/fire-16.flac")[:N].astype(float)
    rebuilt = sum(stems)
    gain = (ref*rebuilt).sum()/(rebuilt*rebuilt).sum()
    error = np.max(np.abs(ref-gain*rebuilt))
    print("Peak reconstruction error",error)
    assert error < 1e-5
    return ref, [x*gain for x in stems]


# Additional reflections only. Retain the printed ambience of the approved takes.
# Decay seconds, first reflection paths (ms), diffusion, HF cutoff, stereo spread.
ROOMS = {
    "cabin": (.64, [6,9,13,17,21,26,30,36,41,47], 1., 4100, .63),
    "clearing": (1.06, [18,34,48,67,91,118], .13, 5900, 1.08),
    "neutral": (.78, [9,14,19,23,31,42,51,63], .8, 6700, .86),
}


def filtered(x, low, high):
    # Pad both ends to keep filter transients away from the dry attack.
    n = len(x)+4096
    f = np.fft.rfftfreq(n,1/SR)
    response = f**2/(f**2+low**2)/np.sqrt(1+(f/high)**6)
    return np.fft.irfft(np.fft.rfft(x,n)*response,n)[:len(x)]


def unit(x):
    return x/np.linalg.norm(x)


def impulse(room, index, predelay):
    decay, paths, density, high, width = ROOMS[room]
    rng = np.random.default_rng(1600+index)
    t = np.arange(round(1.32*SR))/SR
    taps = np.zeros((len(t),2))
    for i,ms in enumerate(paths):
        angle = (-1)**(i+index)*rng.uniform(.3,.84)
        arrival = (ms+predelay+rng.uniform(-1,1))/1000
        strength = rng.choice([-1.,1.])*np.exp(-ms/(95 if room=="clearing" else 47))
        for side,sign in enumerate((-1,1)):
            pos = round((arrival-sign*angle*.00034)*SR)
            taps[pos,side] += strength*np.sqrt(1+sign*angle)
    dt = t-(predelay+paths[2])*.001
    env = np.clip(dt/.021,0,1)*np.exp(-6.908*dt/decay)
    tail = np.zeros_like(taps)
    for side in range(2):
        def diffuse(cutoff):
            noise = rng.normal(size=len(t))*(rng.random(len(t))<density)
            return unit(filtered(noise*env,165,cutoff))
        dark = diffuse(2200)
        bright = diffuse(high)*np.exp(-np.maximum(dt,0)*7)
        tail[:,side] = dark*.68+bright*.45
        taps[:,side] = filtered(taps[:,side],135,high)
    ir = unit(taps)*(.70 if room=="clearing" else .61) + unit(tail)*.8
    center = ir.mean(axis=1,keepdims=True)
    return center+width*(ir-center)


def space(stems, room, sends, delays, moving=False):
    out = np.zeros_like(stems[0])
    for i,(x,send,delay) in enumerate(zip(stems,sends,delays,strict=True)):
        ir = impulse(room,i,delay)
        nfft = 1 << (len(x)+len(ir)-2).bit_length()
        spectrum = np.fft.rfft(x.mean(axis=1),nfft)
        wet = np.column_stack([np.fft.irfft(spectrum*np.fft.rfft(h,nfft),nfft)[:N] for h in ir.T])
        wet *= rms(x)/rms(wet)
        if moving:
            # Broaden bars 5-6, return to the close pickup on bar 7.
            times = [0,1.4,2.6,3.3,4.6,5.8,6.7,8.3,9.2,10.5,11.9]
            curves = [[-19,-18,-13,-19,-16,-12,-7,-6,-19,-16,-10],
                      [-10,-9,-14,-10,-9,-10,-16,-14,-9,-9,-8],
                      [-13,-12,-10,-12,-10,-9,-7,-7,-12,-11,-9],
                      [-8,-8,-6,-8,-8,-6,-5,-5,-8,-7,-6]]
            u = np.arange(N)/SR
            send = np.interp(u,times,curves[i])[:,None]
            width = np.interp(u,[0,4.5,6.6,8.3,9.3,12],[.64,.78,1.24,1.24,.70,1.])[:,None]
            mono = wet.mean(axis=1,keepdims=True)
            wet = mono+width*(wet-mono)
        layer = x+wet*db(send)
        # Hold the level of each performance while changing direct/reflected ratio.
        out += layer*(rms(x)/rms(layer))
    return out


def main():
    ref, stems = parts()
    near_far = [-19,-8,-9,-5]
    delays = [21,5,8,0]
    versions = [
        ref,
        space(stems,"cabin",[-10]*4,[4]*4),
        space(stems,"clearing",[-10]*4,[4]*4),
        space(stems,"neutral",near_far,delays),
        space(stems,"neutral",[-10]*4,delays,True),
        space(stems,"clearing",near_far,delays),
    ]
    for x in versions:
        x[:960] *= np.linspace(0,1,960)[:,None]
        x[-7200:] *= np.linspace(1,0,7200)[:,None]
    stats = [q.measure(x) for x in versions]
    target = min(-21,min(loud-peak for loud,peak in stats)-2)
    for name,x,(loud,_) in zip(LABELS,versions,stats,strict=True):
        x *= db(target-loud)
        p.export(name,x)
    p.export("space-ABCDEF",np.concatenate(versions))
    decoded = read(HERE/"space-ABCDEF.mp3")
    assert decoded.shape == (72*SR,2)
    levels = []
    for label,x in zip(LABELS,np.split(decoded,6),strict=True):
        single = read(HERE/(label+".mp3"))
        assert single.shape == (N,2) and np.corrcoef(single.ravel(),x.ravel())[0,1]>.999
        levels.append(q.measure(x))
        mono = 20*np.log10(rms(x.mean(axis=1))/rms(x))
        print(label,levels[-1],"mono sum dB",round(float(mono),2))
        assert mono > -3 and rms(x[:480]) < .0001
    assert np.ptp(np.array(levels)[:,0]) < .25 and max(t for _,t in levels) < -1


if __name__=="__main__":
    main()
