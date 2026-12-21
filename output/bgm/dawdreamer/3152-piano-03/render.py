"""3152: the same right hand over two harmonic paths. Run at the Slime root."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("piano", HERE.parent / "3152-piano-01" / "render.py")
piano = module_from_spec(spec)
spec.loader.exec_module(piano)
piano.HERE = HERE
mido = piano.mido
SR, BPM, PPQ, SLOT = piano.RATE, 120, 480, 35

# Pitches in A major, durations in eighths, then touch. The two long E's
# cross into the next harmony. The last bar recalls the opening in miniature.
SCALE = {"5-":64, "6-":66, "7-":68, "1":69, "2":71, "3":73, "4":74,
         "5":76, "6":78, "7":80, "8":81}
SONG = [
    "3:3:72 1:1:57 5:5:77 2:3:65 3:1:63 2:1:58 7-:2:55",
    "3:3:71 1:1:57 5:2:73 5:1:62 6:1:68 5:3:72 3:1:59 2:2:63 1:2:56",
    "2:3:66 6-:1:54 4:3:73 3:1:58 2:2:65 7-:1:53 2:1:60 3:2:68 2:2:60",
    "1:4:65 6-:1:53 5-:1:51 6-:1:54 1:1:58 3:2:67 2:1:57 3:1:62 5:2:71 6:2:74",
    "8:3:81 6:1:64 5:5:75 2:3:62 3:1:63 4:1:66 5:2:72",
    "7:3:78 5:1:65 3:3:70 2:1:57 1:2:65 3:1:60 5:1:66 6:2:76 5:1:66 3:1:58",
    "4:3:71 3:1:60 2:2:64 1:2:59 1:3:63 7-:1:50 1:2:58 2:2:61",
    "3:3:68 1:1:54 5:2:69 2:2:57 1:8:58",
]

# Each voicing is a rolled bass, fifth or third, colour tone and top note.
# The inner line moves back down before the next bass arrives.
CHORDS = {
    "D": (38,45,54,61), "E": (40,47,56,59), "A/C#": (37,45,52,57),
    "F#m": (42,49,57,61), "Bm": (35,42,50,57), "A": (33,40,49,56),
    "A7/C#": (37,45,52,55), "C#m": (37,44,52,59), "Dm": (38,45,53,57),
    "A/E": (40,45,52,57), "E7": (40,47,56,62), "C#m/E": (40,47,56,61),
    "E/G#": (44,47,52,59), "F#m/C#": (37,45,54,57), "C#7": (37,44,53,59),
    "Aend": (33,40,49,57), "F#end": (42,49,54,61),
}
PROGRESSIONS = {
    "A": "D E A/C# F#m Bm E A A7/C# D E7 C#m F#m Bm Dm+E A/E+E7 Aend",
    "B": "F#m C#m/E D A/C# Bm E/G# F#m C#m F#m Bm E A D F#m/C#+C#7 D+E F#end",
}


def right():
    tick = 0
    for pair in SONG:
        for item in pair.split():
            degree, duration, touch = item.split(":")
            end = tick + int(duration) * PPQ // 2
            separated = end in (11*PPQ, 52*PPQ, 64*PPQ)
            yield tick, end - 64 if separated else end + 18, SCALE[degree], int(touch)
            tick = end
        assert tick % (8*PPQ) == 0
    assert tick == 64*PPQ


def left(changes):
    assert len(changes.split()) == 16
    for bar, group in enumerate(changes.split()):
        halves = group.split("+")
        for half, name in enumerate(halves):
            start = (8*bar+4*half) * PPQ // 2
            stop = start + 4*PPQ//len(halves)
            pattern = [(0,0,53), (1,1,39), (2,2,44), (3,3,48), (5,2,39), (6,1,36)]
            if bar in (1, 3, 5, 7, 9, 11):
                pattern = [(0,0,51), (1,1,38), (2,2,45), (4,3,46), (5,2,39), (7,1,36)]
            if len(halves) == 2:
                pattern = [(0,0,48), (1,1,37), (2,2,43), (2.08,3,39)]
            if bar == 15:
                pattern = [(0,0,49), (1,1,39), (2,2,42), (3,3,38)]
            pedal = {}
            for eighth, finger, touch in pattern:
                key = CHORDS[name][finger]
                tick = start + round(eighth*PPQ/2) + (0 if finger == 0 else 10)
                if key in pedal:
                    pedal[key][1] = tick - 55
                    yield pedal[key]
                pedal[key] = [tick, stop-30, key, touch + (3 if 8 <= bar < 12 else 0)]
            yield from pedal.values()


def voice(notes, track, bass):
    out = np.zeros((SR*SLOT, 2), np.float32)
    events = []
    seconds = 60 / BPM / PPQ
    for on, off, key, touch in notes:
        events.extend([(on, "note_on", key, touch), (off, "note_off", key, 0)])
        start = round((.15 + on*seconds) * SR)
        gate = (off-on) * seconds
        x = piano.sample(key)[:round((gate+1.35)*SR)]
        t = np.arange(len(x)) / SR
        env = np.minimum(1,t/.002) * np.exp(-np.maximum(t-gate,0)/(.14 if bass else .18))
        env *= np.minimum(1,(t[-1]-t)/.05) * (touch/70)**1.6
        out[start:start+len(x)] += x * env[:,None]
    last = 0
    for tick, kind, pitch, velocity in sorted(events):
        track.append(mido.Message(kind, note=pitch, velocity=velocity, time=tick-last))
        last = tick
    track.append(mido.MetaMessage("end_of_track", time=64*PPQ-last))
    return out


def render(label, changes):
    midi = mido.MidiFile(ticks_per_beat=PPQ)
    track = midi.add_track("3152")
    track.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(BPM)))
    track.append(mido.MetaMessage("key_signature", key="A" if label=="A" else "F#m"))
    track.append(mido.MetaMessage("time_signature", numerator=4, denominator=4))
    melody = voice(right(), track, False)
    accompaniment = voice(left(changes), midi.add_track("Left"), True)
    midi.save(HERE / (label + ".mid"))
    audio = piano.small_room(melody + .80 * accompaniment)
    audio[-SR*2:] *= np.linspace(1,0,SR*2)[:,None]**2
    return audio


if __name__ == "__main__":
    pieces = {label: render(label, changes) for label, changes in PROGRESSIONS.items()}
    gain = .84 / max(abs(x).max() for x in pieces.values())
    for label, x in pieces.items():
        x *= gain
        assert np.isfinite(x).all() and abs(x).max() > .1
        piano.export(label + ".mp3", [x], .13)
    piano.export("3152-harmony-AB.mp3", pieces.values(), .13)
