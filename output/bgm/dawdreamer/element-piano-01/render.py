"""Three eight-bar piano studies. Run from the project root with Python -B."""
from functools import lru_cache
from pathlib import Path
import subprocess

import imageio_ffmpeg
import numpy as np

HERE = Path(__file__).resolve().parent
PIANO = Path("production/.local/instruments/Salamander")
FFMPEG = imageio_ffmpeg.get_ffmpeg_exe()
SR = 48000
EIGHTH = SR // 4  # 6/8, dotted quarter = 80
SLOT = 14 * SR

# Pitch : eighths : velocity. * short, + connected, r rest. Each row is one bar.
WAVE = "A4+:2:62 B4+:1:66 C5+:2:75 B4+:1:58"
BOUNCE = "A4*:1:66 D4*:2:83 r:1 F4*:1:56 r:1"
SPARK = "A4*:1:64 C5*:1:72 A5:2:84 G5*:1:65 E5*:1:53"
STUDIES = {
    "water": ([
        WAVE,
        "A4+:1:63 G4+:2:55 E4+:1:48 F4+:1:55 G4+:1:60",
        WAVE,
        "A4+:2:62 G4+:1:56 E4:2:53 r:1",
        "C5+:2:70 D5+:1:74 E5+:2:80 D5+:1:67",
        "C5+:1:65 B4+:2:58 A4+:1:57 G4+:1:55 F4+:1:50",
        "A4+:2:61 B4+:1:64 C5+:2:69 A4+:1:55",
        "G4+:1:52 F4+:1:49 E4+:1:45 D4:3:51",
    ], [
        "D3:3:43 A3:3:38", "C3:3:42 G3:3:34",
        "F3:3:40 C4:3:34", "A2:3:39 E3:2:32 r:1",
        "C3:3:45 G3:3:39", "G2:3:43 D3:3:35",
        "F3:3:39 C4:3:32", "D3:6:38",
    ]),
    "stone": ([
        BOUNCE,
        "E4*:1:59 A3*:2:74 r:1 C4*:1:54 r:1",
        BOUNCE,
        "G4*:1:62 D4*:2:77 r:1 E4*:1:56 F4*:1:62",
        "C5*:1:72 F4*:2:84 r:1 A4*:1:62 r:1",
        "B4*:1:66 E4*:2:77 r:1 G4*:1:56 r:1",
        BOUNCE,
        "G4*:1:60 D4:2:72 r:1 D4*:1:40 r:1",
    ], [
        "D2*:3:63 r:3", "A2*:3:55 r:3",
        "D2*:3:61 r:3", "G2*:3:57 r:3",
        "F2*:3:65 r:3", "E2*:3:57 r:3",
        "D2*:3:61 r:3", "D2:3:54 r:3",
    ]),
    "fire": ([
        SPARK,
        "r:1 C5*:1:63 A4*:1:55 E5*:1:75 r:2",
        SPARK,
        "r:1 C5*:1:65 A4*:1:55 D5:2:74 r:1",
        "G4*:1:61 B4*:1:70 G5:2:80 E5*:1:65 C5*:1:54",
        "r:1 A4*:1:62 C5*:1:70 E5*:1:75 r:1 G5*:1:69",
        SPARK,
        "r:1 C5*:1:62 A4*:1:52 D5*:1:79 r:1 D5*:1:42",
    ], [
        "D3*:2:52 r:4", "A2*:2:48 r:2 E3*:1:36 r:1",
        "D3*:2:51 r:4", "D3*:2:45 r:4",
        "C3*:2:53 r:4", "A2*:2:49 r:4",
        "D3*:2:53 r:4", "D3*:2:49 r:4",
    ]),
}


def ffmpeg(*args, data=None):
    return subprocess.check_output([FFMPEG, "-v", "error", *args], input=data)


@lru_cache(None)
def sample(pitch):
    root = round(pitch / 3) * 3
    name = ("C", "Ds", "Fs", "A")[root % 12 // 3] + str(root // 12 - 1)
    raw = ffmpeg("-i", str(PIANO / (name + ".mp3")), "-t", "3", "-ar", str(SR),
                 "-ac", "2", "-f", "f32le", "-")
    x = np.frombuffer(raw, "<f4").reshape(-1, 2)
    onset = np.flatnonzero(abs(x).max(axis=1) > abs(x).max() * .025)[0]
    x = x[max(0, onset - 180):]
    pos = np.arange(SR * 2) * 2 ** ((pitch - root) / 12)
    y = np.column_stack([np.interp(pos, np.arange(len(x)), side) for side in x.T])
    return y / np.sqrt(np.mean(y[:SR // 4] ** 2))


def play(bars, left=False):
    audio = np.zeros((SLOT, 2))
    assert len(bars) == 8
    for bar, line in enumerate(bars):
        beat = 0
        for token in line.split():
            name, count, *level = token.split(":")
            n = int(count)
            if name != "r":
                pitch = 12 * (int(name[1]) + 1) + "C D EF G A B".index(name[0])
                velocity = int(level[0])
                # A soft attack trails the downbeat slightly. Let rising phrases press on.
                delay = 0 if left else (70 - velocity) * .00045
                start = round((.16 + delay) * SR) + (6 * bar + beat) * EIGHTH
                length = n * EIGHTH
                if name.endswith("*"):
                    length = round(length * .49)
                elif name.endswith("+"):
                    length += round(.027 * SR)
                else:
                    length -= round(.042 * SR)
                release = .09 if name.endswith("*") else .21
                y = sample(pitch)[:length + round(release * SR)].copy()
                y[length:] *= np.exp(-6 * np.arange(len(y)-length) / (len(y)-length))[:, None]
                gain = (velocity / 80) ** 1.65 * (.78 if left else 1)
                audio[start:start+len(y)] += gain * y
            beat += n
        assert beat == 6, (bar + 1, line)
    return audio


def room(x):
    # Identical early reflections and short stereo room for all six performances.
    rng = np.random.default_rng(80)
    spectrum = np.fft.rfft(x.mean(axis=1))
    y = x.copy()
    for side in range(2):
        t = np.arange(SR) / SR
        impulse = rng.normal(size=SR) * np.minimum(t / .035, 1) * np.exp(-6*t)
        impulse *= .13 / np.linalg.norm(impulse)
        impulse[round((.022 + side * .006)*SR)] += .09
        y[:, side] += np.fft.irfft(spectrum * np.fft.rfft(impulse, SLOT))
    return y


def export(name, audio):
    assert np.isfinite(audio).all() and abs(audio).max() < .94
    dest = HERE / (name + ".mp3")
    ffmpeg("-y", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-",
           "-c:a", "libmp3lame", "-b:a", "256k", str(dest), data=audio.astype("<f4").tobytes())
    decoded = np.frombuffer(ffmpeg("-i", str(dest), "-f", "f32le", "-"), "<f4").reshape(-1, 2)
    assert decoded.shape == audio.shape and abs(decoded).max() < 1
    assert np.mean((audio - decoded)**2) < .015 * np.mean(audio**2)
    print(name, len(decoded)/SR, "s, peak dBFS", round(20*np.log10(abs(decoded).max()), 1))


def main():
    solos, duets, clips = [], [], {}
    for name, (melody, bass) in STUDIES.items():
        assert melody[0] == melody[2] and melody[0].split()[0].startswith("A4")
        right = play(melody)
        solo, both = room(right), room(right + play(bass, left=True))
        scale = min(.065 / np.sqrt(np.mean(solo**2)), .83 / abs(both).max(), .83 / abs(solo).max())
        solos.append(solo * scale)
        duets.append(both * scale)
        # Keep the same gain, but omit bar three so its pickup cannot leak into the decay.
        clips[name] = room(play(melody[:2] + ["r:6"] * 6))[:4*SR] * scale
        export(name, solos[-1])
        export(name + "-hands", duets[-1])
    export("melodies", np.concatenate(solos))
    export("hands", np.concatenate(duets))
    export("quiz", np.concatenate([clips["fire"], clips["water"], clips["stone"]]))


if __name__ == "__main__":
    main()
