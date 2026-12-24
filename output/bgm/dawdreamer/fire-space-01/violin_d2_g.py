"""Starfire 16, bars 49-56. Compare added violin reflections only."""
import numpy as np
from placement import HERE, N, SR, db, export, position, q, read, scaled, source
from reed_d2 import reflections
from cello_d2_g import audition, balance


def main():
    mid, prev = source["mid"], source["v"]["prev"]
    rest, reed, picks, _, events = source["middle"]()
    bow = mid.solo("E", "violin")
    rest -= bow
    # Preserve the approved crossfade to the continuous full performances.
    prev["orchestral"].__globals__["HERE"] = HERE.parent/"fire-15"
    t = 48+(np.arange(len(bow))-mid.START)/SR
    weight = np.interp(t,[83.84,83.99],[0,1])[:,None]
    for name, other, stem in [("violin","clarinet",bow),("clarinet","violin",reed)]:
        targets = np.array(prev["LEVELS"][name],float)
        for i in mid.SWAP:
            targets[i-1] = prev["LEVELS"][other][i-1]
        full = prev["orchestral"](name,targets)[mid.TAKE]
        stem += (full-stem)*weight
    reed *= db(1.5)
    shaped = source["soften"](picks,events,3.5,q.measure(picks)[0]-2)
    ramp = np.sin(np.linspace(0,np.pi/2,round(.085*SR)))**2
    fade = np.ones((N,1))
    fade[:len(ramp),0] = ramp
    fade[-len(ramp):,0] = ramp[::-1]
    locked = shaped[-N:] + (picks[-N:]*db(-2)-shaped[-N:])*fade
    rest, reed, bow, picks = [s[-N:] for s in (rest,reed,bow,picks)]
    ref = read(HERE.parent/"fire-16/fire-16.flac")[72*SR:84*SR]
    original = rest+reed+bow+locked
    corr = np.corrcoef(original.ravel(),ref.ravel())[0,1]
    print("16 reconstruction",corr)
    assert corr > .9999
    d2 = scaled(position(picks,8)+reflections(picks,1,1)*db(-.5),q.measure(locked)[0])
    wind = scaled(position(reed+reflections(reed,0,12)*db(-1),-3),q.measure(reed)[0])
    backing = rest+wind+d2
    wet = reflections(bow,3,8)
    seat, level = balance(bow), q.measure(bow)[0]
    print("Violin R-L / LUFS", seat, level)
    mixes, solos = [], []
    for label,send in zip("ABCDE",(None,-12,-7,-3,1),strict=True):
        layer = bow if send is None else scaled(position(bow+wet*db(send),seat),level)
        assert abs(balance(layer)-seat)<.01
        mixes.append(audition(backing+layer,-21))
        # The unprocessed violin itself loses 3.99 dB when summed. Narrow
        # only the solo monitor, uniformly, leaving the music mix intact.
        center = layer.mean(axis=1,keepdims=True)
        solos.append(audition(center+.75*(layer-center),-24))
        export("violin-D2-G-"+label,[mixes[-1]])
    export("violin-D2-G-ABCDE",mixes)
    export("violin-solo-ABCDE",solos)


if __name__ == "__main__":
    main()
