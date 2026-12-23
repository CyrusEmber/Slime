"""Starfire 13, bars 1-8. Local Ganjo rhythm auditions against the album MP3."""
from pathlib import Path
import runpy

import numpy as np


HERE = Path(__file__).resolve().parent
album = runpy.run_path(str(HERE.parent / "fire-13/mix.py"))
first, p, q, study, SR, BAR = (album[k] for k in ("first", "p", "q", "study", "SR", "BAR"))
p.HERE = HERE
N = 8 * BAR

# Each event is (position in eighths, index into the original three pitches,
# duration in eighths, touch). Preserve the harmony and 6/8 pulse.
HOME = [(0, 0, 2, .86), (2, 1, 1, .68), (3, 2, 3, .91)]
SCORES = {
    # Leave the leaps uncovered, then answer in the second half of the bar.
    "B": [
        [(0, 0, 1.5, .82), (3, 2, 1, .72)],
        [(1, 0, 1, .65), (2, 1, .85, .77), (3, 2, 2, .93)],
        [(0, 0, 1, .84), (3.5, 1, .8, .65), (4.5, 2, 1, .78)],
        [(0, 0, 2, .79), (4, 1, .8, .61), (5, 2, 1, .76)],
        [(1, 0, 1, .72), (2, 1, .8, .81), (3, 2, 1.6, .98)],
        [(1, 0, 1.5, .85), (3.5, 1, .9, .7), (4.5, 2, 1, .6)],
        [(0, 0, 1.6, .87), (3, 2, 1.4, .74)],
        [(1, 0, 1, .69), (2, 1, .8, .74), (3, 2, 2.5, .86)],
    ],
    # Anticipate the second beat by a sixteenth. Resolve to the stable cadence.
    "C": [
        [(0, 0, 1, .83), (1.5, 1, .7, .63), (2.5, 2, 2, .97)],
        [(0, 0, 1.4, .79), (2.5, 1, 1.1, .9), (4, 2, 1, .73)],
        [(0, 0, 1, .82), (1.5, 1, .7, .64), (2.5, 2, 2, .96)],
        [(0, 0, 1.5, .83), (2.5, 1, 1.3, .86), (4.5, 2, 1, .72)],
        [(.5, 0, .8, .7), (1.5, 1, .8, .77), (2.5, 2, 2.4, 1)],
        [(.5, 0, 1.4, .82), (2.5, 1, 1.2, .89), (4.5, 2, 1, .72)],
        [(0, 0, 1, .84), (1.5, 1, .7, .68), (2.5, 2, 2, .95)],
        HOME,
    ],
    # Short bursts in the long reed notes, tapering away before the reprise.
    "D": [
        [(0, 0, 1.6, .78), (3, 2, 1.5, .83)],
        [(.5, 0, .5, .56), (1, 1, .5, .72), (1.5, 2, 1.3, .93), (4, 1, 1, .58)],
        [(0, 0, 1.5, .82), (3, 2, 1.3, .77)],
        [(0, 0, 1.8, .8), (3.5, 0, .5, .68), (4, 1, .5, .71), (4.5, 2, 1, .88)],
        [(0, 0, 1, .78), (1.5, 0, .5, .58), (2, 1, .5, .76),
         (2.5, 2, 1, 1), (4, 1, .5, .68), (4.5, 2, .8, .75)],
        [(.5, 0, 1.1, .88), (2.5, 1, .5, .71), (3, 0, .5, .9),
         (3.5, 1, .5, .66), (4, 2, .8, .54)],
        [(0, 0, 2, .8), (3, 2, 1, .84)],
        [(0, 0, 1.5, .83), (3, 1, .5, .68), (3.5, 0, .5, .58), (4, 2, 1.6, .82)],
    ],
}


def play(score):
    assert len(score) == 8
    mono = np.zeros(p.SLOT)
    t = np.arange(SR) / SR
    for j, bar in enumerate(score):
        keys = first["LINE"][j].split()
        end = 0
        for beat, index, duration, touch in bar:
            assert end <= beat < beat + duration <= 6
            end = beat + duration
            k = keys[index]
            key = (int(k[1]) + 1) * 12 + "C D EF G A B".index(k[0])
            start = round(.157 * SR + j * BAR + beat * p.EIGHTH)
            env = np.minimum(t / .002, 1) * np.exp(-np.maximum(t - (duration * .25 - .08), 0) / .075)
            env[-960:] *= np.linspace(1, 0, 960)
            touch *= [1, .92, 1, .88, 1.02, .94, 1, .83][j]
            mono[start:start + SR] += first["sample"](key) * env * touch
    return p.room(mono[:, None] * [.78, 1.16])[:N]


def estimate_gain(master, line):
    # Robust projection in bins where the known, time-aligned Ganjo is strong.
    # Exclude weak bins to limit the effect of the other instruments and codec.
    w = 8192
    def spectrum(x):
        frames = np.lib.stride_tricks.sliding_window_view(x.T, w, axis=1)[:, ::w//2]
        return np.fft.rfft(frames * np.hanning(w))
    x, y = spectrum(master), spectrum(line)
    estimates = []
    for lo, hi in [(70, 500), (500, 3000), (3000, 8000)]:
        band = slice(round(w * lo / SR), round(w * hi / SR))
        for channel in range(2):
            ref = y[channel, :, band]
            mask = abs(ref) > np.quantile(abs(ref), .90)
            estimates.append(np.median((x[channel, :, band][mask] / ref[mask]).real))
    gain = np.median(estimates)
    print("Ganjo gain by band/channel", np.round(estimates, 6))
    assert gain > 0 and np.ptp(estimates) < .01 * gain
    return gain


def export(label, clips, singles=False):
    for x in clips:
        x[:960] *= np.linspace(0, 1, 960)[:, None]
        x[-7200:] *= np.linspace(1, 0, 7200)[:, None]
    stats = [q.measure(x) for x in clips]
    goal = min(-21, min(loud - peak for loud, peak in stats) - 2)
    takes = [x * 10**((goal - loud) / 20) for x, (loud, _) in zip(clips, stats, strict=True)]
    if singles:
        for name, x in zip("ABCD", takes, strict=True):
            p.export(name, x)
    p.export(label, np.concatenate(takes))
    decoded = study["read_audio"](HERE / (label + ".mp3"))
    assert decoded.shape == (48 * SR, 2)
    levels = np.array([q.measure(x) for x in np.split(decoded, 4)])
    print(label, "LUFS / dBTP", levels)
    assert np.ptp(levels[:, 0]) < .25 and levels[:, 1].max() < -1


def main():
    master = study["read_audio"](album["HERE"] / "fire-13.mp3")[:N].astype(float)
    ref = first["line"](False)[:N]
    assert np.max(abs(play([HOME] * 8) - ref)) < 1e-7
    original = ref * estimate_gain(master, ref)
    common = master - original
    target = q.measure(original)[0]
    parts = [original]
    for score in SCORES.values():
        part = play(score)
        parts.append(part * 10**((target - q.measure(part)[0]) / 20))
    assert all(abs(q.measure(x)[0] - target) < .15 for x in parts)
    export("opening-ABCD", [master] + [common + x for x in parts[1:]], True)
    export("banjo-ABCD", parts)


if __name__ == "__main__":
    main()
