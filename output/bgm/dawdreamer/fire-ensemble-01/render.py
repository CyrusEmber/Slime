"""Fire B: fixed melody, then piano harmony, then six-string banjo."""
from functools import lru_cache
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path
import re

import numpy as np

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("fire", HERE.parent / "fire-piano-02" / "render.py")
fire = module_from_spec(spec)
spec.loader.exec_module(fire)
piano = fire.piano
piano.HERE = HERE
SR = piano.SR

# Left-hand roots and inner voices. Same right hand over Dm7, Fmaj7 and Am7.
ROOTS = ["D3:5:50 r:1", "F3:3:46 C3:2:39 r:1", "F3:5:49 r:1", "D3:5:48 r:1",
         "G2:3:53 D3:3:42", "C3:5:49 r:1", "A2:3:53 E3:2:42 r:1", "D3:6:50"]
INNER = ["F3:5:40 r:1", "A3:3:41 r:1 G3:2:35", "A3:5:40 r:1", "F3:5:39 r:1",
         "B3:3:40 r:1 F3:2:38", "G3:3:42 r:1 E3:2:37", "C4:5:39 r:1", "F3:6:38"]
UPPER = ["r:1 C4:4:35 r:1", "C4:3:38 r:3", "E4:4:39 r:2", "r:1 A3:4:36 r:1",
         "r:2 D4:3:36 r:1", "B3:3:38 r:3", "G3:5:43 r:1", "r:1 A3:5:37"]

# Eighth-note offset, MIDI pitch, touch. Answer the long F and D in bars 2 and 4.
REPLIES = [
    [(3, 57, .62), (4.5, 60, .45)],
    [(1, 57, .76), (2, 60, .64), (3, 65, .56)],
    [(3, 60, .60), (4.5, 57, .43)],
    [(3.5, 53, .64), (4, 57, .77), (5, 62, .58)],
    [(1.5, 55, .54), (4, 62, .60)],
    [(1, 55, .56), (3.5, 60, .67), (4, 64, .47)],
    [(3, 57, .63), (4.5, 60, .48)],
    [(1, 53, .55), (2, 57, .50), (3, 62, .53)],
]


@lru_cache(None)
def ganjo(key):
    folder = piano.PIANO.parent / "ganjo-main"
    for region in (folder / "ganjo.sfz").read_text().split("<region>")[1:]:
        fields = dict(re.findall(r"([a-z_]+)=(.+)", region))
        if int(fields["lokey"]) <= key <= int(fields["hikey"]):
            root = int(fields.get("pitch_keycenter", fields["lokey"]))
            path = folder / fields["sample"].replace(chr(92), "/")
            break
    else:
        raise ValueError(key)
    data = piano.ffmpeg("-i", str(path), "-ar", str(SR), "-ac", "1", "-f", "f32le", "-")
    x = np.frombuffer(data, "<f4")
    onset = np.argmax(abs(x) > .04 * abs(x).max())
    x = x[max(0, onset-140):]
    # Attack tuning for the first take of each key from element-themes-01.
    cents = {53: 49, 55: 60, 57: 10, 60: 43, 61: 42, 63: 0}[root]
    ratio = 2 ** ((key - root - cents / 100) / 12)
    y = np.interp(np.arange(SR) * ratio, np.arange(len(x)), x)
    return y / np.sqrt(np.mean(y[:SR//6]**2))


def plucks():
    track = np.zeros(piano.SLOT)
    for bar, notes in enumerate(REPLIES):
        for offset, key, touch in notes:
            start = round(.157*SR + (bar*6 + offset)*piano.EIGHTH)
            t = np.arange(SR)/SR
            gate = .35 if bar == 7 and key == 62 else .11
            env = np.minimum(1, t/.002) * np.exp(-np.maximum(t-gate, 0)/.09)
            track[start:start+SR] += ganjo(key) * env * touch
    return piano.room(track[:, None] * [.78, 1.16])


def main():
    melody = piano.room(piano.play(fire.MELODIES["B"]))
    harmony = piano.room(sum(piano.play(line, left=True) for line in (ROOTS, INNER, UPPER)))
    banjo = plucks()
    layers = [melody, melody + harmony, melody + harmony + .68 * banjo]
    # Match RMS with a single gain per mix, without compression.
    takes = []
    for name, layer in zip(("solo", "harmony", "ensemble"), layers):
        take = layer * (.058 / np.sqrt(np.mean(layer**2)))
        piano.export(name, take)
        takes.append(take)
    piano.export("compare", np.concatenate(takes))


if __name__ == "__main__":
    main()
