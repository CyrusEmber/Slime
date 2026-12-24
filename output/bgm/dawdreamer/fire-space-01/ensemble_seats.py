"""Compare stereo balance on the three string parts in bars 65-72."""
from pathlib import Path
import runpy
import sys
import numpy as np

root = Path(__file__).resolve().parent.parent
v = runpy.run_path(str(root/"fire-15/mix.py"))
sys.modules["mix"] = v["mid"]
from placement import HERE, N, SR, db, export, position, q, read, scaled
from reed_d2 import reflections
from cello_d2_g import audition, balance


def section():
    assert v["mid"].HERE == root/"fire-15-middle"
    start = v["START"]
    cut = slice(96*SR,108*SR)
    src = slice(cut.start-start,cut.stop-start)
    plucks = []
    def capture(x,events):
        if len(x)==2*N:
            plucks.append(x[-N:].copy())
        return v["shaped"](x,events)
    bed, locked = v["banjo_and_bed"](capture)
    assert len(plucks)==1
    bed, locked = bed[cut].copy(), locked[cut].copy()
    prev, m = v["prev"], v["m"]
    m["new_take"].__globals__["HERE"] = root/"fire-13-arrange"
    tracks = {}
    for name, values in prev["LEVELS"].items():
        lead = name in ("clarinet","violin")
        prev["orchestral"].__globals__["HERE"] = root/("fire-15" if lead else "fire-14")
        levels = np.array(values,float)
        if name=="clarinet":
            levels[72:] = [27,24,23,20,15,14,13,0]
        x = m["new_take"](name) if name=="cello" else prev["orchestral"](name,levels)
        if name.startswith("violin"):
            x *= m["contour"](len(x),[(106.45,1),(107.35,.9),(108,.68),(109.5,1)])
        if name=="clarinet":
            v["overlay"](x,"fire-14-landing","landing",name,68,levels[68:],
                         [107.8,107.98],[0,1])
            x *= m["contour"](len(x),[(106.5,1),(107.75,.93),(108.45,.84),(110.8,1)])
            x *= db(1.5)
        tracks[name] = x[src].astype(float)
    ref = read(root/"fire-16/fire-16.flac")[cut]
    original = bed+locked+sum(tracks.values())
    corr = np.corrcoef(ref.ravel(),original.ravel())[0,1]
    print("16 correlation",corr)
    assert corr > .99999
    reed = tracks["clarinet"]
    picks = plucks[0]
    d2 = scaled(position(picks,8)+reflections(picks,1,1)*db(-.5),q.measure(locked)[0])
    wind = scaled(position(reed+reflections(reed,0,12)*db(-1),-3),q.measure(reed)[0])
    strings = [tracks[k] for k in ("violin","violin2","cello")]
    print("R-L for V1, V2, cello, D2, G", [round(balance(x),2) for x in strings+[d2,wind]])
    return bed+tracks["cello2"]+wind+d2,strings


def main():
    backing, strings = section()
    levels = [q.measure(x)[0] for x in strings]
    original_seats = tuple(map(balance,strings))
    # Keep the same modest side reduction for both broad violin recordings
    # across all comparisons, then restore each target L/R balance and level.
    for i in (0,1):
        center = strings[i].mean(axis=1,keepdims=True)
        strings[i] = center+.85*(strings[i]-center)
    mixes = []
    for tag, seats in [("A",original_seats),("B",(-3,3,0)),("C",(3,-3,0)),("D",(-7,7,0))]:
        section_mix = [
            scaled(position(x,seat),loud) for x,seat,loud in zip(strings,seats,levels,strict=True)]
        mix = audition(backing+sum(section_mix),-21)
        print(tag,"mono loss dB",round(20*np.log10(mix.mean(axis=1).std()/mix.std()),2))
        mixes.append(mix)
        export("strings-seats-"+tag,[mix])
    export("strings-seats-ABCD",mixes)


if __name__=="__main__":
    main()
