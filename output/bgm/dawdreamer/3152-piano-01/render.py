"""Five unaccompanied continuations of 3152. Run from the Slime root."""
from functools import lru_cache
from pathlib import Path
import sys

import numpy as np

HERE = Path(__file__).resolve().parent
LIB = Path("production/.local/instruments")
sys.path.append(str(LIB / "python"))
import mido
import soundfile as sf

RATE, BPM, TICKS = 48000, 88, 480
EIGHTH = 30 / BPM
SLOT = 24

# Scale degree : eighths : velocity. 0 is a rest, +/- shift the octave.
# Each line spans two bars. The E5 on beat four carries over the barline.
HEAD = "3:3:68 1:3:57 5:4:73 2:4:58 0:2"
LINES = {
    # A: a four-note answer, then let the last two notes unfurl.
    "A": [
        "5:3:67 3:3:61 2:4:59 1:4:54 0:2",
        "3:3:68 1:3:56 5:3:72 6:1:68 5:2:65 3:3:59 2:1:53",
        "4:3:65 3:1:56 2:2:60 3:2:56 1:7:53 0:1",
    ],
    # B: two small skipping cells. The second time the echo comes in early.
    "B": [
        "1:1:62 2:1:54 3:2:69 0:1 3:1:55 5:2:67 2:1:59 3:1:56 4:2:68 0:1 4:1:55 6:2:69",
        "5:3:73 3:1:54 1:2:62 0:1 1:1:53 2:1:57 3:1:62 5:2:71 6:1:65 5:1:58 3:2:62",
        "1:1:65 2:1:55 3:2:68 0:1 2:1:53 5-:2:60 1:6:62 0:2",
    ],
    # C: sequence the falling third and rising fifth up to a high A.
    "C": [
        "4:3:66 2:3:57 6:4:71 3:3:60 0:1 4:1:58 5:1:63",
        "6:3:72 5:1:60 3:2:61 5:2:70 1+:5:77 7:1:60 6:2:64",
        "5:3:70 3:1:57 4:2:62 2:2:55 3:7:60 0:1",
    ],
    # D: answer below the tonic, then leave the final question hanging.
    "D": [
        "1:3:61 6-:3:56 3:4:66 7-:4:52 0:2",
        "6-:3:60 5-:1:49 3-:4:55 0:2 5-:2:50 6-:2:55 7-:2:57",
        "1:3:64 3:3:59 5:4:67 2:5:52 0:1",
    ],
    # E: carry the 3+3+2 pulse into the six notes of Wanderer.
    "E": [
        "1:3:64 5:3:71 3:2:59 2:3:63 5:3:69 6:2:72",
        "1+:3:75 6:3:65 5:2:62 0:1 3:2:63 2:1:56 1:2:58 2:2:60",
        "3:3:65 1:3:56 5:2:71 2:2:59 1:5:55 0:1",
    ],
}


def score(lines):
    pos = 0
    for line in [HEAD, *lines]:
        for token in line.split():
            degree, length, *velocity = token.split(":")
            n = int(length)
            if degree != "0":
                pitch = (69, 71, 73, 74, 76, 78, 80)[int(degree[0])-1]
                pitch += 12 * (degree.count("+") - degree.count("-"))
                yield pos, pitch, n, int(velocity[0])
            pos += n
        assert pos % 16 == 0
    assert pos == 64


@lru_cache(None)
def sample(pitch):
    root = round(pitch / 3) * 3
    name = ("C", "Ds", "Fs", "A")[root % 12 // 3] + str(root // 12 - 1)
    a, rate = sf.read(LIB / "Salamander" / (name + ".mp3"), always_2d=True)
    level = abs(a).max(axis=1)
    start = max(0, int(np.argmax(level > level.max() * .025)) - 200)
    a = a[start:start + rate * 5]
    a *= .095 / np.sqrt(np.mean(a[:rate // 3] ** 2))
    x = np.arange(4 * RATE) * (rate / RATE) * 2 ** ((pitch-root)/12)
    return np.stack([np.interp(x, np.arange(len(a)), ch) for ch in a.T], axis=1)


def small_room(audio):
    # Quiet stereo early reflections and a diffuse 1.8 s decay.
    rng = np.random.default_rng(3152)
    n = len(audio) + 2 * RATE
    mono = np.fft.rfft(audio.mean(axis=1), n)
    t = np.arange(2 * RATE) / RATE
    for ch in range(2):
        ir = rng.normal(size=len(t)) * np.minimum(1, t / .035) * np.exp(-3.84 * t)
        ir = np.convolve(ir, [.18, .32, .32, .18], mode="same")
        ir *= .17 / np.linalg.norm(ir)
        for ms, weight in [(18, .087), (34, -.066), (51, .045)]:
            ir[round((ms+3*ch) * RATE / 1000)] += weight
        audio[:, ch] += np.fft.irfft(mono * np.fft.rfft(ir, n), n)[:len(audio)]
    return audio


def render(label, notes):
    midi = mido.MidiFile(ticks_per_beat=TICKS)
    track = midi.add_track(label)
    track.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(BPM)))
    track.append(mido.MetaMessage("key_signature", key="A"))
    track.append(mido.MetaMessage("time_signature", numerator=4, denominator=4))
    audio = np.zeros((RATE * SLOT, 2), dtype=np.float32)
    last = 0
    for pos, pitch, n, v in notes:
        gate = .76 if n == 1 else .91 if n == 2 else .97
        tick = pos * TICKS // 2
        hold = round(n * TICKS * gate / 2)
        track.append(mido.Message("note_on", note=pitch, velocity=v, time=tick-last))
        track.append(mido.Message("note_off", note=pitch, velocity=0, time=hold))
        last = tick + hold
        start = round((.16 + pos * EIGHTH) * RATE)
        duration = n * gate * EIGHTH
        a = sample(pitch)[:round((duration + 1.35) * RATE)]
        t = np.arange(len(a)) / RATE
        env = np.minimum(1, t/.003) * np.exp(-np.maximum(t-duration, 0)/.21)
        env *= np.minimum(1, (t[-1]-t)/.05) * (v/70)**1.55
        audio[start:start+len(a)] += a * env[:, None]
    track.append(mido.MetaMessage("end_of_track", time=32*TICKS-last))
    midi.save(HERE / (label + ".mid"))
    take = small_room(audio)
    take[-RATE:] *= np.linspace(1, 0, RATE)[:, None]**2
    return take


def export(name, tracks, compression):
    with sf.SoundFile(HERE / name, "w", RATE, 2, compression_level=compression) as out:
        for track in tracks:
            for i in range(0, len(track), 4096):
                out.write(track[i:i+4096])


if __name__ == "__main__":
    takes = {k: render(k, list(score(lines))) for k, lines in LINES.items()}
    assert all(np.isfinite(x).all() and abs(x).max() > .01 for x in takes.values())
    gain = .82 / max(abs(x).max() for x in takes.values())
    for label, x in takes.items():
        x *= gain
        export(label + ".ogg", [x], .24)
    export("3152-A-E.mp3", takes.values(), .14)
