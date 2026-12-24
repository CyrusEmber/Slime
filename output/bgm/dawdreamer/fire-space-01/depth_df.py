"""Twelve-second Ganjo depth sweep at the same right-hand seat as D and F."""
import numpy as np
from placement import HERE, N, db, export, p, parts, position, q, read, reflect, scaled, source


def main():
    _, (reed, soft, cello, piano) = parts()
    bed = reflect(reed, 0, 12, -4.5) + cello + piano
    target = q.measure(reflect(soft, 1, 1, -3.5))[0]
    natural = scaled(source["v"]["banjo"]()[:N].astype(float), q.measure(soft)[0])
    direct = position(natural, 8)
    from placement import impulse, rms
    h = impulse("clearing", 1, 1)
    size = 1 << (N + len(h) - 2).bit_length()
    wet = np.fft.irfft(np.fft.rfft(natural.mean(axis=1), size)[:, None] *
                       np.fft.rfft(h, size, axis=0), size, axis=0)[:N]
    wet *= rms(natural)/rms(wet)
    takes = []
    anchors = {"D": "seat-D-right", "F": "seat-F-distant"}
    for label, send in zip(("D", "D1", "D2", "D3", "F"), np.linspace(-3.5, 2.5, 5), strict=True):
        x = bed + scaled(direct + wet * db(send), target)
        x[:960] *= np.linspace(0, 1, 960)[:, None]
        x[-7200:] *= np.linspace(1, 0, 7200)[:, None]
        x = scaled(x, -21)
        if label in anchors:
            previous = read(HERE/(anchors[label]+".mp3"))
            assert np.corrcoef(x.ravel(), previous.ravel())[0, 1] > .999
        else:
            export("depth-"+label, [x])
        takes.append(x)
    export("depth-D123F", takes)


if __name__ == "__main__":
    main()
