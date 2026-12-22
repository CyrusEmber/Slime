"""Keep the first piano study's spark. Compare two ways to answer it."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("piano", HERE.parent / "element-piano-01" / "render.py")
piano = module_from_spec(spec)
spec.loader.exec_module(piano)
piano.HERE = HERE

original = piano.STUDIES["fire"][0]
spark = piano.SPARK
MELODIES = {
    "A": original,
    # After E, lean up a semitone to F. The answer grows quieter as it descends.
    "B": [
        spark,
        "F5+:3:74 E5+:1:62 D5+:1:57 C5:1:49",
        spark,
        "F5+:2:71 E5+:1:58 D5:3:60",
        "D5+:1:55 E5+:1:61 F5+:1:66 A5+:2:75 G5+:1:60",
        "F5+:2:67 E5+:1:59 C5+:2:56 B4:1:46",
        spark,
        "F5+:2:66 E5+:1:53 D5:3:54",
    ],
    # A delayed, lower reply. Give it the foreground for bars five and six.
    "C": [
        spark,
        "r:1 G4*:1:56 A4+:2:68 C5*:1:62 E5*:1:55",
        spark,
        "r:1 G4*:1:56 A4+:2:66 D5:2:62",
        "r:1 C5*:1:60 D5+:2:72 F5*:1:65 A5*:1:61",
        "G5+:2:70 E5+:1:61 C5+:2:56 G4*:1:47",
        spark,
        "r:1 G4*:1:52 A4+:1:61 D5:3:59",
    ],
}


def main():
    takes = []
    for name, bars in MELODIES.items():
        assert all(bars[i] == original[i] for i in (0, 2, 6))
        takes.append(piano.room(piano.play(bars)))
    # One gain for the whole set to keep the opening identical.
    scale = min(.065 / np.sqrt(np.mean(takes[0]**2)), .83 / np.max(np.abs(takes)))
    for name, audio in zip(MELODIES, takes):
        assert np.allclose(audio[:piano.SR * 3 // 2], takes[0][:piano.SR * 3 // 2])
        piano.export(name, audio * scale)
    piano.export("ABC", np.concatenate(takes) * scale)


if __name__ == "__main__":
    main()
