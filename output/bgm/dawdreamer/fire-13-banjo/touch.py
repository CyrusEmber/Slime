"""Five ways of animating the original Ganjo line without changing its register."""
import numpy as np

from mix import BAR, HERE, HOME, N, SR, album, estimate_gain, first, p, play, q, study


# J: pass the accent between the two big beats, keeping the reed leaps clear.
ACCENTS = [
    (1.02, .44, .78), (.59, .81, 1.07), (.99, .47, .82), (.71, .97, .59),
    (.56, .77, 1.12), (1.09, .74, .52), (.94, .47, .93), (.83, .66, .83),
]
J = [[(b, i, d, levels[i]) for b, i, d, _ in HOME] for levels in ACCENTS]

# K: stop the strings early, opening up the ends of the short phrases.
GATES = [
    (.85, .50, 1.05), (.75, .55, 2.35), (.85, .50, .95), (1.65, .60, 2.7),
    (.70, .50, 1.15), (.95, .55, .8), (.82, .50, 1.1), (1.7, .80, 3),
]
K = [[(b, i, lengths[i], v) for b, i, _, v in HOME] for lengths in GATES]

# L: alternate palm-muted and open attacks. Dampen the upper partials of
# selected plucks using a short symmetric low-pass filter, with no pitch shift.
MUTES = [{1}, {0, 1}, {1}, {2}, {0, 1}, {1, 2}, {1}, set()]


def muted():
    kernel = np.sinc(.044 * np.arange(-64, 65)) * np.hanning(129)
    kernel /= kernel.sum()
    line = np.zeros(p.SLOT)
    t = np.arange(SR) / SR
    for j, indices in enumerate(MUTES):
        keys = first["LINE"][j].split()
        for b, i, duration, v in HOME:
            k = keys[i]
            key = (int(k[1]) + 1) * 12 + "C D EF G A B".index(k[0])
            x = first["sample"](key)
            if i in indices:
                x = (.2*x + .8*np.convolve(x, kernel, mode="same")) * np.exp(-t/.135)
            env = np.minimum(t/.002, 1) * np.exp(-np.maximum(t-(duration*.25-.08), 0)/.075)
            env[-960:] *= np.linspace(1, 0, 960)
            start = round(.157*SR + j*BAR + b*p.EIGHTH)
            line[start:start+SR] += x * env * v * [1,.92,1,.88,1.02,.94,1,.83][j]
    return p.room(line[:, None] * [.78, 1.16])[:N]


# M: withhold the downbeat, then catch up in three consecutive eighths.
DELAY = [(1, 0, .83, .70), (2, 1, .8, .82), (3, 2, 1.75, .97)]
M = [HOME, DELAY, HOME, HOME, DELAY, DELAY, HOME, HOME]

# N: re-pluck the already sounding note softly in the space before a new bar.
def rebound(offset, touch):
    return HOME[:2] + [(3, 2, offset-3, .89), (offset, 2, .65, touch)]


N_SCORE = [HOME, rebound(4.5, .48), HOME, rebound(5, .43),
           rebound(4.5, .54), HOME, HOME, HOME]


def main():
    master = study["read_audio"](album["HERE"] / "fire-13.mp3")[:N].astype(float)
    ref = first["line"](False)[:N]
    assert np.max(abs(play([HOME] * 8) - ref)) < 1e-7
    gain = estimate_gain(master, ref)
    for score in (J, K, M, N_SCORE):
        for bar in score:
            assert [i for _, i, _, _ in bar[:3]] == [0, 1, 2]
            assert all(i == 2 for _, i, _, _ in bar[3:])
    variants = [play(J), play(K), muted(), play(M), play(N_SCORE)]
    target = q.measure(gain*ref)[0]
    takes = [master]
    for part in variants:
        part *= gain
        part *= 10**((target - q.measure(part)[0])/20)
        assert abs(q.measure(part)[0] - target) < .15
        takes.append(master + (part - gain*ref))
    for x in takes:
        x[:960] *= np.linspace(0, 1, 960)[:, None]
        x[-7200:] *= np.linspace(1, 0, 7200)[:, None]
        x *= 10**((-21 - q.measure(x)[0])/20)
    for name, x in zip("JKLMN", takes[1:], strict=True):
        p.export(name, x)
    label = "opening-AJKLMN"
    p.export(label, np.concatenate(takes))
    decoded = study["read_audio"](HERE / (label + ".mp3"))
    assert decoded.shape == (72 * SR, 2)
    levels = np.array([q.measure(x) for x in np.split(decoded, 6)])
    print("A J K L M N LUFS / dBTP", levels)
    assert np.ptp(levels[:, 0]) < .25 and levels[:, 1].max() < -1
    for name, x in zip("AJKLMN", np.split(decoded, 6), strict=True):
        single = study["read_audio"](HERE / (name + ".mp3"))
        assert single.shape == (N, 2)
        assert np.corrcoef(single.ravel(), x.ravel())[0, 1] > .999


if __name__ == "__main__":
    main()
