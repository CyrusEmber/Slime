"""Local alternatives for the transition and coda. No album writes."""
from pathlib import Path
import runpy
import numpy as np

HERE = Path(__file__).resolve().parent
v = runpy.run_path(str(HERE.parent/"fire-14/mix.py"))
p, q, SR, BAR, read, first, recipe = (v[k] for k in ("p","q","SR","BAR","read","first","recipe"))
p.HERE = HERE
base = read(v["HERE"]/"fire-14.flac").astype(float)
old = read(HERE.parent/"fire-13/fire-13.mp3").astype(float)


def compare(name, versions):
    clips = [x.copy() for x in versions]
    for x in clips:
        x[:4800] *= np.linspace(0,1,4800)[:,None]
        x[-7200:] *= np.linspace(1,0,7200)[:,None]
    levels = [q.measure(x) for x in clips]
    goal = min(-21, min(loud-peak for loud,peak in levels)-2)
    p.export(name, np.concatenate([x*10**((goal-loud)/20)
             for x,(loud,_) in zip(clips,levels,strict=True)]))
    decoded = read(HERE/(name+".mp3"))
    assert decoded.shape == (len(clips[0])*3, 2)
    stats = np.array([q.measure(x) for x in np.split(decoded,3)])
    print(name, stats)
    assert np.ptp(stats[:,0]) < .25 and stats[:,1].max() < -1


def transition():
    # Measure the actual master-to-mix ratio on the original opening.
    v["prev"]["orchestral"].__globals__["HERE"] = v["HERE"]
    v["album"]["study"]["SOUNDS"]["clarinet-main"] = ("Muse Woodwinds","127")
    recipe["new_take"].__globals__["HERE"] = HERE.parent/"fire-13-arrange"
    targets = np.array(v["prev"]["LEVELS"]["clarinet"],dtype=float)
    targets[[0,2,4,6,8]] *= .96
    n = 8*BAR
    banjo = v["banjo"]()
    opening = banjo[:n].astype(float) + recipe["extra_piano"]()[:n]
    for part in (v["prev"]["orchestral"]("clarinet-main",targets),recipe["new_take"]("cello")):
        opening[v["START"]:] += part[:n-v["START"]]
    scale = np.sum(opening*base[:n])/np.sum(opening**2)
    assert abs(base[:n]-scale*opening).max() < 1e-5
    line_gain = 10**((q.measure(first["original_plucks"]())[0]-q.measure(first["line"](False))[0])/20)
    def phrase(pattern):
        mono = np.zeros(p.SLOT)
        t = np.arange(SR)/SR
        for j,keys,weight in [(4,[55,59,62],1.02),(5,[60,59,55],.94)]:
            for at,index,d,vel in pattern:
                start = round(.157*SR + j*BAR + at*p.EIGHTH)
                env = np.minimum(t/.002,1)*np.exp(-np.maximum(t-(d*.25-.08),0)/.075)
                env[-960:] *= np.linspace(1,0,960)
                mono[start:start+SR] += first["sample"](keys[index])*env*(vel*weight*.96)
        return p.room(mono[:,None]*[.78,1.16])[:n]*line_gain*scale
    a = base[32*BAR:40*BAR]
    shared = a - phrase(v["rhythm"]["DELAY"])
    b = shared + phrase(v["rhythm"]["HOME"])
    c = shared + phrase([(0,0,2,.86),(3,2,3,.91)])
    assert abs(a[:4*BAR]-b[:4*BAR]).max() < 1e-8
    assert abs(a[7*BAR:]-c[7*BAR:]).max() < 1e-8
    compare("turn-ABC", [x[2*BAR:] for x in (a,b,c)])
    return scale


def coda(scale):
    # Return to the smooth original reed phrase over the 14 backing.
    a = base[104*SR:]
    b = a.copy()
    n = len(a)
    start = 104*SR-v["START"]
    reed = recipe["new_take"]("clarinet")[start:start+n]
    levels = np.array(v["prev"]["LEVELS"]["clarinet"],dtype=float)
    levels[72] *= .96
    new = v["prev"]["orchestral"]("clarinet-main",levels)[start:start+n]
    curve = np.interp(np.arange(n)/SR,[2.5,3.75,4.45,6.8],[1,.93,.84,1])[:,None]
    curve[-SR:] *= np.linspace(1,0,SR)[:,None]
    b += (reed-new)*curve*scale
    assert np.corrcoef(b[5*SR:].ravel(),old[109*SR:].ravel())[0,1] > .999
    # Let the last A-C go unanswered; save the soft D for after the reed.
    echo, v5 = recipe["echo"], recipe["v5"]
    ref = echo.strings("fire",v5["picks"](1,v5["groups"][1][0]))
    def end(notes, last):
        return echo.strings("fire",[[],[],[],[],notes,[],[last],[]])[:8*BAR]
    change = end([], (4,50,.42)) - end([(3,57,.53),(4,60,.44)], (2,50,.51))
    c = b.copy()
    c[4*SR:] += change * (.022*scale/q.rms(ref))
    assert abs(c[:10*SR]-b[:10*SR]).max() < 1e-8
    compare("coda-ABC", [a,b,c])


if __name__ == "__main__":
    coda(transition())
