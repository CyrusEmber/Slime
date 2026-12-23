"""One change to the Fire quartet, then restore piano and light percussion."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("quartet", HERE.parent / "fire-quartet-01" / "render.py")
q = module_from_spec(spec)
spec.loader.exec_module(q)
p, echo, band, SR = q.p, q.echo, q.band, q.SR
p.HERE = HERE


def strings_and_winds():
    melody = band.fire.MELODIES["B"]
    violin = list(melody)
    violin[4:6] = ["r:3 B4:2:44 r:1", "G4:2:48 r:1 E4:2:42 r:1"]
    reed = list(q.REED)
    reed[4:6] = melody[4:6]
    replies = band.REPLIES.copy()
    replies[3] = replies[7] = echo.FLICKER
    return (q.voice("violin", violin, -.10), q.voice("clarinet", reed, .17),
            .76*q.voice("cello", q.CELLO, -.05), .91*echo.strings("fire", replies))


def soften(violin):
    # Broad cut on upper partials, plus a smaller local dip near 2.62 kHz.
    # Leave pitches through the peak of the melody (880 Hz) untouched.
    pad = SR // 4
    buf = np.pad(violin, ((pad, pad), (0, 0)))
    hz = np.fft.rfftfreq(len(buf), 1/SR)
    broad = .5 - .5*np.cos(np.pi*np.clip((hz-950)/1350, 0, 1))
    focus = np.exp(-.5*((hz-2620)/380)**2)
    db = -4.8*broad - 2.8*focus
    gain = 10**(db/20)
    filtered = np.fft.irfft(np.fft.rfft(buf, axis=0)*gain[:, None], axis=0)
    return filtered[pad:-pad]


def upper_power(x):
    blocks = x.reshape(-1, 4800, 2)
    power = abs(np.fft.rfft(blocks*np.hanning(4800)[None,:,None], axis=1))**2
    return power[:,200:500].sum(axis=(1, 2))


def read_mix(path):
    raw = p.ffmpeg("-i", str(path), "-ar", str(SR), "-ac", "2", "-f", "f32le", "-")
    return np.frombuffer(raw, "<f4").reshape(-1, 2).astype(float)


def main():
    a = read_mix(q.HERE/"A.mp3")
    stems = strings_and_winds()
    original = sum(stems)
    correlation = np.corrcoef(a.ravel(), original.ravel())[0,1]
    assert correlation > .99, correlation
    print("2-5 kHz, relative stem power (dB)")
    power = np.array([upper_power(x).sum() for x in stems])
    print(10*np.log10(power/power[0]))
    b = soften(stems[0]) + sum(stems[1:])
    keys = p.room(sum(p.play(line, left=True) for line in (band.ROOTS, band.INNER, band.UPPER)))
    drums = q.percussion()
    c = b + q.rms(b)*(.45*keys/q.rms(keys) + .20*drums/q.rms(drums))
    takes = [a]
    levels = [q.measure(a)[0]]
    for name, mix in (("soft", b), ("full", c)):
        mix = mix*.04
        mix *= 10**((levels[0]-q.measure(mix)[0])/20)
        p.export(name, mix)
        decoded = read_mix(HERE/(name+".mp3"))
        level, peak = q.measure(decoded)
        assert peak < -1
        levels.append(level)
        before, after = upper_power(a), upper_power(decoded)
        print(name, level, "LUFS", peak, "dBTP", "band dB", 10*np.log10(after.sum()/before.sum()))
        peaks = [48, 108]
        print("4.8s and 10.8s, dB change", 10*np.log10(after[peaks]/before[peaks]))
        assert after.sum() < before.sum()
        takes.append(mix)
    assert max(levels)-min(levels) < .25
    p.export("compare", np.concatenate(takes))


if __name__ == "__main__":
    main()
