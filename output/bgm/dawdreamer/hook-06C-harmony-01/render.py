"""Reharmonise 06+C, preserving the top line of the selected MIDI exactly."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parent / "hook-06-answers-01" / "C.mid"
spec = spec_from_file_location("themes", HERE.parent / "long-themes-01" / "render.py")
bank = module_from_spec(spec)
spec.loader.exec_module(bank)
keys, mido, SR = bank.keys, bank.mido, bank.SR
keys.HERE = HERE
PPQ = bank.PPQ
BAR = 3 * PPQ

# For each 6/8 bar: low shell on beat one, upper pair on beat two.
# The last three pitches replace only the inner RH notes in bars 3, 4 and 6.
PATHS = {
    # F6 - Cmaj7/E - Dm7 - Bbmaj7 - F - G7 - C6 - F6
    "A": ([
        "F2 C3 A3 E4", "E2 C3 G3 C4", "D2 A2 F3 C4", "Bb2 F3 D3 F3",
        "F2 C3 A3 C4", "G2 D3 F3 B3", "C3 G3 E3 A3", "F2 C3 F3 A3",
    ], "F4 D4 D4"),
    # Open fifths, a rising bass through bars 5-7 and no third in the last D.
    "B": ([
        "C2 G2 E3 G3", "G2 D3 A3 D4", "F2 C3 G3 C4", "C3 G3 D3 G3",
        "F2 C3 G3 C4", "G2 D3 A3 D4", "C3 G3 D3 G3", "D2 A2 E3 A3",
    ], "A4 E4 G4"),
    # D against E-flat. B natural completes the augmented triad in bar 2;
    # the held A becomes the sharp fourth over E-flat in bar 4.
    "C": ([
        "D2 A2 F3 C4", "Eb2 Eb3 G3 B3", "D2 A2 F3 A3", "Eb2 Bb2 G3 D4",
        "F2 C3 A3 E4", "B2 F#3 D3 A3", "A2 E3 G3 C4", "Bb2 F3 E3 A3",
    ], "E4 G4 F#4"),
    # D - C - Bb - A - G in the bass, then a minor cadence.
    "D": ([
        "D3 A3 F3 C4", "C3 G3 E3 B3", "Bb2 F3 D3 A3", "A2 E3 G3 C4",
        "G2 D3 F3 Bb3", "E2 B2 G3 D4", "A2 E3 G3 C#4", "D2 A2 F3 A3",
    ], "F4 E4 G4"),
    # D pedal, Bb - C - A7 - D, with F-sharp under the final tonic.
    "E": ([
        "D2 A2 F#3 A3", "D2 A2 G3 B3", "D2 A2 F#3 A3", "D2 A2 D3 F#3",
        "Bb2 F3 D3 F3", "C3 G3 E3 G3", "A2 E3 G3 C#4", "D2 A2 F#3 A3",
    ], "A4 F#4 E4"),
}


def read_notes(track):
    active, result = {}, []
    tick = 0
    for msg in track:
        tick += msg.time
        if msg.type == "note_on" and msg.velocity:
            assert msg.note not in active
            active[msg.note] = tick, msg.velocity
        elif msg.type in ("note_off", "note_on"):
            on, velocity = active.pop(msg.note)
            result.append((on, tick, msg.note, velocity))
    assert not active
    return sorted(result)


def right(original, harmony):
    # Each lower finger was played eight ticks behind the melody.
    inner = [n for n in original if n[0] % (PPQ//2)]
    assert [n[2] for n in inner] == [69, 65, 67]
    pitches = dict(zip((n[0] for n in inner), map(bank.pitch, harmony.split()), strict=True))
    return [(on, off, pitches.get(on, pitch), v) for on, off, pitch, v in original]


def left(voicings, base):
    assert len(voicings) == 8 and len(base) == 16
    for bar, text in enumerate(voicings):
        root, fifth, low, high = map(bank.pitch, text.split())
        for j, pair in enumerate(((root, fifth), (low, high))):
            on, off, _, v = base[bar*2+j]
            assert on == bar*BAR + j*BAR//2
            assert 0 < pair[1]-pair[0] <= 12
            yield on, off, pair[0], v + (3 if j == 0 else 1)
            yield on+10, off, pair[1], v - (7 if j == 0 else 2)


def render(label, voicings, inner):
    midi = mido.MidiFile(SOURCE)
    assert midi.ticks_per_beat == PPQ
    hands = [right(read_notes(midi.tracks[0]), inner),
             list(left(voicings, read_notes(midi.tracks[1])))]
    audio = np.zeros((13*SR, 2), np.float32)
    for track, notes, scale in zip(midi.tracks, hands, (1., .84), strict=True):
        track[:] = [m for m in track if m.is_meta and m.type != "end_of_track"]
        audio += scale * bank.play(notes, track)[:13*SR]
        track[-1].time = 8*BAR - max(n[1] for n in notes)
    midi.save(HERE / (label+".mid"))
    take = keys.small_room(audio)
    take[-SR:] *= np.linspace(1,0,SR)[:,None]**2
    assert np.isfinite(take).all() and abs(take).max() > .01
    return take


if __name__ == "__main__":
    takes = {k:render(k,*v) for k,v in PATHS.items()}
    gain = .84/max(abs(x).max() for x in takes.values())
    for label, take in takes.items():
        take *= gain
        keys.export(label+".mp3", [take], .13)
    keys.export("06C-A-E.mp3", takes.values(), .13)
