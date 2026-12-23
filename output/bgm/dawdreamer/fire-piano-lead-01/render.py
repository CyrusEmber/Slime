"""Fire B with a piano lead and the established banjo answer, without violin."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("quartet", HERE.parent / "fire-quartet-01" / "render.py")
q = module_from_spec(spec)
spec.loader.exec_module(q)
p, echo, band = q.p, q.echo, q.band
p.HERE = HERE


def main():
    tune = list(band.fire.MELODIES["B"])
    assert all(tune[i] == p.SPARK for i in (0, 2, 6))
    reed = list(q.REED)
    reed[4:6] = tune[4:6]
    tune[4:6] = ["r:3 B4:2:44 r:1", "G4:2:48 r:1 E4:2:42 r:1"]
    replies = band.REPLIES.copy()
    replies[3] = replies[7] = echo.FLICKER
    lead = p.room(p.play(tune))
    voices = (lead + .44*q.voice("clarinet", reed, .17)
              + .35*q.voice("cello", q.CELLO, -.05) + .68*echo.strings("fire", replies))
    keys = p.room(sum(p.play(line, True) for line in (band.ROOTS, band.INNER, band.UPPER)))
    drums = q.percussion()
    mix = .07*(voices + q.rms(voices)*(.45*keys/q.rms(keys) + .20*drums/q.rms(drums)))
    level, _ = q.measure(mix)
    p.export("piano", mix*10**((-20.5-level)/20))
    raw = p.ffmpeg("-i", str(HERE/"piano.mp3"), "-f", "f32le", "-")
    decoded = np.frombuffer(raw, "<f4").reshape(-1, 2)
    level, peak = q.measure(decoded)
    print(level, "LUFS", peak, "dBTP")
    assert abs(level+20.5) < .25 and peak < -1


if __name__ == "__main__":
    main()
