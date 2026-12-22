"""One bar of octave imitation in D2. Keep the lead and bass intact."""
from pathlib import Path
import runpy
import numpy as np

HERE = Path(__file__).resolve().parent
d2 = runpy.run_path(str(HERE.parent/"fire-lines-02/mix.py"))
first, p, q, old, fire, study, BAR, START, N = (
    d2[k] for k in ("first","p","q","old","fire","study","BAR","START","N"))
SR = p.SR
p.HERE = HERE


def note(key):
    if key not in (67,69):
        return first["sample"](key)
    filename = "G5.wav" if key == 67 else "G#5.wav"
    path = p.PIANO.parent/"ganjo-main/Common"/("Banjo_Common - "+filename)
    raw = p.ffmpeg("-i",str(path),"-ar",str(SR),"-ac","1","-f","f32le","-")
    x = np.frombuffer(raw,"<f4")
    x = x[max(0,np.argmax(abs(x)>.04*abs(x).max())-140):]
    # First G# take sounds about 25 cents sharp.
    ratio = 1 if key == 67 else 2**(.75/12)
    y = np.interp(np.arange(SR)*ratio,np.arange(len(x)),x,right=0)
    return y/np.sqrt(np.mean(y[:SR//6]**2))


def response(notes):
    mono = np.zeros(p.SLOT)
    t = np.arange(SR)/SR
    beat = 0
    for key,n,touch in notes:
        start = round(.157*SR)+BAR+beat*p.EIGHTH
        env = np.minimum(t/.002,1)*np.exp(-np.maximum(t-(n*.25-.08),0)/.075)
        env[-960:] *= np.linspace(1,0,960)
        mono[start:start+SR] += note(key)*env*touch*.92
        beat += n
    assert beat == 6
    return p.room(mono[:,None]*[.78,1.16])[:8*BAR]


def matched(label, clips):
    levels = [q.measure(x) for x in clips]
    target = min(-21.1, min(l-t for l,t in levels)-2)
    takes = []
    for x,(l,_) in zip(clips,levels):
        y = x*10**((target-l)/20)
        y[:960] *= np.linspace(0,1,960)[:,None]
        y[-SR//6:] *= np.linspace(1,0,SR//6)[:,None]
        takes.append(y)
    p.export(label,np.concatenate(takes))
    decoded = study["read_audio"](HERE/(label+".mp3"))
    stats = np.array([q.measure(x) for x in np.split(decoded,len(takes))])
    print(label,stats)
    assert np.ptp(stats[:,0])<.2 and stats[:,1].max()<-1


def main():
    pluck = first["original_plucks"]()
    bed = old["accompaniment"]()[:N].copy()
    bed += fire["extra_piano"]()[:N]
    gain = 10**((q.measure(pluck)[0]-q.measure(first["line"](False))[0])/20)
    original = bed-pluck+gain*first["line"](True)
    original[START:] += d2["take"]("clarinet")+d2["take"]("cello")
    ref = study["read_audio"](d2["HERE"]/"D2.mp3")
    assert np.corrcoef(original[:-SR].ravel(),ref[:-SR].ravel())[0,1]>.99
    before = response([(53,2,.86),(57,1,.68),(60,3,.91)])
    after = response([(57,1,.71),(60,1,.76),(69,2,.89),(67,1,.65),(64,1,.51)])
    after *= q.rms(before)/q.rms(after)
    new = original.copy()
    new[8*BAR:] += gain*(after-before)
    assert np.allclose(new[:9*BAR],original[:9*BAR],atol=1e-7)
    assert np.allclose(new[11*BAR:],original[11*BAR:],atol=1e-7)
    matched("D3",[new])
    matched("D2-D3",[x[8*BAR:12*BAR] for x in (original,new)])


if __name__ == "__main__":
    main()
