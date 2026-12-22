"""Fire 11, bars 1–16. Compare three settings of the same inner voice."""
from pathlib import Path
import runpy
import numpy as np

HERE = Path(__file__).resolve().parent
fire = runpy.run_path(str(HERE.parent / "fire-11/mix.py"))
old, p, q, study, SR, BAR, START = (fire[k] for k in ("prev","p","q","study","SR","BAR","START"))
echo, v5 = old["echo"], old["v5"]
p.HERE = HERE
N = 16*BAR

# C: a 2+1+3 eighth-note rhythm, with a two-bar question and answer.
LINE = [
    "A3 C4 A3", "F3 A3 C4", "A3 C4 A3", "F3 E3 D3",
    "G3 B3 D4", "C4 B3 G3", "A3 C4 E4", "D4 A3 F3",
    "A3 C4 A3", "F3 A3 C4", "B3 D4 B3", "G3 E3 C3",
    "F3 A3 C4", "G3 E3 C3", "D3 G3 B3", "A3 F3 D3",
]
# D: a pickup turn from bars 5–6 of slime, then its opening up a fourth
# at the G / C response. Return to the same cadence as C.
QUOTES = {
    5: "r1 F31 G31 A32 F31", 6: "r1 G31 A31 B32 G31",
    11: "G31 D42 F42 D41", 12: "E43 C43",
}


def sample(key):
    if key in (48,59):
        root = 50 if key==48 else 60
        t = np.arange(SR)
        return np.interp(t*2**((key-root)/12), t, echo.sample("fire", root))
    return echo.sample("fire",key)


def line(quote):
    track = np.zeros((N,2))
    for group in range(2):
        mono = np.zeros(p.SLOT)
        for j in range(8):
            index = group*8+j
            notes = [k+str(n) for k,n in zip(LINE[index].split(),(2,1,3),strict=True)]
            if quote and index+1 in QUOTES:
                notes = QUOTES[index+1].split()
            beat = 0
            for token in notes:
                k,n = token[:-1],int(token[-1])
                if k!="r":
                    key = (int(k[1])+1)*12+"C D EF G A B".index(k[0])
                    start = round(.157*SR) + j*BAR + beat*p.EIGHTH
                    t = np.arange(SR)/SR
                    env = np.minimum(t/.002,1)*np.exp(-np.maximum(t-(n*.25-.08),0)/.075)
                    env[-960:] *= np.linspace(1,0,960)
                    touch = (.86 if beat==0 else .91 if beat==3 else .68)
                    touch *= [1,.92,1,.88,1.02,.94,1,.83][j]
                    if index>=12:
                        touch *= [1,.87,.77,.62][index-12]
                    mono[start:start+SR] += sample(key)*env*touch
                beat += n
            assert beat==6
        y = p.room(mono[:,None]*[.78,1.16])
        pos = group*8*BAR
        count = min(len(y),N-pos)
        track[pos:pos+count] += y[:count]
    return track


def original_plucks():
    first = echo.strings("fire",v5["picks"](1,v5["groups"][1][0]))
    second = echo.strings("fire",[
        [(3,57,.6),(4.5,60,.42)],[(2,53,.54),(3.5,57,.65),(5,60,.52)],
        [(3,55,.56),(4.5,62,.46)],[(1,55,.54),(2,60,.65)],
        [(3.5,53,.48),(4.5,57,.4)],[(1,55,.5),(2,60,.54)],
        [(3,55,.39),(4.5,62,.35)],[(3,53,.40)]])
    x = np.zeros((N,2))
    x[:len(first)] = first
    x[8*BAR:] += second[:8*BAR]
    return x*(.022/q.rms(first))


def piano():
    # Extend the light inner notes across the uncovered odd measures in 11.
    voicings = ["F3 A3 C4","F3 A3 C4","F3 A3 C4","F3 A3 D4",
                "D3 G3 B3","E3 G3 C4","E3 A3 C4","F3 A3 D4",
                "F3 A3 C4","F3 A3 C4","D3 G3 B3","E3 G3 C4",
                "F3 A3 C4","E3 G3 C4","D3 G3 B3","F3 A3 C4"]
    x = np.zeros((N,2))
    for i,chord in enumerate(voicings):
        beat = 0 if i%2==0 and i<12 else 3
        n = 6-beat
        notes = []
        for k,v in zip(chord.split(),(39,35,31),strict=True):
            row = (f"r:{beat} " if beat else "") + f"{k}:{n}:{v}"
            notes.append(p.play([row]+["r:6"]*7,True))
        part = p.room(sum(notes))
        stop = min(N,i*BAR+2*BAR)
        x[i*BAR:stop] += part[:stop-i*BAR]
    return x*(.010/q.rms(x))


def export_set(names, tracks):
    stats = [q.measure(x) for x in tracks]
    goal = min(-21,min(l-t for l,t in stats)-2)
    takes = []
    for name,x,(l,t) in zip(names,tracks,stats,strict=True):
        y = x*10**((goal-l)/20)
        y[-SR//6:] *= np.linspace(1,0,SR//6)[:,None]
        if len(name)==1:
            p.export(name,y)
        takes.append(y)
    label = "".join(names)
    p.export(label,np.concatenate(takes))
    decoded = study["read_audio"](HERE/(label+".mp3"))
    values = np.array([q.measure(y) for y in np.split(decoded,len(names))])
    print(label,values)
    assert np.ptp(values[:,0])<.25 and max(values[:,1])<-1


def main():
    # Rebuild the original pre-master at full resolution. No edits to bowed/wind takes.
    pluck = original_plucks()
    ref = old["accompaniment"]()[:N].copy()
    ref += fire["extra_piano"]()[:N]
    ref[START:] += fire["cello"]()[:N-START]
    ref[START:] += old["orchestral"]("clarinet",old["LEVELS"]["clarinet"])[:N-START]
    master = study["read_audio"](fire["HERE"]/"fire-11.flac")[:N]
    assert np.corrcoef(master.ravel(),ref.ravel())[0,1]>.99999
    common = ref-pluck
    c,d = line(False),line(True)
    assert np.allclose(c[:4*BAR],d[:4*BAR],atol=1e-7)
    # Same gain for C and D, anchored to the original banjo's integrated loudness.
    gain = 10**((q.measure(pluck)[0]-q.measure(c)[0])/20)
    export_set("CDE",[common+c*gain,common+d*gain,ref+piano()])
    export_set(["lines-","CD"],[c,d])


if __name__=="__main__":
    main()
