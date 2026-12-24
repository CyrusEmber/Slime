"""Clarinet position and distance auditions with the natural-pick D2 Ganjo."""
import numpy as np
from placement import (HERE, N, db, export, impulse, parts, position, q, read,
                       reflect, rms, scaled, source)


def reflections(track, index, delay):
    ir = impulse("clearing", index, delay)
    size = 1 << (N + len(ir) - 2).bit_length()
    wet = np.fft.irfft(np.fft.rfft(track.mean(axis=1), size)[:, None] *
                       np.fft.rfft(ir, size, axis=0), size, axis=0)[:N]
    return wet * (rms(track) / rms(wet))


def main():
    _, (reed, soft, cello, piano) = parts()
    target = q.measure(reflect(soft, 1, 1, -3.5))[0]
    picks = scaled(source["v"]["banjo"]()[:N].astype(float), q.measure(soft)[0])
    d2 = scaled(position(picks, 8) + reflections(picks, 1, 1)*db(-.5), target)
    wet = reflections(reed, 0, 12)
    reed_level = q.measure(reflect(reed, 0, 12, -4.5))[0]
    takes = {}
    # Position the whole clarinet bus so varying the room level does not
    # pull the overall stereo balance toward the stronger right reflection.
    settings = {
        "A": (None, -4.5), "B": (0, -4.5), "C": (-3, -4.5), "D": (-6, -4.5),
        "E": (-3, -13), "F": (-3, -8.5), "G": (-3, -1), "H": (-3, 2.5),
    }
    for label, (pan, send) in settings.items():
        wind = scaled(position(reed + wet*db(send), pan), reed_level)
        balance = 20*np.log10(rms(wind[:, 1])/rms(wind[:, 0]))
        print(label, "clarinet R-L", round(balance, 3), "reflection dB", send)
        assert abs(balance - (3.046 if pan is None else pan)) < .01
        x = wind + cello + piano + d2
        x[:960] *= np.linspace(0, 1, 960)[:, None]
        x[-7200:] *= np.linspace(1, 0, 7200)[:, None]
        x = scaled(x, -21)
        if label == "A":
            old = read(HERE/"depth-D2.mp3")
            assert np.corrcoef(x.ravel(), old.ravel())[0, 1] > .999
        takes[label] = x
        export("reed-D2-"+label, [x])
    for group, order in [("position", "ABCD"), ("depth", "EFCGH")]:
        export("reed-D2-"+group+"-"+order, [takes[k] for k in order])


if __name__ == "__main__":
    main()
