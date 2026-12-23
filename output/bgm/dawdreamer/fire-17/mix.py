"""Starfire 17 listening master. Reuse the complete performances from 16."""
import json
import runpy
from pathlib import Path
import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
old = runpy.run_path(str(ROOT/"fire-16/mix.py"))
v = old["v"]
SR, N, p, q, read, db, START = [v[k] for k in ("SR","N","p","q","read","db","START")]
rms = q.rms

def filtered(x, low, high):
    # Pad both ends to keep filter transients away from the dry attack.
    n = len(x)+4096
    f = np.fft.rfftfreq(n,1/SR)
    response = f**2/(f**2+low**2)/np.sqrt(1+(f/high)**6)
    return np.fft.irfft(np.fft.rfft(x,n)*response,n)[:len(x)]


def unit(x):
    return x/np.linalg.norm(x)


def impulse(index, predelay):
    decay, paths, density, high, width = 1.06, [18,34,48,67,91,118], .13, 5900, 1.08
    rng = np.random.default_rng(1600+index)
    t = np.arange(round(1.32*SR))/SR
    taps = np.zeros((len(t),2))
    for i,ms in enumerate(paths):
        angle = (-1)**(i+index)*rng.uniform(.3,.84)
        arrival = (ms+predelay+rng.uniform(-1,1))/1000
        strength = rng.choice([-1.,1.])*np.exp(-ms/95)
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
    ir = unit(taps)*.70 + unit(tail)*.8
    center = ir.mean(axis=1,keepdims=True)
    return center+width*(ir-center)


def sample(t):
    return round(t*SR)

def recover():
    # Rebuild the approved master in parallel with the natural Ganjo line.
    raw = []
    def capture(x,events):
        raw.append(x.copy())
        return v["shaped"](x,events)
    bed,processed = v["banjo_and_bed"](capture)
    rawline = processed.copy()
    assert [len(x)//SR for x in raw]==[12,12,36,24,12]
    for start,x in zip((0,12,48,84,108),raw,strict=True):
        rawline[sample(start):sample(start)+len(x)] = x
    del raw
    natural = rawline * db(-2)
    ramp = np.sin(np.linspace(0,np.pi/2,sample(.085)))**2
    for start,stop,gain in old["OPEN"]:
        s = slice(sample(start),sample(stop))
        w = np.ones(len(processed[s]))
        w[:len(ramp)],w[-len(ramp):] = ramp,ramp[::-1]
        for track in (processed,natural):
            track[s] += (rawline[s]*db(gain)-track[s])*w[:,None]
    del rawline
    m,prev = v["m"],v["prev"]
    m["new_take"].__globals__["HERE"] = ROOT/"fire-13-arrange"
    stems = {"banjo":processed.astype("f")}
    for name,values in prev["LEVELS"].items():
        lead = name in ("clarinet","violin")
        prev["orchestral"].__globals__["HERE"] = ROOT/("fire-15" if lead else "fire-14")
        targets = np.array(values,float)
        if lead:
            other = "violin" if name=="clarinet" else "clarinet"
            for i in v["mid"].SWAP:
                targets[i-1] = prev["LEVELS"][other][i-1]
        if name=="clarinet":
            targets[[0,2,4,6]] *= .96
            targets[[18,19,30]] = 0
            targets[72:] = [27,24,23,20,15,14,13,0]
        x = m["new_take"](name) if name=="cello" else prev["orchestral"](name,targets)
        if lead:
            v["overlay"](x,"fire-15-middle","E-"+name,name,30,targets[30:56],
                         [46.64,46.94,83.84,83.99],[0,1,1,0])
        if name.startswith("violin"):
            x *= m["contour"](len(x),[(106.45,1),(107.35,.90),(108,.68),(109.5,1)])
        if name=="clarinet":
            v["overlay"](x,"fire-14-landing","landing",name,68,targets[68:],
                         [107.8,107.98],[0,1])
            x *= m["contour"](len(x),[(106.5,1),(107.75,.93),(108.45,.84),(110.8,1)])
            x *= db(1.5)
        aligned = np.zeros((N,2),"f")
        aligned[START:] = x[:N-START]
        stems[name] = aligned
    ref = read(ROOT/"fire-16/fire-16.flac")
    test = bed.astype(float)+sum(stems.values())
    test[-SR:] *= np.linspace(1,0,SR)[:,None]
    error = np.max(abs(test*db(4.89)-ref))
    print("16 reconstruction peak error",error)
    assert error<1e-5
    return ref,bed.astype("f"),stems,natural.astype("f")

def reflect(x,h):
    # Continuous overlap-add. No resets at bar or phrase boundaries.
    block = 262144
    size = 1 << (block+len(h)-2).bit_length()
    kernel = np.fft.rfft(h,size,axis=0)
    wet = np.zeros_like(x)
    for start in range(0,len(x),block):
        a = x[start:start+block].mean(axis=1)
        if not a.any():
            continue
        y = np.fft.irfft(np.fft.rfft(a,size)[:,None]*kernel,size,axis=0)
        n = min(len(x)-start,len(a)+len(h)-1)
        wet[start:start+n] += y[:n]
    return wet

def ring_return():
    # Tap the isolated jingles upstream of the rhythm gate. The original
    # drum / jingle mix in the bed remains untouched.
    pp = q.percussion.__globals__["p"]
    room = pp.room
    dry = []
    def capture(x):
        dry.append(x.copy())
        return room(x)
    pp.room = capture
    try:
        beat = q.percussion()
    finally:
        pp.room = room
    a = dry[0]
    mono = (1.12*a[:,1]-.88*a[:,0])/.70
    rings = mono[:,None]*[.77,1.23]
    drum = a-rings
    assert np.max(abs(drum[:,0]*.88-drum[:,1]*1.12))<1e-9
    phase = (np.arange(len(beat))/SR-.16)%.75
    beat *= np.interp(phase,[0,.17,.29,.68,.735,.75],[1,1,0,0,1,1])[:,None]
    rings *= .0054/q.rms(beat)
    ir = impulse(4,3)
    ir *= np.interp(np.arange(len(ir))/SR,[0,.092,.146],[1,1,0])[:,None]
    wet = reflect(rings,ir)
    wet *= db(-14)*rms(rings)/rms(wet)
    out = np.zeros((N,2),"f")
    for pos,gain in [(72,.88),(84,.77),(96,1)]:
        part = wet*gain
        if pos==72:
            part[sample(11.15):] = 0
        if pos==96:
            part *= v["m"]["contour"](len(part),[(8.8,1),(9.65,.78),(10.49,.5),(11.14,0)],START)
        out[sample(pos):sample(pos)+len(part)] += part
    print("Jingle reflections peak dBFS pre-master",20*np.log10(np.max(abs(out))))
    assert not out[:72*SR].any() and not out[108*SR:].any()
    return out

def pan(x,seat):
    levels = np.sqrt(np.mean(x*x,axis=0,dtype=float))
    gain = np.array([1.,db(seat)])/levels
    gain *= np.linalg.norm(levels)/np.linalg.norm(levels*gain)
    return x*gain.astype("f")

def space(x,name):
    idx,delay,send,seat = {
        "banjo": (1,1,-.5,8), "clarinet": (0,12,-1,-3),
        "violin": (3,8,-3,3), "violin2": (3,8,-3,-3),
        "cello": (2,8,-7,0), "cello2": (2,8,-7,0),
    }[name]
    wet = reflect(x,impulse(idx,delay))
    wet *= db(send)*rms(x)/rms(wet)
    # Leave the quiet beat at the relay and the breath in the coda open.
    # Ride only the return; leave the attacks and original ambience alone.
    for a,b,c,d,trim in [(61.86,62.015,62.22,62.47,-5.0),
                         (115.10,115.26,115.46,115.66,-3.5)]:
        region = slice(sample(a),sample(d))
        env = np.interp(np.arange(region.start,region.stop)/SR,[a,b,c,d],[0,1,1,0])
        wet[region] *= db(trim*(.5-.5*np.cos(np.pi*env)))[:,None]
    if name=="banjo":
        return pan(x,seat)+wet
    y = x+wet
    if name.startswith("violin"):
        center = y.mean(axis=1,keepdims=True)
        y = center+.85*(y-center)
    return pan(y,seat)

def energy(x):
    # K-weighted energy in eighth notes at 48 kHz, for contour checks only.
    assert SR==48000
    filt = ("biquad=b0=1.53512486:b1=-2.69169619:b2=1.19839281:a0=1:a1=-1.69065929:a2=.73248077,"
            "biquad=b0=1:b1=-2:b2=1:a0=1:a1=-1.99004745:a2=.99007225")
    data = p.ffmpeg("-f","f32le","-ar","48000","-ac","2","-i","-","-af",filt,
                    "-f","f32le","-",data=x.astype("<f4").tobytes())
    samples = np.frombuffer(data,"<f4").reshape(-1,SR//4,2)
    return np.sum((samples**2).mean(axis=1,dtype=float),axis=1)

def rel(a,b):
    return 10*np.log10((a+1e-12)/(b+1e-12))

def grouped(x,n):
    return x.reshape(-1,n).mean(axis=1)

def curve(t,d):
    # Smooth gain changes over phrases, with no attack compressor.
    knots = np.array(t)*SR
    return (10**(np.interp(np.arange(N),knots,d)/20)).astype("f")[:,None]

def phrasing(a,b,name):
    # Follow deviations from the 16 performance, not a fixed loudness.
    # Ignore rests/reverb tails, preserve Ganjo transients, and interpolate
    # smoothly over beats. Don't retrigger a gain envelope on note attacks.
    old,new = grouped(a,24),grouped(b,24)
    active = old>old.max()*.014
    t = np.arange(3,120,6)[active]
    times = np.arange(.125,120,.25)
    broad = np.interp(times,t,np.clip(rel(old,new)[active]*.65,-1.3,1.3))
    residual = rel(a,b)-broad
    weight = np.clip((a/np.percentile(a[a>a.max()*.01],90)-.05)*3,0,1)
    beats = np.clip(residual*.55,-1.15,1.15)*weight
    if name=="banjo":
        beats[:] = 0
    # Quarter-second sampling with a symmetric three-point smoothing kernel.
    fine = np.convolve(beats,[.2,.6,.2],"same")
    gain = np.clip(broad+fine,-1.7,1.7)
    print(name,"fader min/max dB",np.round([gain.min(),gain.max()],2))
    return curve(times,gain)

def blend():
    ref,bed,stems,natural = recover()
    out = bed+ring_return()
    for name,x in stems.items():
        y = space(natural if name=="banjo" else x,name)
        a,b = energy(x),energy(y)
        # Fit the new room return to the original performance's average
        # strength, then correct broad imbalances without leveling the notes.
        y *= db(rel(a.sum(),b.sum()))
        b *= a.sum()/b.sum()
        y *= phrasing(a,b,name)
        out += y
    out[-SR:] *= np.linspace(1,0,SR)[:,None]
    return ref,out

def main():
    ref,out = blend()
    before,after = energy(ref),energy(out)
    after *= before.sum()/after.sum()
    # Very small broad moves at the section joins. No master compression.
    bars = rel(grouped(before,6),grouped(after,6))
    adjust = np.clip(bars*.45,-.62,.62)
    adjust[-1] = 0
    out *= curve(np.arange(.75,120,1.5),adjust)
    loud,peak = q.measure(out)
    out *= db(min(-19.5-loud,-1.8-peak))
    assert np.isfinite(out).all() and np.max(abs(out))<.94
    after = energy(out)
    delta = rel(grouped(after,12),grouped(before,12))
    bar_delta = rel(grouped(after,6),grouped(before,6))
    note_delta = rel(after,before)
    active = before>before.max()*.025
    print("3 s drift dB",delta.round(2))
    print("bar deviations",bar_delta.round(2))
    print("active eighth note deviation",np.percentile(note_delta[active],[0,5,50,95,100]))
    print("largest deviations",[(i/4,round(float(note_delta[i]),2)) for i in np.argsort(-abs(note_delta)*active)[:10]])
    assert np.max(abs(delta))<1.25
    summary = {"duration":120,"bar_delta_db":bar_delta.round(3).tolist()}
    for ext,options in [("flac",["-c:a","flac","-sample_fmt","s32"]),
                        ("mp3",["-c:a","libmp3lame","-b:a","256k"])]:
        path = HERE/("fire-17."+ext)
        p.ffmpeg("-y","-f","f32le","-ar",str(SR),"-ac","2","-i","-",*options,
                 str(path),data=out.astype("<f4").tobytes())
        x = read(path)
        assert x.shape==(N,2) and np.isfinite(x).all()
        stats = q.measure(x)
        mono = 20*np.log10(rms(x.mean(axis=1))/rms(x))
        corr = float(np.corrcoef(x.ravel(),out.ravel())[0,1])
        print(ext,stats,"mono loss",mono,"correlation",corr,"tail",x[-SR//4:].std())
        assert stats[1]<-1 and abs(stats[0]+19.5)<.3 and mono>-3
        assert x[-SR//4:].std()<.001 and corr>.999
        if ext=="flac":
            assert abs(x-out).max()<1e-6
        for sec in range(12,120,12):
            transition = x[sec*SR-SR//5:sec*SR+SR//5]
            assert transition.std()>.001 and np.max(abs(np.diff(transition,axis=0)))<.2
        summary[ext] = {"LUFS":stats[0],"true_peak_dBTP":stats[1],"mono_dB":float(mono)}
    (HERE/"levels.json").write_text(json.dumps(summary,indent=2),encoding="utf-8")

if __name__=="__main__":
    main()
