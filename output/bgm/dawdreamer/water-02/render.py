"""Creek to Sea, second take. Two incomplete 06 pickups before the flute entry."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path
import sys

import numpy as np

HERE = Path(__file__).resolve().parent
FIRST = HERE.parent / "water-01"
sys.path.insert(0, str(FIRST))
spec = spec_from_file_location("creek", FIRST / "render.py")
creek = module_from_spec(spec)
spec.loader.exec_module(creek)
SR = creek.SR
creek.piano.HERE = HERE

# First just the short D and rising fifth. Later start on the second
# pulse of bar 40, handing the last A to the flute's rising figure.
PART = dict(creek.PIANO)
PART[3] = "0:62:49:0.6 1:69:56:2"
PART[40] = "0:45:43:4 3:62:54:0.6 4:69:65:2"
PART[41] = "0:38:55:4 0:72:63:2 2:69:49:1 3:57:47:2"


def mix():
    original = creek.premaster()[0]
    gain = min(.091/creek.trio.rms(original), .88/abs(original).max())
    revised = creek.premaster(PART)[0]
    new = original.copy()
    for start, stop in [(3,8), (59,65)]:
        region = slice(start*SR,stop*SR)
        delta = revised[region] - original[region]
        assert abs(delta).max() > .01
        delta[-SR//2:] *= np.linspace(1,0,SR//2)[:,None]
        new[region] += delta
    # Keep the original master level and confirm the whole build and reveal.
    assert np.array_equal(original[65*SR:], new[65*SR:])
    for x in (original, new):
        x *= gain
        x[-3*SR:] *= np.linspace(1,0,3*SR)[:,None]**1.4
    assert np.isfinite(new).all() and abs(new).max() < .95
    for ext, compression in (("mp3",.10), ("ogg",.21)):
        creek.piano.export("creek-to-sea-02."+ext, [new], compression)
    clips = []
    for start, stop in [(0,8), (55,65)]:
        for x in (original, new):
            clip = x[start*SR:stop*SR].copy()
            clip[:SR//5] *= np.linspace(0,1,SR//5)[:,None]
            clip[-SR//2:] *= np.linspace(1,0,SR//2)[:,None]
            clips.append(clip)
    creek.piano.export("compare.mp3",clips,.10)


if __name__ == "__main__":
    mix()
