"""A/G/H/I: unchanged, octave, sparks, both. Render from the accepted opening."""
import numpy as np

from mix import BAR, HERE, N, SR, album, estimate_gain, first, p, q, study


def higher(key):
    # Resample a tuned Ganjo note one octave up, low-pass before decimation.
    x = album["m"]["d3"]["note"](key)
    kernel = np.sinc(.45 * np.arange(-32, 33)) * np.hanning(65)
    y = np.convolve(x, kernel / kernel.sum(), mode="same")[::2]
    y[-960:] *= np.linspace(1, 0, 960)
    return np.pad(y / np.sqrt(np.mean(y[:SR//6]**2)), (0, SR - len(y)))


def pluck(line, bar, offset, sample, length, touch):
    start = round(.157 * SR + (bar - 1) * BAR + offset * p.EIGHTH)
    t = np.arange(SR) / SR
    env = np.minimum(t / .002, 1) * np.exp(-np.maximum(t - (length * .25 - .08), 0) / .075)
    env[-960:] *= np.linspace(1, 0, 960)
    line[start:start+SR] += sample * env * touch


def main():
    master = study["read_audio"](album["HERE"] / "fire-13.mp3")[:N].astype(float)
    ref = first["line"](False)[:N]
    gain = estimate_gain(master, ref)
    assert first["LINE"][4] == "G3 B3 D4"
    # Replace just the D4, retaining the other 23 notes and the original room.
    delta = np.zeros(p.SLOT)
    pluck(delta, 5, 3, first["sample"](62), 3, -.91 * 1.02)
    pluck(delta, 5, 3, higher(62), 3, .80 * 1.02)
    octave = gain * p.room(delta[:, None] * [.78, 1.16])[:N]

    # Offbeat A5, D5-A5, E5-G5 in the clarinet's sustained notes and breath.
    flicker = np.zeros(p.SLOT)
    for bar, offset, key, touch in [
        (2, 1.5, 69, .40),
        (4, 3.5, 62, .32), (4, 4, 69, .43),
        (6, 5, 64, .43), (6, 5.5, 67, .30),
    ]:
        pluck(flicker, bar, offset, higher(key), .55, touch)
    sparks = gain * p.room(flicker[:, None] * [1.12, .82])[:N]
    assert np.max(abs(octave[:round(6.90 * SR)])) < 1e-8
    assert np.max(abs(sparks[:2 * SR])) < 1e-8
    takes = np.stack([master, master + octave, master + sparks, master + octave + sparks])
    takes[:, :960] *= np.linspace(0, 1, 960)[:, None]
    takes[:, -7200:] *= np.linspace(1, 0, 7200)[:, None]
    takes *= 10**((-21 - q.measure(takes[0])[0]) / 20)
    assert np.max(abs(takes[3] - takes[2] - (takes[1] - takes[0]))) < 1e-8
    for name, x in zip("GHI", takes[1:], strict=True):
        p.export(name, x)
    p.export("opening-AGHI", np.concatenate(takes))
    decoded = study["read_audio"](HERE / "opening-AGHI.mp3")
    assert decoded.shape == (48 * SR, 2)
    levels = np.array([q.measure(x) for x in np.split(decoded, 4)])
    print("A G H I LUFS / dBTP", levels)
    assert np.ptp(levels[:, 0]) < .25 and levels[:, 1].max() < -1
    for name, x in zip("AGHI", np.split(decoded, 4), strict=True):
        single = study["read_audio"](HERE / (name + ".mp3"))
        assert single.shape == (N, 2)
        assert np.corrcoef(single.ravel(), x.ravel())[0, 1] > .999


if __name__ == "__main__":
    main()
