"""Compare pick dynamics, direct-sound placement and reflected level separately."""
import numpy as np

from compare import HERE, N, SR, db, impulse, p, parts, q, read, rms, source
from duet import reflect


def scaled(x, level):
    return x * db(level-q.measure(x)[0])


def position(x, right_minus_left):
    if right_minus_left is None:
        return x
    bands = np.sqrt(np.mean(x*x, axis=0))
    placed = x/bands * np.array([1.,db(right_minus_left)])
    return placed * (rms(x)/rms(placed))


def export(label, takes):
    p.export(label,np.concatenate(takes))
    audio = read(HERE/(label+".mp3"))
    assert audio.shape == (len(takes)*N,2)
    stats = []
    for x,y in zip(np.split(audio,len(takes)),takes,strict=True):
        stats.append(q.measure(x))
        assert np.corrcoef(x.ravel(),y.ravel())[0,1] > .998
        assert 20*np.log10(rms(x.mean(axis=1))/rms(x)) > -3
    print(label,stats)
    assert np.ptp(np.array(stats)[:,0])<.2 and max(peak for _,peak in stats)<-1


def main():
    _, (reed, soft, cello, piano) = parts()
    bed = reflect(reed,0,12,-4.5)+cello+piano
    natural = scaled(source["v"]["banjo"]()[:N].astype(float),q.measure(soft)[0])
    print("Natural pick peak difference dB",20*np.log10(abs(natural).max()/abs(soft).max()))
    print("Original direct R-L dB",20*np.log10(rms(natural[:,1])/rms(natural[:,0])))
    # Keep the same room return for every unprocessed take. Pan the direct
    # sound independently so a change of seat does not move the room.
    ir = impulse("clearing",1,1)
    size = 1 << (N+len(ir)-2).bit_length()
    wet = np.fft.irfft(np.fft.rfft(natural.mean(axis=1),size)[:,None] *
                       np.fft.rfft(ir,size,axis=0),size,axis=0)[:N]
    wet *= rms(natural)/rms(wet)
    baseline = reflect(soft,1,1,-3.5)
    level = q.measure(baseline)[0]
    def patch(pan, send):
        return scaled(position(natural,pan)+wet*db(send),level)

    takes = {}
    for name,layer in [
        ("A-soft",baseline), ("B-natural",patch(None,-3.5)),
        ("C-left",patch(-8,-3.5)), ("D-right",patch(8,-3.5)),
        ("E-close",patch(8,-10)), ("F-distant",patch(8,2.5)),
    ]:
        x = bed+layer
        x[:960] *= np.linspace(0,1,960)[:,None]
        x[-7200:] *= np.linspace(1,0,7200)[:,None]
        x = scaled(x,-21)
        takes[name[0]] = x
        p.export("seat-"+name,x)
    assert np.corrcoef(takes["A"].ravel(),read(HERE/"duet.mp3").ravel())[0,1]>.999
    for label,order in [("pick","AB"),("position","CBD"),("depth","EDF")]:
        export(label+"-"+order,[takes[k] for k in order])


if __name__ == "__main__":
    main()
