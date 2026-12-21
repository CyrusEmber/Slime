"""3152, session 04: two right-hand harmonisations over the same left hand."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("session03", HERE.parent / "3152-piano-03" / "render.py")
score = module_from_spec(spec)
spec.loader.exec_module(score)
piano, mido = score.piano, score.mido
piano.HERE = HERE
SR, STEP = score.SR, score.PPQ // 2
TOP = list(score.right())
BASS = list(score.left(score.PROGRESSIONS["A"]))

# Each entry is an eighth-note offset, length and inner pitches in MIDI.
# The upper line retains the original ties and passing notes. The lower
# fingers sometimes move while the fifth finger is holding an E or A.
DUETS = [
    "0:3:69 3:1:66 4:4:66", "0:1:68 1:3:68 4:1:69 5:1:68 6:2:64",
    "0:3:64 3:1:64 4:2:73 6:1:73 7:1:74", "0:3:73 3:1:69 4:2:68 6:2:66",
    "0:3:62 4:3:71 7:1:69", "0:2:68 2:1:64 3:1:68 4:2:64 6:2:68",
    "0:4:64 6:1:62 7:1:64", "0:2:67 2:1:64 3:1:67 4:2:69 6:2:73",
    "0:3:78 3:1:74 4:4:66", "0:1:68 1:3:68 4:1:69 5:1:71 6:2:73",
    "0:3:76 3:1:73 4:3:64 7:1:68", "0:2:66 2:1:69 3:1:73 4:2:69 6:1:73 7:1:69",
    "0:3:71 3:1:69 4:2:66 6:2:66", "0:3:65 4:2:64 6:2:68",
    "0:3:69 3:1:64 4:2:68 6:2:68", "0:8:64",
]

CHORDS = [
    "0:3:66,69 3:1:62,66 4:4:66,69", "0:1:68,71 1:3:64,68 4:2:64 6:2:64",
    "0:3:64,69 3:1:64 4:3:69,73 7:1:69", "0:3:69,73 3:1:66 4:2:64,66 6:2:64,66",
    "0:3:62,66 4:3:66,71 7:1:66", "0:2:64,68 2:2:64 4:2:64,69 6:2:64,68",
    "0:4:61,64 6:2:61", "0:2:64,67 2:2:67 4:2:67,73 6:2:69,73",
    "0:3:74,78 3:1:69,74 4:4:69,74", "0:1:68,74 1:3:64,68 4:2:68 6:2:68,74",
    "0:3:71,76 3:1:68,73 4:3:64,68 7:1:64", "0:2:64,66 2:2:69 4:2:69,73 6:2:69",
    "0:3:66,71 3:1:66,69 4:2:62,66 6:2:62,66", "0:3:62,65 4:2:64 6:2:64,68",
    "0:3:64,69 3:1:64 4:2:68,74 6:2:64,68", "0:8:64 0:2:59 2:6:61",
]


def inner(parts):
    assert len(parts) == 16
    for bar, group in enumerate(parts):
        for cell in group.split():
            offset, length, keys = cell.split(":")
            on = (8*bar + int(offset))*STEP
            off = on + int(length)*STEP - 28
            top = [n for n in TOP if n[0] <= on+20 < n[1]]
            pitch, velocity = top[-1][2:]
            keys = list(map(int, keys.split(",")))
            assert pitch-12 <= min(keys) and max(keys) < pitch
            for j, key in enumerate(keys):
                # Bring out the singing note. Inner notes share its attack
                # but the lower finger of a chord lands slightly later.
                touch = velocity - (12 if len(keys)==1 else 18-3*j)
                if on != top[-1][0]:
                    touch -= 6
                # When the previous melody note becomes a harmony tone,
                # let its key rise before striking it again.
                attack = on + 5 + 7*(len(keys)-1-j)
                for start, end, note, _ in TOP:
                    if key == note and start < on < end:
                        attack = end + 22
                yield attack, off, key, max(36,touch)


def render(label, parts):
    midi = mido.MidiFile(ticks_per_beat=score.PPQ)
    track = midi.add_track("RH melody")
    track.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(score.BPM)))
    track.append(mido.MetaMessage("key_signature", key="A"))
    track.append(mido.MetaMessage("time_signature", numerator=4, denominator=4))
    melody = score.voice(TOP, track, False)
    harmony = score.voice(inner(parts), midi.add_track("RH inner"), False)
    bass = score.voice(BASS, midi.add_track("LH"), True)
    midi.save(HERE / (label + ".mid"))
    return melody, harmony, bass


def finish(x):
    audio = piano.small_room(x)
    audio[-SR*2:] *= np.linspace(1,0,SR*2)[:,None]**2
    rms = np.sqrt(np.mean(audio**2))
    assert .01 < rms < 1
    return audio / rms


if __name__ == "__main__":
    takes = {}
    for name, setting in [("A", DUETS), ("B", CHORDS)]:
        melody, harmony, bass = render(name, setting)
        takes[name] = finish(melody + harmony + .8 * bass)
    takes["B-right"] = finish(melody + harmony)
    takes["original"] = finish(melody + .8 * bass)
    gain = .86 / max(abs(x).max() for x in takes.values())
    for name, take in takes.items():
        take *= gain
        if name != "original":
            piano.export(name + ".mp3", [take], .13)
    piano.export("3152-RH-AB.mp3", [takes["A"], takes["B"]], .13)
    preview = []
    for name in ("original", "A", "B"):
        clip = takes[name][:8*SR].copy()
        clip[-SR//4:] *= np.linspace(1,0,SR//4)[:,None]
        preview.append(clip)
    piano.export("compare.mp3", preview, .13)
