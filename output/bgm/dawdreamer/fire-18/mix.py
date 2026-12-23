"""Starfire 18. Move four seats in 17 and tame strong violin partials."""
from pathlib import Path
import json
import runpy
import numpy as np

HERE = Path(__file__).resolve().parent
prev = HERE.parent/"fire-17"
v = runpy.run_path(str(prev/"mix.py"))
SR,N,p,q,read,rms,db,pan,energy,grouped,rel = (
    v[k] for k in ("SR","N","p","q","read","rms","db","pan","energy","grouped","rel"))
SEATS = {"banjo":3.5, "clarinet":-1., "violin":1.5, "violin2":-1.5}


def balance(x):
    left,right = np.sum(x*x,axis=0,dtype=float)
    return float(rel(right,left))


def recover():
    # Derive the original automation from the old mix only. Keep the new
    # EQ out of all loudness detectors used for the performance faders.
    ref,bed,stems,natural = v["recover"]()
    baseline = bed+v["ring_return"]()
    changed = {}
    for name,x in stems.items():
        y = v["space"](natural if name=="banjo" else x,name)
        a,b = energy(x),energy(y)
        norm = db(rel(a.sum(),b.sum()))
        b *= a.sum()/b.sum()
        fader = v["phrasing"](a,b,name)
        if name in SEATS:
            if name=="banjo":
                wet = y-pan(natural,8)
                direct = pan(natural,SEATS[name])
                moved = direct+wet
                assert abs(moved-direct-wet).max()<1e-6
            else:
                moved = pan(y,SEATS[name])
            assert abs(balance(direct if name=="banjo" else moved)-SEATS[name])<.01
            moved *= norm
            moved *= fader
        y *= norm
        y *= fader
        baseline += y
        if name in SEATS:
            changed[name] = (y,moved)
    tail = np.linspace(1,0,SR)[:,None]
    baseline[-SR:] *= tail
    a,b = energy(ref),energy(baseline)
    b *= a.sum()/b.sum()
    trim = np.clip(rel(grouped(a,6),grouped(b,6))*.45,-.62,.62)
    trim[-1] = 0
    automation = v["curve"](np.arange(.75,120,1.5),trim)
    baseline *= automation
    master = read(prev/"fire-17.flac")
    gain = (master*baseline).sum(dtype=float)/(baseline**2).sum(dtype=float)
    error = float(abs(master-baseline*gain).max())
    print("17 reconstruction peak error",error)
    assert error<1e-5
    automation *= gain
    automation[-SR:] *= tail
    for name,(old,new) in changed.items():
        old *= automation
        new *= automation
        print(name,"R-L dB",round(balance(old),2),"->",round(balance(new),2))
        if name=="banjo":
            events = [round((1.5*i+.157+.25*at)*SR)
                      for i,row in enumerate(v["v"]["v"]["rhythm"]["M"]) for at,*_ in row]
            attack = [np.median([balance(x[j:j+1200]) for j in events]) for x in (old,new)]
            print("Opening attack R-L, median",attack)
            assert abs(attack[1])<abs(attack[0])
    return master,changed


def detector(x):
    # Stereo-linked 40 ms Hann analysis, advanced every 10 ms.
    step = SR//100
    window = np.hanning(4*step)
    data = np.pad(x,((2*step,2*step),(0,0)))
    frames = np.lib.stride_tricks.sliding_window_view(data,len(window),axis=0)[::step]
    bands = []
    for k in range(0,len(frames),128):
        mag = np.abs(np.fft.rfft(frames[k:k+128]*window,axis=2)[:,:,80:200])
        bands.extend((mag**2).sum(axis=(1,2))*2/(len(window)*np.dot(window,window)))
    return np.array(bands)


def dynamic_eq(x):
    # A shared detector for both violins. A quiet harmony cannot trigger
    # a cut simply because its own loudest note is playing.
    level = 10*np.log10(detector(x)+1e-14)
    target = np.clip((level+28)*.42,0,1.8)
    envelope = np.zeros_like(level)
    for i in range(1,len(level)):
        tau = .012 if target[i]>envelope[i-1] else .115
        envelope[i] = target[i]+(envelope[i-1]-target[i])*np.exp(-.01/tau)
    print("EQ maximum; time above 0.5 dB",envelope.max(),np.sum(envelope>.5)/100)
    assert 1<envelope.max()<=1.80001
    # Subtract a variable amount of a unity-peak, causal bandpass. The
    # result is a bell with unity gain at DC and Nyquist. No added latency.
    f0 = np.sqrt(2000*5000)
    w = 2*np.pi*f0/SR
    alpha = np.sin(w)/(2*f0/3000)
    filt = (f"biquad=b0={alpha}:b1=0:b2={-alpha}:a0={1+alpha}:"
            f"a1={-2*np.cos(w)}:a2={1-alpha}:precision=f64")
    raw = p.ffmpeg("-f","f32le","-ar",str(SR),"-ac","2","-i","-","-af",filt,
                   "-f","f32le","-",data=x.astype("<f4").tobytes())
    band = np.frombuffer(raw,dtype="<f4").reshape(N,2)
    reduce = np.interp(np.arange(N),np.arange(len(level))*(SR//100),envelope)
    y = x-band*(1-db(-reduce)).astype("f")[:,None]
    result = detector(y)
    checks = {}
    for t in (85,88,100):
        s = slice(t*100,t*100+50)
        diff = float(rel(result[s].sum(),detector_power(level[s])))
        print(t,"violin 2-5 kHz change dB",diff)
        assert -2.0<diff<-.1
        checks[t] = round(diff,3)
    return y,{"max_cut_db":round(float(envelope.max()),3),"band_delta_db":checks}


def detector_power(level):
    return (10**(level/10)).sum()


def main():
    master,changed = recover()
    out = master.copy()
    for old,new in changed.values():
        out += new-old
    strings = changed["violin"][1]+changed["violin2"][1]
    eq,report = dynamic_eq(strings)
    out += eq-strings
    loud,peak = q.measure(out)
    trim = min(-19.5-loud,-1.8-peak)
    print("Master gain adjustment dB",trim)
    assert abs(trim)<.4
    out *= db(trim)
    diff = rel(grouped(energy(out),12),grouped(energy(master),12))
    print("3s deviations min/max",diff.min(),diff.max())
    assert abs(diff).max()<1.25
    assert np.isfinite(out).all() and abs(out).max()<.94
    report.update({"duration":120,"positions_db":SEATS,"trim_db":round(trim,3)})
    for ext,options in [("flac",["-c:a","flac","-sample_fmt","s32"]),
                        ("mp3",["-c:a","libmp3lame","-b:a","256k"])]:
        path = HERE/("fire-18."+ext)
        p.ffmpeg("-y","-f","f32le","-ar",str(SR),"-ac","2","-i","-",*options,
                 str(path),data=out.astype("<f4").tobytes())
        x = read(path)
        assert x.shape==(N,2) and np.isfinite(x).all()
        loud,peak = q.measure(x)
        mono = float(20*np.log10(rms(x.mean(axis=1))/rms(x)))
        corr = float(np.corrcoef(x.ravel(),out.ravel())[0,1])
        print(ext,loud,peak,"mono dB",mono,"correlation",corr,"tail",x[-SR//4:].std())
        assert peak < -1 and abs(loud+19.5)<.3 and mono > -3
        assert x[-SR//4:].std()<.001 and corr>.999
        if ext=="flac":
            assert abs(x-out).max()<1e-6
        for sec in range(12,120,12):
            transition = x[sec*SR-SR//5:sec*SR+SR//5]
            assert transition.std()>.001 and np.max(abs(np.diff(transition,axis=0)))<.2
        report[ext] = {"LUFS":loud,"true_peak_dBTP":peak,"mono_dB":mono}
    (HERE/"levels.json").write_text(json.dumps(report,indent=2),encoding="utf-8")

if __name__=="__main__":
    main()
