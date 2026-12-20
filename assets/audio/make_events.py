"""Generate combat, wildlife, weather and building cues. Uses the island audio helpers."""
import os
import shutil

import numpy as np

from make_audio import OUT, SR, TAKES, Sound, write_pool, write_wav
from make_world_audio import band, loop


def spray(s, start, count, spread):
    u = s.rng.uniform
    for _ in range(count):
        at = start + spread * u(0, 1) ** 2
        hz = 2 ** u(8.5, 11.5)
        s.ring(at, u(.025, .12), hz, u(.005, .017), hz * 1.48, .011)


def knock(s, at, gain, hz):
    s.noise(at, .38 * gain, 130, 1700, .0006, .017)
    for ratio in [1, 1.62, 2.87, 4.35]:
        s.ring(at, gain / ratio, hz * ratio, .046 / ratio)


def event(name, seed):
    s = Sound(seed, .86 if name in ("build", "kiln", "ceramic", "break_wall", "birth") else .46)
    u = s.rng.uniform
    if name == "whip":
        s.noise(0, .11, 80, 950, .055, .043)
        s.noise(.035, .12, 700, 5700, .043, .038)
        s.ring(.024, .21, 240, .074, 62, .074, .039)
        s.noise(.107, .24, 340, 7600, .0004, .012)
        spray(s, .094, 51, .19)
    elif name == "marble":
        s.ring(0, .34, 405, .045, 103, .013)
        s.ring(.008, .23, 328, .040, 1180, .038, .009)
        s.noise(0, .095, 620, 5600, .004, .027)
        spray(s, .01, 15, .08)
    elif name == "water_hit":
        knock(s, 0, .38, u(135, 189))
        s.noise(.005, .14, 550, 5700, .005, .043)
        spray(s, .006, 94, .22)
    elif name == "arrow":
        for i in (1, 2, 3, 5):
            s.ring(0, .26 / i, 255*i, .052, 130*i, .03)
        s.noise(.009, .11, 950, 4700, .006, .046)
        s.ring(.04, .045, 1490, .052, 700, .054, .03)
    elif name == "hurt":
        knock(s, 0, .4, 117)
        s.ring(0, .36, 228, .048, 53, .033)
        s.noise(.012, .14, 125, 1010, .009, .051)
        spray(s, .014, 19, .10)
    elif name == "flee":
        for at in (.0, .047, .153, .216):
            s.noise(at, .20, 280, 4300, .005, .026)
            s.ring(at, .21, 230, .019, 105, .012)
        s.ring(.031, .053, 1140, .023, 1930, .016, .008)
    elif name == "bite":
        for at in (.0, .118, .208):
            for _ in range(10):
                t = at + u(.0, .045)
                s.noise(t, u(.045, .22), 450, 7300, .0003, .003)
                s.ring(t, .11, u(440, 1270), .004)
            knock(s, at, .145, u(225, 340))
    elif name == "birth":
        s.ring(.0, .34, 113, .069, 440, .045, .015)
        spray(s, .048, 24, .18)
        for t, hz in [(.14, 495), (.26, 740)]:
            s.ring(t, .18, hz * .68, .095, hz, .016, .012)
            s.ring(t, .057, 2 * hz, .056, attack=.014)
    elif name == "delivery":
        knock(s, 0, .16, 281)
        s.noise(.009, .096, 740, 5000, .009, .024)
        s.ring(.062, .17, 386, .060, 596, .018, .006)
    elif name == "build":
        for at, hz, gain in [(0, 174, .37), (.09, 225, .24), (.245, 121, .51)]:
            knock(s, at, gain, hz)
        s.noise(.24, .12, 90, 760, .01, .086)
        s.noise(.28, .05, 480, 5500, .014, .048)
    elif name == "kiln":
        knock(s, 0, .27, 194)
        s.noise(.037, .21, 75, 460, .058, .138)
        s.noise(.075, .061, 470, 3500, .099, .105)
        for _ in range(28):
            s.noise(u(.083, .52), .065, 780, 8200, .0002, .003)
    elif name == "ceramic":
        for t, gain in [(0, .83), (.092, .41), (.193, .23)]:
            knock(s, t, .24 * gain, 236)
            for hz in (727, 1237, 2199, 3648):
                s.ring(t, gain * 139 / hz, hz, .118)
    elif name == "break_wall":
        s.noise(0, .27, 39, 710, .003, .125)
        for _ in range(44):
            t = u(.04, .79) ** 2
            knock(s, t, u(.1, .38) * np.exp(-3*t), u(84, 550))
            s.noise(t, .098 * np.exp(-3*t), 610, 6800, .001, .034)
    else:
        raise ValueError(name)
    return s.finish(jump=False)


def weather(s, side, kind):
    t = np.arange(len(s.samples)) / SR
    u = s.rng.uniform
    swell = .68 + .21*np.sin(1.45*t + .3*side) + .10*np.sin(3.1*t)
    if kind == "rain":
        s.samples += swell * (.08*band(s.rng, t, 210, 2150) + .06*band(s.rng, t, 1400, 8600))
        for _ in range(1600):
            at = u(0, t[-1] - .06)
            s.noise(at, u(.014, .16), 900, 6400, .0003, u(.002, .008))
            s.ring(at, u(.02, .076), u(500, 3000), .005)
    elif kind == "wind":
        s.samples += swell**2 * (.095*band(s.rng, t, 52, 331) + .023*band(s.rng, t, 330, 1760))
        s.samples += .022*swell*band(s.rng, t, 365, 525)
    else:
        s.samples += .064*swell*band(s.rng, t, 143, 980)
        for _ in range(330):
            s.noise(u(.001, t[-1] - .07), u(.01, .049), 1900, 6900, .004, .013)


if __name__ == "__main__":
    exe = os.getenv("IMAGEIO_FFMPEG_EXE") or shutil.which("ffmpeg")
    if not exe:
        from imageio_ffmpeg import get_ffmpeg_exe
        exe = get_ffmpeg_exe()
    for i, name in enumerate(("whip", "marble", "water_hit", "arrow", "hurt", "flee", "bite",
                              "birth", "delivery", "build", "kiln", "ceramic", "break_wall")):
        files = []
        for take in range(TAKES if name in ("whip", "water_hit", "bite") else 1):
            file = name + (f"_{take + 1}" if take else "") + ".wav"
            write_wav(OUT / file, event(name, 7200 + i * 10 + take))
            files.append(file)
        if len(files) > 1:
            write_pool(name, files)
    for kind, seconds in [("rain", 11), ("wind", 14), ("snow", 9)]:
        loop(exe, kind, lambda s, side: weather(s, side, kind), seconds, stereo=True)
