"""3152, second piano session. Run from the project root with Python -B."""
import sys
from pathlib import Path
from importlib.util import module_from_spec, spec_from_file_location

import numpy as np

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("piano01", HERE.parent / "3152-piano-01" / "render.py")
piano = module_from_spec(spec)
spec.loader.exec_module(piano)
piano.HERE = HERE  # Keep the first session intact.
from mido import MidiFile, MetaMessage, Message, bpm2tempo

SR, PPQ, BPM = piano.RATE, 480, 120
SLOT = 18
# Pairs of scale degree and duration. 8 = upper tonic, 9 = upper second.
# Lower octave degrees are marked with a minus. Each string is one bar.
HOOK_A = "32 11 53 22"
HOOK_B = "31 11 52 21 31 51 61"
HOOK_C = "34 12 53 23"
PIECES = {
    "A": (8, [
        HOOK_A, "31 21 12 21 31 52",
        HOOK_A, "31 21 12 -62 -52",
        "62 51 33 12", "41 31 22 31 41 52",
        HOOK_A, "31 21 16",
    ]),
    "B": (8, [
        HOOK_B, "83 71 62 52",
        HOOK_B, "53 31 22 12",
        "41 21 62 31 41 61 71", "82 92 81 71 62",
        HOOK_B, "53 21 14",
    ]),
    "C": (12, [
        HOOK_C, "12 -71 -63 -52 -61 13",
        HOOK_C, "12 -71 -63 -52 -61 23",
        "44 32 22 31 13", "-63 12 21 32 41 53",
        HOOK_C, "12 -71 -63 16",
    ]),
}


def phrase(grid, bars):
    pitches = {-5:64, -6:66, -7:68, 1:69, 2:71, 3:73, 4:74, 5:76,
               6:78, 7:80, 8:81, 9:83}
    unit = 4 * PPQ // grid
    for bar, line in enumerate(bars):
        pos = 0
        for item in line.split():
            pitch, length = pitches[int(item[:-1])], int(item[-1])
            weight = (8 if pos == 0 else 5 if pos == grid//2 else 0)
            v = (60, 56, 60, 55, 62, 64, 60, 54)[bar] + weight
            if length >= grid // 4:
                v += 4
            if bar == 7 and pos + length == grid:
                v = 54
            yield (bar * grid + pos) * unit, pitch, length * unit, v
            pos += length
        assert pos == grid, (bar, line)


def play(name, notes):
    midi = MidiFile(ticks_per_beat=PPQ)
    track = midi.add_track(name)
    track.append(MetaMessage("set_tempo", tempo=bpm2tempo(BPM)))
    track.append(MetaMessage("key_signature", key="A"))
    track.append(MetaMessage("time_signature", numerator=4, denominator=4))
    audio = np.zeros((SR * SLOT, 2), dtype=np.float32)
    changes = []
    for i, (tick, pitch, length, v) in enumerate(notes):
        # A slight finger overlap joins notes. Lift at the midpoint and cadence.
        end = tick + length
        extra = -55 if end == 16*PPQ else -120 if i == len(notes)-1 else 23
        changes.extend([(tick, "note_on", pitch, v), (end+extra, "note_off", pitch, 0)])
        start = round(SR * (.12 + tick * 60 / (BPM*PPQ)))
        gate = (length + extra) * 60 / (BPM*PPQ)
        dry = piano.sample(pitch)[:round((gate + 1.15) * SR)]
        t = np.arange(len(dry)) / SR
        release = .145 if i < len(notes)-1 else .21
        env = np.minimum(1, t/.002) * np.exp(-np.maximum(0, t-gate) / release)
        env *= np.minimum(1, (t[-1]-t)/.05) * (v/70)**1.48
        audio[start:start+len(dry)] += dry * env[:, None]
    last = 0
    for tick, kind, pitch, v in sorted(changes):
        track.append(Message(kind, note=pitch, velocity=v, time=tick-last))
        last = tick
    track.append(MetaMessage("end_of_track", time=32*PPQ-last))
    midi.save(HERE / (name + ".mid"))
    take = piano.small_room(audio)
    take[-SR:] *= np.linspace(1, 0, SR)[:, None]**2
    rms = np.sqrt(np.mean(take**2))
    assert np.isfinite(rms) and rms > .01
    return take / rms


if __name__ == "__main__":
    takes = {k: play(k, list(phrase(*parts))) for k, parts in PIECES.items()}
    gain = .84 / max(abs(take).max() for take in takes.values())
    for label, take in takes.items():
        take *= gain
        piano.export(label + ".mp3", [take], .14)
    piano.export("3152-120-A-B-C.mp3", takes.values(), .14)
