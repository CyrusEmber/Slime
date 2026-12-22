"""Three ways to weave small fragments of slime into eight-bar character studies."""
from functools import lru_cache
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path
import re

import numpy as np

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("ensemble", HERE.parent / "fire-ensemble-01" / "render.py")
band = module_from_spec(spec)
spec.loader.exec_module(band)
p = band.piano
p.HERE = HERE
SR = p.SR

# The two rising turns from bars 5-6, in a new rhythm. Echo them higher later.
WATER = [
    "F4+:2:56 G4+:1:61 A4+:2:72 F4+:1:51",
    "G4+:2:58 A4+:1:64 B4+:2:72 G4+:1:54",
    p.WAVE,
    "A4+:1:62 G4+:1:56 F4+:1:51 E4:2:52 r:1",
    "C5+:2:64 D5+:1:69 E5+:2:76 C5+:1:54",
    "B4+:2:63 C5+:1:65 D5+:2:71 B4+:1:51",
    "A4+:2:62 G4+:1:56 F4+:2:55 E4+:1:48",
    "F4+:2:57 E4+:1:49 D4:3:52",
]
HARP = [
    [50, 57, 60, 65, 60, 57], [43, 50, 59, 62, 59, 50],
    [41, 48, 57, 60, 57, 48], [45, 52, 60, 64, 60, 52],
    [48, 55, 60, 64, 67, 64], [43, 50, 59, 62, 67, 62],
    [50, 57, 60, 65, 60, 57], [50, 57, 65, 69],
]
DROP = "D5*:1:62 A4*:2:80 r:1 C5*:1:56 A4*:1:46"
STONE = [
    DROP, "F4*:1:60 C4*:2:75 r:1 E4*:1:52 r:1",
    DROP, "G4*:1:64 D4:2:72 r:1 F4*:1:56 G4*:1:61",
    "E5*:1:72 B4*:2:80 r:1 D5*:1:61 B4*:1:47",
    "C5*:1:63 G4*:2:73 r:1 E4*:1:56 G4*:1:52",
    DROP, "G4*:1:58 D4:3:66 r:1 D4*:1:40",
]
WEIGHT = [38, 48, 38, 43, 40, 48, 45, 38]
# Bar 7 of slime in half the time. The last D lands on the piano's sustained D.
FLICKER = [(0, 60, .75), (1, 57, .63), (1.5, 55, .53), (2, 53, .67),
           (2.5, 52, .55), (3, 50, .72)]


@lru_cache(None)
def sample(part, key):
    if part == "fire" and key not in (50, 52):
        return band.ganjo(key)
    bank, sfz, folder = {
        "water": ("Harp", "Harp_Normal.sfz", "Samples"),
        "stone": ("Karoryfer.HorsePulse-main", "Programs/modules/forte.sfz", "Samples/f"),
        "fire": ("ganjo-main", "ganjo.sfz", "Common"),
    }[part]
    base = p.PIANO.parent / bank
    for region in (base / sfz).read_text().split("<region>")[1:]:
        fields = dict(re.findall(r"([a-z_]+)=(.+)", region))
        if int(fields.get("pitch_keycenter", fields["lokey"])) != key:
            continue
        if part == "water" and "_v2_" not in fields["sample"]:
            continue
        path = base / folder / Path(fields["sample"].replace(chr(92), "/")).name
        break
    else:
        raise ValueError((part, key))
    data = p.ffmpeg("-i", str(path), "-ar", str(SR), "-ac", "1", "-f", "f32le", "-")
    x = np.frombuffer(data, "<f4")
    x = x[max(0, np.argmax(abs(x) > abs(x).max()*.03)-160):]
    # Measured attack offsets for these specific first takes, in cents.
    cents = {"stone": {38:-22, 40:-57, 43:-109, 45:-32, 48:-93},
             "fire": {50:47, 52:38}, "water": {}}[part].get(key, 0)
    y = np.interp(np.arange(SR)*2**(-cents/1200), np.arange(len(x)), x, right=0)
    return y / np.sqrt(np.mean(y[:SR//6]**2))


def strings(part, bars):
    track = np.zeros(p.SLOT)
    t = np.arange(SR)/SR
    for i, bar in enumerate(bars):
        for at, key, touch in bar:
            start = round(.157*SR + (6*i+at)*p.EIGHTH)
            gate, decay = {"water": (.23, .155), "stone": (.19, .08),
                           "fire": (.29 if key == 50 else .085, .078)}[part]
            env = np.minimum(1, t/.002) * np.exp(-np.maximum(t-gate, 0)/decay)
            env[-960:] *= np.linspace(1, 0, 960)
            track[start:start+SR] += sample(part, key) * env * touch
    return p.room(track[:, None] * ([.78, 1.16] if part == "fire" else [1.09, .91]))


def excerpt(lines):
    return p.room(p.play(lines + ["r:6"]*(8-len(lines))))[:4*SR]


def level(audio):
    return audio * min(.060 / np.sqrt(np.mean(audio**2)), .82 / abs(audio).max())


def main():
    harp = [[(j, key, weight) for j, (key, weight) in
             enumerate(zip(bar, [.61, .38, .32, .44, .32, .27]))] for bar in HARP]
    bass = [[(1, key, .79), (4, key+12, .36)] if key == 38 and i < 7
            else [(1, key, .72)] for i, key in enumerate(WEIGHT)]
    replies = band.REPLIES.copy()
    replies[3] = replies[7] = FLICKER
    b = band.fire.MELODIES["B"]
    assert all(b[i] == p.SPARK for i in (0, 2, 6))
    melodies = [p.room(p.play(notes)) for notes in (WATER, STONE, b)]
    pads = p.room(sum(p.play(line, left=True) for line in (band.ROOTS, band.INNER, band.UPPER)))
    stone_inner = ["r:1 F3:2:44 r:3", "r:1 G3:2:40 r:3", "r:1 F3:2:40 r:3",
                   "r:1 B3:2:44 r:3", "r:1 G3:2:46 r:3", "r:1 E3:2:40 r:3",
                   "r:1 E3:2:45 r:3", "r:1 F3:3:41 r:2"]
    backing = [strings("water", harp), strings("stone", bass) + p.room(p.play(stone_inner, True)),
               pads + .68*strings("fire", replies)]
    mixes = []
    for name, tune, accompaniment in zip(("water", "stone", "fire"), melodies, backing):
        mixes.append(level(tune + accompaniment))
        p.export(name, mixes[-1])
    p.export("together", np.concatenate(mixes))
    p.export("melodies", np.concatenate([level(x) for x in melodies]))
    # Four seconds each, pairing each original with its transformation in isolation.
    pairs = [
        excerpt(["r:1 F4:1:58 G4:1:61 A4:2:72 F4:1:56", "r:1 G4:1:61 A4:1:65 B4:2:73 G4:1:55"]),
        excerpt(WATER[:2]),
        excerpt(["D4*:1:60 A4:2:72 C5:2:68 A4:1:55", "D4*:1:60 A4:2:72 C5:2:68 A4:1:55"]),
        excerpt([DROP, DROP]),
        excerpt(["C5:2:74 A4:1:60 G4:1:54 F4:1:60 E4:1:52", "D4:6:59"]),
        strings("fire", [FLICKER, FLICKER])[:4*SR],
    ]
    p.export("pairs", np.concatenate([level(x) for x in pairs]))


if __name__ == "__main__":
    main()
