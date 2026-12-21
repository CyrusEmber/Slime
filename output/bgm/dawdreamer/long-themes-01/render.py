"""Three original eight-bar themes. A single piano, 120 pulses per minute."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("keys", HERE.parent / "3152-piano-01" / "render.py")
keys = module_from_spec(spec)
spec.loader.exec_module(keys)
keys.HERE = HERE
mido, SR = keys.mido, keys.RATE
PPQ, SLOT = 480, 18

# One beat of pickup. Each token gives pitch, length in subdivisions and touch.
# A slash marks a lower finger sounding with the tune. LH notes are sequential.
THEMES = {
    "A": ("D", 2, "A4:1:55 B4:1:61", [
        ("F#5/D5:3:77 E5:1:61 D5:2:66 A4:1:54 B4:1:60", "G2:2 D3:2 B3:4"),
        ("F#5:2:73 E5:1:61 D5:1:56 E5/C#5:3:68 A4:1:51", "A2:2 E3:2 C#4:4"),
        ("B4:3:65 A4:1:54 F#4:2:56 A4:1:55 B4:1:59", "B2:2 F#3:1 D4:3 F#3:2"),
        ("D5:2:68 E5:2:71 F#5/D5:3:75 E5:1:62", "F#2:2 D3:2 A3:3 D3:1"),
        ("A5/F#5/D5:3:81 G5:1:65 F#5:2:71 D5:1:61 B4:1:55", "G2:2 D3:1 B3:3 D4:2"),
        ("A4:2:64 D5:1:58 E5:1:64 F#5:2:72 E5:2:63", "F#2:2 A2:2 D3:2 A3:2"),
        ("B4/G4:3:65 D5:1:59 C#5:2:62 B4:1:54 A4:1:50", "E2:2 B2:2 A2:2 E3:2"),
        ("D5/F#4:8:62", "D2:2 A2:2 D3:4"),
    ]),
    "B": ("Dm", 3, "D5:3:60", [
        ("A4/F4:4:68 Bb4:1:57 A4:1:53 F4:3:60 E4:2:50 F4:1:54", "D3:3 A3:3 D4:6"),
        ("G4:3:61 A4:2:58 C5:1:63 D5/Bb4:5:71 C5:1:56", "Bb2:3 F3:3 Bb3:6"),
        ("A4:4:66 Bb4:1:54 A4:1:51 F4:3:59 G4:2:56 A4:1:58", "A2:3 F3:3 C4:6"),
        ("E4:6:56 E5/C5:4:73 D5:1:61 C5:1:56", "E2:3 C3:3 G3:3 C4:3"),
        ("F5/D5/A4:5:78 E5:1:63 D5:3:68 A4:2:55 D5:1:62", "Bb2:3 F3:3 D4:3 F3:3"),
        ("C5:3:66 Bb4:2:60 A4:1:54 G4:3:62 A4:2:54 Bb4:1:59", "G2:3 D3:3 Bb3:6"),
        ("A4/E4:4:66 Bb4:1:55 A4:1:52 E4:3:54 C#5:3:62", "A2:3 E3:3 G3:3 A3:3"),
        ("D5/F4:12:61", "D2:3 A2:3 D3:6"),
    ]),
    "C": ("G", 2, "D5:2:63", [
        ("B4:1:63 D5:1:60 E5/B4:3:74 D5:1:61 B4:2:65", "C3:2 G3:3 C4:3"),
        ("A4:2:62 G4:1:54 A4:1:57 B4/G4:2:67 D5:2:70", "B2:2 D3:2 G3:4"),
        ("B4:1:62 D5:1:59 E5:3:75 D5:1:59 G5/E5:2:77", "C3:2 G3:3 E4:3"),
        ("F#5:3:72 D5:1:57 A4:2:58 D5:2:66", "D3:2 A3:2 C4:3 A3:1"),
        ("G5:1:72 A5:1:70 B5/G5/D5:3:81 A5:1:64 G5:2:73", "E3:2 B3:3 D4:3"),
        ("E5:3:69 D5:1:57 B4:2:62 G4:2:54", "C3:2 G3:3 E4:3"),
        ("A4:1:59 C5:1:56 D5/A4:3:71 C5:1:60 A4:2:56", "D3:2 A3:3 F#3:3"),
        ("G4:8:62", "G2:2 D3:2 B3:4"),
    ]),
}


def pitch(name):
    pc = {"C":0, "D":2, "E":4, "F":5, "G":7, "A":9, "B":11}[name[0]]
    return 12 * (1 + int(name[-1])) + pc + name.count("#") - name.count("b")


def phrase(line, start, unit, bass=False):
    t = start
    for i, token in enumerate(line.split()):
        name, count, *level = token.split(":")
        dur = int(count)*unit
        vel = (47, 36, 41, 35)[i] if bass else int(level[0])
        for finger, key in enumerate(name.split("/")):
            delay = 8*finger if not bass else 9
            release = -38 if bass or finger else 14
            if t+dur in (17*PPQ, 33*PPQ):
                release = -60
            yield t+delay, t+dur+release, pitch(key), vel if not finger else vel-14-3*finger
        t += dur
    assert t-start == (PPQ if start == 0 else PPQ*4)


def play(notes, track):
    audio = np.zeros((SR*SLOT, 2), dtype=np.float32)
    events = []
    for on, off, key, vel in notes:
        events.extend([(on, "note_on", key, vel), (off, "note_off", key, 0)])
        start = round((.1 + on/(2*PPQ))*SR)
        hold = (off-on)/(2*PPQ)
        x = keys.sample(key)[:min(len(audio)-start, round((hold+1.4)*SR))]
        t = np.arange(len(x))/SR
        decay = .24 if key < 62 else .16
        env = np.minimum(1,t/.002)*np.exp(-np.maximum(0,t-hold)/decay)
        env *= np.minimum(1,(t[-1]-t)/.05)*(vel/70)**1.55
        audio[start:start+len(x)] += x*env[:,None]
    last = 0
    for tick, cmd, key, vel in sorted(events):
        track.append(mido.Message(cmd, note=key, velocity=vel, time=tick-last))
        last = tick
    track.append(mido.MetaMessage("end_of_track", time=33*PPQ-last))
    return audio


def render(label, signature, div, pickup, bars):
    midi = mido.MidiFile(ticks_per_beat=PPQ)
    right = midi.add_track("Melody")
    right.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(120)))
    right.append(mido.MetaMessage("key_signature", key=signature))
    right.append(mido.MetaMessage("time_signature", numerator=4, denominator=4))
    unit = PPQ//div
    rh, lh = list(phrase(pickup, 0, unit)), []
    for bar, (tune, bass) in enumerate(bars):
        start = (bar*4+1)*PPQ
        rh.extend(phrase(tune, start, unit))
        lh.extend(phrase(bass, start, unit, True))
    x = play(rh, right) + .85*play(lh, midi.add_track("Left"))
    midi.save(HERE / (label+".mid"))
    take = keys.small_room(x)
    take[-SR:] *= np.linspace(1,0,SR)[:,None]**2
    rms = np.sqrt(np.mean(take**2))
    assert np.isfinite(rms) and rms > .01
    return take / rms


if __name__ == "__main__":
    takes = {k: render(k,*data) for k,data in THEMES.items()}
    gain = .83/max(abs(x).max() for x in takes.values())
    for k,x in takes.items():
        x *= gain
        keys.export(k+".mp3", [x], .13)
    keys.export("themes-ABC.mp3", takes.values(), .13)
