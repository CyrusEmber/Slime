"""Ten short piano hooks, twelve quarter-note beats each. Run from the project root."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("themes", HERE.parent / "long-themes-01" / "render.py")
bank = module_from_spec(spec)
spec.loader.exec_module(bank)
keys, mido, PPQ, SR = bank.keys, bank.mido, bank.PPQ, bank.SR
keys.HERE = HERE
SLOT = 7

# Durations are in eighths. / adds a lower piano note; * detaches a note.
# The bass and melody have independent phrasing. Bars mark the meter.
SCORES = {
    # Two pickup notes into a long ninth; answer in a lower register.
    "01": ("D", "4/4",
        "A4:1:54 D5:1:64 E5/B4:4:75 F#5:1:68 E5:1:59 | "
        "B4:3:66 A4:1:54 D5/F#4:4:72 | B4:1:59 A4:1:55 F#4:6:62",
        "G2:3 D3:2 B3:3 | B2:3 F#3:2 A3:3 | D3:2 A3:6"),
    # Minor waltz, curling semitone then a leading tone into the upper tonic.
    "02": ("Em", "3/4",
        "B4:3:70 C5:1:54 B4:2:62 | G4/E4:4:64 E4:2:52 | "
        "F#4:1:56 G4:1:62 B4:2:67 D#5:2:72 | E5/G4:6:68",
        "E3:2 B3:4 | C3:2 G3:4 | B2:2 F#3:2 A3:2 | E3:2 B3:4"),
    # Repeated notes spring off a rest, then the second group arrives early.
    "03": ("Bb", "4/4",
        "r:1 F4*:1:56 F4*:1:61 F4:1:66 D5/Bb4:3:77 C5*:1:53 | "
        "r:1 C5*:1:59 C5:1:62 A4:3:69 F4:2:54 | Bb4/D4:6:67 r:2",
        "Bb2*:2 F3*:2 D4:3 r:1 | F2*:2 C3*:2 A3:4 | Bb2:2 F3:6"),
    # A high sustained note against the raised fourth in the bass figure.
    "04": ("C", "3/4",
        "G5/E5:6:70 | F#5:1:61 E5:1:55 B4:4:66 | "
        "D5:1:57 E5:1:63 A5:3:76 G5:1:58 | E5/B4:6:63",
        "C3:2 G3:2 B3:2 | D3:2 A3:2 F#4:2 | C3:3 G3:3 | C3:2 G3:4"),
    # F major: two sighs, the second over borrowed B-flat minor.
    "05": ("F", "4/4",
        "C5:2:62 A4/F4:3:68 G4:1:53 F4:2:57 | "
        "C5:2:64 Ab4/F4:3:67 G4:1:51 F4:2:54 | E4:1:51 G4:1:55 F4:6:58",
        "F2:3 C3:2 A3:3 | Bb2:3 F3:2 Db4:3 | C3:2 F2:3 C3:3"),
    # Compound pulse, a Dorian sixth and a low answer.
    "06": ("Dm", "6/8",
        "D4*:1:60 A4:2:72 C5:2:68 A4:1:55 | B4:3:73 G4:3:58 | "
        "D4*:1:57 A4:2:68 D5/A4:2:78 C5:1:60 | A4/F4:6:65",
        "D3:3 A3:3 | G2:3 D3:3 | D3:3 A3:3 | D3:3 F3:3"),
    # Echo a falling fifth one octave down, then put the two registers together.
    "07": ("A", "4/4",
        "E6*:1:68 A5:4:63 r:1 E5*:1:54 A4:1:55 | "
        "C#5:2:60 E5:1:63 B5/G#5:4:71 A5:1:57 | E5/C#5:6:63 r:2",
        "A2:3 E3:2 C#4:3 | E3:3 B3:2 G#3:3 | A2:3 E3:5"),
    # Start below the octave leap; delay resolution through the third bar.
    "08": ("F#m", "3/4",
        "F#4:2:55 F#5/C#5:4:77 | E5:3:64 C#5:1:57 A4:2:61 | "
        "B4:3:64 C#5:1:58 E#5:2:69 | F#5/A4:6:71",
        "D3:2 A3:4 | A2:2 E3:4 | C#3:2 G#3:2 B3:2 | F#2:2 C#3:2 A3:2"),
    # 3+3+2 accents; a quick blues inflection on the second entrance.
    "09": ("C", "4/4",
        "E4:3:66 G4*:3:71 C5*:2:75 | Eb5:0.5:54 E5/C5:2.5:75 D5*:3:65 A4:2:56 | "
        "G4:1:62 E4:1:54 C4:6:60",
        "C3*:3 G3*:3 E3*:2 | F2:3 C3:3 G2:2 | C3:2 G3:6"),
    # Carry the high D through the bar line; a quiet pickup brings it home.
    "10": ("G", "4/4",
        "B4:2:62 A4:1:54 G4:1:57 D5/B4:6:73 "
        "E5:1:62 G5/D5:3:77 F#5:1:63 D5:1:55 | B4:2:61 A4:1:52 G4:5:60",
        "G2:3 D3:3 B3:2 | C3:3 G3:3 D3:2 | G2:3 D3:2 B3:3"),
}


def parse(line, left=False):
    clock = 0
    for part in line.split():
        if part == "|":
            continue
        name, duration, *level = part.split(":")
        ticks = round(float(duration)*PPQ/2)
        if name != "r":
            velocity = (47 if clock % (PPQ*2) == 0 else 38) if left else int(level[0])
            gate = round(ticks*.57) if "*" in name else ticks - (28 if left else 9)
            for i, key in enumerate(name.rstrip("*").split("/")):
                yield clock+8*i, clock+gate, bank.pitch(key), velocity-16*i
        clock += ticks
    assert clock == 12*PPQ


def render(label, key, meter, line, bass):
    midi = mido.MidiFile(ticks_per_beat=PPQ)
    track = midi.add_track("Hook "+label)
    num, den = map(int,meter.split("/"))
    track.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(120)))
    track.append(mido.MetaMessage("time_signature", numerator=num, denominator=den))
    track.append(mido.MetaMessage("key_signature", key=key))
    melody = bank.play(parse(line),track)
    low = bank.play(parse(bass,True),midi.add_track("Left"))
    for tr in midi.tracks:
        tr[-1].time -= (33-12)*PPQ
        assert tr[-1].time >= 0
    midi.save(HERE / (label+".mid"))
    mix = keys.small_room((melody + .80*low)[:SLOT*SR].copy())
    mix[-SR:] *= np.linspace(1,0,SR)[:,None]**2
    rms = np.sqrt(np.mean(mix**2))
    assert np.isfinite(rms) and rms > .01
    return mix / rms


if __name__ == "__main__":
    takes = {k:render(k,*s) for k,s in SCORES.items()}
    gain = .84 / max(abs(t).max() for t in takes.values())
    for name, take in takes.items():
        take *= gain
        keys.export(name+".mp3",[take],.13)
    keys.export("10-hooks.mp3",takes.values(),.13)
