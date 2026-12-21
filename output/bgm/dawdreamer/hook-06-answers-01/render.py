"""Hook 06, unchanged, followed by five four-bar answers. Run at the Slime root."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("hooks", HERE.parent / "hooks-01" / "render.py")
hooks = module_from_spec(spec)
spec.loader.exec_module(hooks)
keys, mido, PPQ, SR = hooks.keys, hooks.mido, hooks.PPQ, hooks.SR
keys.HERE = HERE
KEY, METER, OPENING, LEFT = hooks.SCORES["06"]

# The same eighth-note notation as hooks-01. Each half lasts six seconds.
ANSWERS = {
    # Repeat the call, then turn the fifth back down to low D.
    "A": (
        "D4*:1:60 A4:2:72 C5:2:68 A4:1:55 | G4/B3:3:68 F4:2:57 E4:1:52 | "
        "F4*:1:55 A4:2:66 G4:2:60 E4:1:52 | D4/A3:6:60",
        "D3:3 A3:3 | G2:3 D3:3 | A2:3 C3:3 | D2:3 F3:3",
    ),
    # Continue upward out of the held A. The second three-note run resolves high.
    "B": (
        "B4:1:60 C5:1:65 D5:1:69 F5/C5:2:77 E5:1:61 | D5:3:71 A4:3:56 | "
        "G4:1:54 A4:1:61 B4:1:63 E5:2:73 C5:1:58 | D5/F4:6:68",
        "G2:3 B2:3 | D3:3 F3:3 | C3:3 G3:3 | D3:3 A3:3",
    ),
    # Short offbeat answers, then one longer singing line.
    "C": (
        "r:1 F4*:1:58 G4*:1:62 A4:2:71 F4:1:55 | r:1 G4*:1:58 A4*:1:62 B4/G4:2:73 G4:1:57 | "
        "C5:2:73 A4:1:58 G4:1:62 F4:1:58 E4:1:53 | D4:6:62",
        "F3:3 C4:3 | G3:3 D4:3 | A2:3 C3:3 | D3:3 F3:3",
    ),
    # A borrowed B-flat, two descending sighs and an open F-major ending.
    "D": (
        "D5/Bb4:4:72 C5:1:59 A4:1:53 | G4:3:62 A4:2:59 Bb4:1:63 | "
        "C5:4:68 A4:1:57 G4:1:52 | F4/C4:6:58",
        "Bb2:3 F3:3 | G2:3 D3:3 | C3:3 E3:3 | F2:3 A3:3",
    ),
    # Carry the opening leap up a fifth, then use C-sharp to pull back to D.
    "E": (
        "A4*:1:61 E5:2:73 G5/D5:2:79 E5:1:59 | F5:3:73 D5:3:65 | "
        "A4*:1:56 E5:2:71 D5:1:64 C#5:2:62 | D5/A4:6:68",
        "C3:3 G3:3 | Bb2:3 F3:3 | A2:3 E3:3 | D3:3 F3:3",
    ),
}


def hand(parts, track, left):
    notes = []
    for index, line in enumerate(parts):
        shift = 12*PPQ*index
        for start, end, key, velocity in hooks.parse(line, left):
            notes.append((start+shift, end+shift, key, velocity))
    audio = hooks.bank.play(notes, track)
    track[-1].time = 12*PPQ*len(parts) - max(note[1] for note in notes)
    return audio


def render(label, parts):
    midi = mido.MidiFile(ticks_per_beat=PPQ)
    track = midi.add_track("06 "+label)
    track.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(120)))
    track.append(mido.MetaMessage("time_signature", numerator=6, denominator=8))
    track.append(mido.MetaMessage("key_signature", key=KEY))
    tune, bass = zip(*parts)
    right = hand(tune, track, False)
    left = hand(bass, midi.add_track("Left"), True)
    if len(parts) == 2:
        midi.save(HERE / (label+".mid"))
    length = (6*len(parts)+1)*SR
    audio = keys.small_room((right + .8*left)[:length].copy())
    audio[-SR:] *= np.linspace(1,0,SR)[:,None]**2
    assert np.isfinite(audio).all() and abs(audio).max() > .01
    return audio


if __name__ == "__main__":
    full = {k:render(k, [(OPENING,LEFT), v]) for k,v in ANSWERS.items()}
    solo = [render(k, [v]) for k,v in ANSWERS.items()]
    gain = .84/max(abs(x).max() for x in [*full.values(), *solo])
    for name, take in full.items():
        take *= gain
        keys.export(name+".mp3", [take], .13)
    keys.export("06-A-E.mp3", full.values(), .13)
    keys.export("answers-only.mp3", [take*gain for take in solo], .13)
