"""Five melodic variations on 06+C over the original five left-hand parts."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("harmonies", HERE.parent / "hook-06C-harmony-01" / "render.py")
prev = module_from_spec(spec)
spec.loader.exec_module(prev)
mido, keys, SR, BAR = prev.mido, prev.keys, prev.SR, prev.BAR
keys.HERE = HERE

# Only changed right-hand bars are written out. Units are eighth notes.
# Lower fingers after a slash share an attack. * means a short detached note.
VARIANTS = {
    # Warm: turn around C, descend through the major seventh of Bb,
    # then echo the A-F-D shape over F6.
    "A": {
        2: "B4:2:68 C5:1:61 B4:1:57 G4:2:55",
        4: "A4/D4:3:65 G4:2:57 F4:1:51",
        7: "C5:2:72 A4:1:57 G4:1:62 E4:1:54 G4:1:58",
        8: "A4:2:64 F4:1:54 D4:3:58",
    },
    # Open: carry the second leap past D, leave a breath, then
    # let the two offbeat cells climb back to the high register.
    "B": {
        3: "D4*:1:57 A4:2:68 D5/A4:2:75 E5:1:68",
        4: "G5/E5:3:77 E5:1:61 C5:1:56 r:1",
        5: "r:1 F4*:1:58 G4*:1:62 A4:2:71 C5:1:61",
        6: "r:1 G4*:1:59 A4*:1:64 B4/G4:2:72 D5:1:67",
        7: "E5:2:74 G5:1:77 E5:2:66 D5:1:58",
        8: "D5:6:64",
    },
    # Mysterious: B natural against Eb, a semitone neighbour on A
    # and an unsettled ninth at the end.
    "C": {
        2: "B4:2:69 Eb5:1:60 B4:1:55 G4:2:54",
        4: "A4/G4:3:63 Bb4:1:54 A4:2:57",
        5: "r:1 F4*:1:56 G4*:1:59 A4:2:67 C5:1:52",
        6: "r:1 F#4*:1:56 A4*:1:61 B4/F#4:2:69 D5:1:61",
        7: "C5:2:70 B4:1:59 A4:2:64 G4:1:53",
        8: "D5:2:65 C5:4:56",
    },
    # Sad: hold the descent back, then resolve the leading tone
    # via a falling sigh over the final D minor.
    "D": {
        2: "B4:3:69 A4:1:55 G4:2:56",
        4: "A4/E4:4:63 G4:1:53 E4:1:48",
        5: "r:1 F4:1:55 G4:1:61 Bb4:2:69 A4:1:54",
        7: "C#5:2:69 D5:1:65 C#5:1:56 A4:1:57 E4:1:50",
        8: "F4:2:60 E4:1:51 D4:3:56",
    },
    # Resolute: answer the repeated fifth with two accented upbeats,
    # then land on the upper tonic over a major third.
    "E": {
        2: "B4:2:73 D5:1:69 G4:3:61",
        4: "A4/F#4:3:70 D4*:1:57 A4:2:66",
        5: "r:1 F4*:1:60 G4*:1:65 Bb4:2:74 F4:1:56",
        6: "r:1 G4*:1:61 A4*:1:65 C5:2:75 G4:1:59",
        7: "E5:3:78 C#5:1:63 D5:1:68 E5:1:71",
        8: "D5/F#4:6:76",
    },
}


def phrase(original, replacements):
    notes = [n for n in original if 1+n[0]//BAR not in replacements]
    for bar, text in replacements.items():
        tick = (bar-1)*BAR
        for token in text.split():
            name, count, *level = token.split(":")
            length = int(count)*prev.PPQ//2
            if name != "r":
                hold = round(.57*length) if "*" in name else length-9
                for i, key in enumerate(name.rstrip("*").split("/")):
                    notes.append((tick+8*i, tick+hold, prev.bank.pitch(key), int(level[0])-16*i))
            tick += length
        assert tick == bar*BAR
    return sorted(notes)


def voice(notes, track):
    track[:] = [m for m in track if m.is_meta and m.type != "end_of_track"]
    audio = prev.bank.play(notes, track)[:13*SR]
    track[-1].time = 8*BAR - max(n[1] for n in notes)
    return audio


def take(label):
    midi = mido.MidiFile(prev.HERE / (label+".mid"))
    rh, lh = midi.tracks
    original = prev.read_notes(rh)
    variation = phrase(original, VARIANTS[label])
    bass = .84 * voice(prev.read_notes(lh), mido.MidiTrack())

    def mix(notes):
        x = keys.small_room(voice(notes, rh) + bass)
        x[-SR:] *= np.linspace(1,0,SR)[:,None]**2
        assert np.isfinite(x).all() and abs(x).max() > .01
        return x

    before = mix(original)
    after = mix(variation)
    midi.save(HERE / (label+".mid"))
    return before, after


if __name__ == "__main__":
    pairs = {k:take(k) for k in VARIANTS}
    gain = .84 / max(abs(x).max() for pair in pairs.values() for x in pair)
    for label, (old, new) in pairs.items():
        old *= gain
        new *= gain
        keys.export(label+".mp3", [new], .13)
    keys.export("06C-variations.mp3", [new for old,new in pairs.values()], .13)
    keys.export("compare.mp3", [x for pair in pairs.values() for x in pair], .13)
