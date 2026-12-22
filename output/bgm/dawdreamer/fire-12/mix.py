"""Starfire 12. Two one-bar imitations in a flowing Ganjo line."""
import json
from pathlib import Path
import runpy
import numpy as np

HERE = Path(__file__).resolve().parent
d3 = runpy.run_path(str(HERE.parent/"fire-lines-03/mix.py"))
first, prev, fire, p, q, study, SR, BAR, START = (
    d3[k] for k in ("first","old","fire","p","q","study","SR","BAR","START"))
ten, contour, extra_piano = (fire[k] for k in ("ten","contour","extra_piano"))
echo, v5 = prev["echo"], prev["v5"]
p.HERE = HERE

# Concert MIDI. Retain the precise pitches, durations and touch of the D3 echo.
ANSWER = [(57,1,.71),(60,1,.76),(69,2,.89),(67,1,.65),(64,1,.51)]
IMITATION = (10,36)
RETURN = ["A3 C4 A3","F3 A3 C4","A3 C4 A3","F3 E3 D3",
          "G3 B3 D4","C4 B3 G3","A3 C4 E4","D4 A3 F3"]
BUILD = ["A3 C4 A3","F3 A3 C4","G3 B3 D4","E4 C4 G3",
         "F3 A3 C4","E3 G3 A3","A3 C4 E4","A3"]


def linear_banjo():
    # Original reference loudness of C. Normalize the five-note response
    # to the same energy as the three-note measure it replaced.
    ref = first["original_plucks"]()
    gain = 10**((q.measure(ref)[0]-q.measure(first["line"](False))[0])/20)
    before = d3["response"]([(53,2,.86),(57,1,.68),(60,3,.91)])
    after = d3["response"](ANSWER)
    answer_gain = q.rms(before)/q.rms(after)
    # First 16 bars and two later phrases keep the same 2+1+3 rhythm.
    out = np.zeros((prev["N"],2),np.float32)
    for k,phrase in [(0,first["LINE"][:8]),(1,first["LINE"][8:]),(4,RETURN),(6,BUILD)]:
        line = np.zeros(p.SLOT)
        for j,notes in enumerate(phrase):
            bar = 8*k+j+1
            touch = [1,.92,1,.88,1.02,.94,1,.83][j]
            if bar>=13 and bar<=16:
                touch *= [1,.87,.77,.62][bar-13]
            if k==4:
                touch *= .96
            if k==6:
                touch *= [.87,.87,.87,.85,.78,.71,.66,.48][j]
            if bar in IMITATION:
                events = ANSWER
                touch *= .92*answer_gain/[1,.92,1,.88,1.02,.94,1,.83][j]
            else:
                pattern = first["QUOTES"].get(bar)
                if pattern:
                    tokens = [(s[:-1],int(s[-1])) for s in pattern.split()]
                elif bar==56:
                    tokens = [("A3",2),("r",4)]
                else:
                    tokens = zip(notes.split(),(2,1,3),strict=True)
                events = []
                pos = 0
                for name,n in tokens:
                    if name!="r":
                        key = (int(name[1])+1)*12+"C D EF G A B".index(name[0])
                        events.append((key,n,.86 if pos==0 else .91 if pos==3 else .68))
                    else:
                        events.append((None,n,0))
                    pos += n
                assert pos==6
            beat = 0
            for key,n,v in events:
                if key is not None:
                    start = round(.157*SR)+j*BAR+beat*p.EIGHTH
                    t = np.arange(SR)/SR
                    env = np.minimum(t/.002,1)*np.exp(-np.maximum(t-(n*.25-.08),0)/.075)
                    env[-960:] *= np.linspace(1,0,960)
                    line[start:start+SR] += d3["note"](key)*env*v*touch
                beat += n
            assert beat==6
        pos = k*8*BAR
        out[pos:pos+p.SLOT] += gain*p.room(line[:,None]*[.78,1.16])
    return out


def accompaniment():
    # Replace only the four selected phrases in the accompaniment, before mastering.
    out = prev["accompaniment"]()
    ref = v5["picks"](1,v5["groups"][1][0])
    scale = .022/q.rms(echo.strings("fire",ref))
    previous = {
        0: ref,
        1: [[(3,57,.6),(4.5,60,.42)],[(2,53,.54),(3.5,57,.65),(5,60,.52)],
            [(3,55,.56),(4.5,62,.46)],[(1,55,.54),(2,60,.65)],
            [(3.5,53,.48),(4.5,57,.4)],[(1,55,.5),(2,60,.54)],
            [(3,55,.39),(4.5,62,.35)],[(3,53,.40)]],
        4: v5["picks"](8,v5["groups"][8][0]),
        6: [[(3,57,.53)],[(3.5,60,.55)],[],[(1,55,.51),(2,60,.59)],[(3,57,.47)],[],[],[]],
    }
    for k,row in previous.items():
        pos = k*8*BAR
        out[pos:pos+p.SLOT] -= scale*echo.strings("fire",row)
    return out+linear_banjo()


def new_take(name):
    meta = json.loads((HERE/(name+".json")).read_text(encoding="utf-8-sig"))
    assert [(t["category"], t["soundId"]) for t in meta["newTracks"]
            if t["instrumentId"]!="metronome"] == [study["SOUNDS"][name]]
    x = study["read_audio"](HERE/(name+".wav")).astype(np.float32)
    assert x.shape==(123*SR,2) and np.isfinite(x).all() and 0 < abs(x).max() < 1
    target = prev["LEVELS"][name].copy()
    if name=="cello":
        target[71:75] = [22, 19, 16, 15]
    rms = x[:80*BAR].reshape(80,-1).std(axis=1)
    gain = np.clip(np.array(target)*.001/np.maximum(.001,rms),.15,6)
    anchors = np.column_stack((np.arange(80)+.25,np.arange(80)+.75)).ravel()
    x *= np.interp(np.arange(len(x))/BAR,anchors,np.repeat(gain,2))[:,None]
    return x


def mix():
    prev["verify_score"]()
    out = accompaniment()
    out += extra_piano()
    # Retire percussion in stages while keeping the original tempo and pulse.
    beats = q.percussion()
    phase = (np.arange(len(beats))/SR-.16)%.75
    beats *= np.interp(phase,[0,.17,.29,.68,.735,.75],[1,1,0,0,1,1])[:,None]
    beats *= .0054/q.rms(beats)
    old = 64*BAR
    weight = contour(len(beats),[(8.8,1),(9.65,.78),(10.49,.50),(11.14,0)], START)
    out[old:old+len(beats)] += beats*(weight-1)
    for name,levels in prev["LEVELS"].items():
        stem = new_take(name) if name in ("cello","clarinet") else prev["orchestral"](name, levels)
        if name.startswith("violin"):
            stem *= contour(len(stem), [(106.45,1),(107.35,.90),(108,.68),(109.5,1)])
        if name=="clarinet":
            stem *= contour(len(stem), [(106.5,1),(107.75,.93),(108.45,.84),(110.8,1)])
        out[START:] += stem
    out = out[:120*SR].copy()
    out[-SR:] *= np.linspace(1,0,SR)[:,None]
    loud, peak = q.measure(out)
    out *= 10**(min(-19.5-loud,-1.8-peak)/20)
    assert np.isfinite(out).all() and abs(out).max()<.94
    return out


def export(audio):
    for ext,args in [("mp3",["-c:a","libmp3lame","-b:a","256k"]),
                     ("ogg",["-c:a","libvorbis","-q:a","7"]),
                     ("flac",["-c:a","flac","-sample_fmt","s32"])]:
        path = HERE/("fire-12."+ext)
        p.ffmpeg("-y","-f","f32le","-ar",str(SR),"-ac","2","-i","-",*args,str(path),
                 data=audio.astype("<f4").tobytes())
        y = study["read_audio"](path)
        assert y.shape==audio.shape and np.isfinite(y).all()
        level,tp = q.measure(y)
        print(ext,len(y)/SR,level,"LUFS",tp,"dBTP")
        assert abs(level+19.5)<.25 and tp < -1 and np.corrcoef(y[::4,0],audio[::4,0])[0,1]>.98
    demo = study["read_audio"](d3["HERE"]/"D3.mp3")
    corr = np.corrcoef(demo[:-SR//2].ravel(),audio[:24*SR-SR//2].ravel())[0,1]
    print("D3 opening correlation",corr)
    assert corr > .99
    ref = study["read_audio"](fire["HERE"]/"fire-11.flac")
    pair = [fire["v7"]["excerpt"](x,48,60) for x in (ref,audio)]
    stats = [q.measure(x) for x in pair]
    goal = min(-21.1,min(l-peak for l,peak in stats)-2)
    p.export("return-11-12",np.concatenate([x*10**((goal-l)/20) for x,(l,_) in zip(pair,stats)]))
    levels = [q.measure(x)[0] for x in np.split(study["read_audio"](HERE/"return-11-12.mp3"),2)]
    print("return comparison",levels)
    assert abs(levels[0]-levels[1])<.2


if __name__=="__main__":
    export(mix())
