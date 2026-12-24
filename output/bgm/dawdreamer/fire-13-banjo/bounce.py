"""A/E/F. Keep all 24 pitches and use a single gain for the three mixes."""
import numpy as np

from mix import BAR, HERE, HOME, N, SR, album, estimate_gain, first, p, play, q, study


# The ascending G B D flicks up early, the descending C B G waits to answer.
UP = [(0, 0, 1.25, .83), (1.5, 1, .75, .72), (2.5, 2, 1.85, 1.0)]
DOWN = [(.5, 0, 1.35, .88), (2.5, 1, .5, .66), (3, 2, 2.35, .89)]
E = [HOME, HOME, HOME, HOME, UP, DOWN, HOME, HOME]

# Keep the downbeats either side of the central reply. Shorten the first
# pluck and tuck the light middle note close to the accented landing.
LIFT = [(0, 0, 1.3, .84), (2.5, 1, .5, .62), (3, 2, 2, .98)]
SKIP = [(0, 0, 1.25, .83), (1.5, 1, .8, .7), (3, 2, 1.7, .94)]
F = [HOME, LIFT, SKIP, HOME, UP, DOWN, LIFT, HOME]


def main():
    master = study["read_audio"](album["HERE"] / "fire-13.mp3")[:N].astype(float)
    ref = first["line"](False)[:N]
    assert np.max(abs(play([HOME] * 8) - ref)) < 1e-7
    gain = estimate_gain(master, ref)
    takes = [master]
    for score in (E, F):
        assert all([index for _, index, _, _ in bar] == [0, 1, 2] for bar in score)
        takes.append(master + gain * (play(score) - ref))
    assert np.max(abs(takes[1][:4*BAR] - master[:4*BAR])) < 1e-7
    assert np.max(abs(takes[1][7*BAR:] - master[7*BAR:])) < 1e-7
    assert np.max(abs(takes[2][:BAR] - master[:BAR])) < 1e-7
    for x in takes:
        x[:960] *= np.linspace(0, 1, 960)[:, None]
        x[-7200:] *= np.linspace(1, 0, 7200)[:, None]
    scale = 10**((-21 - q.measure(takes[0])[0]) / 20)
    for name, x in zip("EF", takes[1:], strict=True):
        p.export(name, x * scale)
    p.export("opening-AEF", np.concatenate(takes) * scale)
    decoded = study["read_audio"](HERE / "opening-AEF.mp3")
    assert decoded.shape == (36 * SR, 2)
    levels = np.array([q.measure(x) for x in np.split(decoded, 3)])
    print("A E F LUFS / dBTP", levels)
    assert np.ptp(levels[:, 0]) < .25 and levels[:, 1].max() < -1
    for name, x in zip("AEF", np.split(decoded, 3), strict=True):
        single = study["read_audio"](HERE / (name + ".mp3"))
        assert single.shape == (N, 2)
        assert np.corrcoef(single.ravel(), x.ravel())[0, 1] > .999


if __name__ == "__main__":
    main()
