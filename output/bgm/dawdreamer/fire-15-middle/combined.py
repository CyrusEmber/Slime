"""E: C's handoffs and D's phrasing, played as continuous takes."""
import xml.etree.ElementTree as ET

import numpy as np
from mix import HERE, N, SR, backing, p, q, read, solo
from score import PARTS, events, write


def render():
    for part in PARTS:
        def bars(label):
            return ET.parse(HERE / f"{label}-{part}.musicxml").findall(".//measure")
        for c, e in zip(bars("C"), bars("E"), strict=True):
            assert events({part:c}) == events({part:e})
    x = backing() + solo("E", "violin") + solo("E", "clarinet")
    x[:2400] *= np.linspace(0,1,2400)[:,None]
    x[-5400:] *= np.linspace(1,0,5400)[:,None]
    target = q.measure(read(HERE/"C-relay.mp3"))[0]
    x *= 10**((target-q.measure(x)[0])/20)
    p.export("E-relay-bow",x)
    decoded = read(HERE/"E-relay-bow.mp3")
    loud,peak = q.measure(decoded)
    print("LUFS / dBTP",loud,peak)
    assert decoded.shape == (36*SR,2) and abs(loud-target)<.15 and peak < -1
    assert min(np.split(decoded,3)[i].std() for i in range(3)) > .01


if __name__ == "__main__":
    import sys
    if "--score" in sys.argv:
        write("E")
    else:
        render()
