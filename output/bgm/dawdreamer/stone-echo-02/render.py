"""Stone: compare the existing study with a new backing, then a new tune."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("echo", HERE.parent / "slime-echo-01" / "render.py")
echo = module_from_spec(spec)
spec.loader.exec_module(echo)
p = echo.p
p.HERE = HERE

# The first four notes of slime sit an octave below their original register.
ANSWER = "D3:2:53 A3:1:40 C4:2:48 A3:1:36"
LEFT = [
    ANSWER, "F3:3:46 A3:2:39 r:1",
    ANSWER, "G2:3:48 D3:2:42 r:1",
    "E3:2:51 B3:1:40 D4:2:46 B3:1:36", "C3:3:49 G3:2:38 r:1",
    "A2:2:49 E3:1:38 G3:2:43 E3:1:36", "D3:6:47",
]
INNER = [
    "r:1 F3:4:38 r:1", "r:1 E3:2:33 G3:2:35 r:1",
    "r:1 F3:4:37 r:1", "r:1 B3:3:38 r:2",
    "r:1 G3:4:41 r:1", "r:1 E3:4:38 r:1",
    "r:1 C4:4:35 r:1", "r:1 F3:4:40 r:1",
]
STEP = "A4:3:72 D4*:1:63 r:1 F4*:1:52"
MELODY = [
    STEP, "G4+:1:58 A4+:2:67 C5:2:73 r:1",
    STEP, "G4+:1:60 A4+:1:66 B4+:1:61 G4:2:55 r:1",
    "B4:3:70 E4*:1:57 r:1 G4*:1:57",
    "A4+:1:61 C5+:2:72 E5+:1:76 D5+:1:66 C5:1:58",
    "A4:3:69 E4*:1:59 r:1 G4*:1:52", "F4+:2:61 E4+:1:51 D4:3:54",
]


def main():
    melody = p.room(p.play(echo.STONE))
    # A uses the actual original file so the reference stays independent of this mix.
    original = echo.HERE / "stone.mp3"
    raw = p.ffmpeg("-i", str(original), "-f", "f32le", "-")
    reference = np.frombuffer(raw, "<f4").reshape(-1, 2)
    assert reference.shape == melody.shape
    low = [[(0, key, .39)] for key in (38, 48, 38, 43, 40, 48, 45, 38)]
    low[1] = []
    backing = p.room(p.play(LEFT, True) + p.play(INNER, True)) + echo.strings("stone", low)
    b = melody + backing
    c = p.room(p.play(MELODY)) + backing
    assert np.allclose(b - melody, c - p.room(p.play(MELODY)))
    b, c = echo.level(b), echo.level(c)
    p.export("B", b)
    p.export("C", c)
    p.export("ABC", np.concatenate([reference, b, c]))


if __name__ == "__main__":
    main()
