"""Compare cello reflections in the D2 / G opening, with a solo reference."""
import numpy as np
from placement import (HERE, N, SR, db, export, parts, position, q, read,
                       reflect, rms, scaled, source)
from reed_d2 import reflections


def balance(x):
    return 20*np.log10(rms(x[:, 1])/rms(x[:, 0]))


def audition(x, level):
    x = x.copy()
    x[:960] *= np.linspace(0, 1, 960)[:, None]
    x[-7200:] *= np.linspace(1, 0, 7200)[:, None]
    return scaled(x, level)


def main():
    _, (reed, soft, cello, piano) = parts()
    picks = scaled(source["v"]["banjo"]()[:N].astype(float), q.measure(soft)[0])
    d2 = scaled(position(picks, 8) + reflections(picks, 1, 1)*db(-.5),
                q.measure(reflect(soft, 1, 1, -3.5))[0])
    wind = scaled(position(reed + reflections(reed, 0, 12)*db(-1), -3),
                  q.measure(reflect(reed, 0, 12, -4.5))[0])
    wet = reflections(cello, 2, 8)
    seat = balance(cello)
    level = q.measure(cello)[0]
    print("Cello LUFS / R-L dB", level, seat)
    print("Cello quarter-second RMS in dB relative to whole stem", np.round(
        20*np.log10(np.maximum(1e-8,np.sqrt(np.mean(cello.reshape(-1, SR//4, 2)**2,
        axis=(1,2)))) / rms(cello)), 1))
    mixes, solos = [], []
    for label, send in zip("ABCDE", (None, -12, -7, -3, 1), strict=True):
        layer = cello if send is None else scaled(position(cello + wet*db(send), seat), level)
        assert abs(balance(layer)-seat) < .01
        mix = audition(wind + layer + piano + d2, -21)
        if send is None:
            baseline = read(HERE/"reed-D2-G.mp3")
            assert np.corrcoef(mix.ravel(), baseline.ravel())[0, 1] > .999
        mixes.append(mix)
        solos.append(audition(layer, -24))
        export("cello-D2-G-"+label, [mix])
    export("cello-D2-G-ABCDE", mixes)
    export("cello-solo-ABCDE", solos)


if __name__ == "__main__":
    main()
