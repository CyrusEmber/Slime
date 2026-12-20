"""Render the island and movement sounds with NumPy and FFmpeg (libvorbis)."""

import os
import shutil
import subprocess

import numpy as np

from make_audio import OUT, SR, TAKES, Sound, write_pool, write_wav


def swallow(s, digest):
    # A suction sound closes around the item. Digestion adds a deeper second gulp.
    u = s.rng.uniform
    pitch = u(.92, 1.08)
    s.noise(0, .08, 330, 2800, .025, .032)
    s.ring(.006, .28, 145, .039, 620 * pitch, .052, .015)
    s.ring(.047, .16, 510 * pitch, .024, 920, .016)
    at = u(.080, .104)
    s.ring(at, .43, 455 * pitch, .045, 113, .017, .003)
    s.noise(at, .105, 130, 1400, .002, .024)
    for _ in range(10):
        hz = u(310, 1140)
        s.ring(u(.055, .155), .073, hz, .009, hz * 1.45, .011)
    if digest:
        s.ring(at + .115, .38, 276 * pitch, .056, 82, .034, .011)
        s.noise(at + .116, .082, 105, 760, .016, .031)
        s.ring(at + .172, .15, 165, .036, 410 * pitch, .023, .004)


def splash(s):
    u = s.rng.uniform
    s.noise(0, .21, 60, 580, .010, .096)
    s.noise(.003, .12, 430, 3300, .015, .115)
    s.noise(.015, .07, 1600, 8700, .024, .094)
    s.ring(.008, .25, u(170, 230), .064, 62, .035)
    # The initial sheet breaks into aerated water, then falling droplets.
    for _ in range(270):
        at = u(.13, .82) ** 2
        hz = 2 ** u(7.7, 11.6) * (1 + at)
        gain = u(.025, .13) * np.exp(-4.1 * at)
        s.ring(at, gain, hz, u(.004, .019), hz * u(1.12, 1.55), .014)
        s.noise(at, .55 * gain, 850, 6100, .001, .009)
    for _ in range(13):
        at = u(.25, .75)
        hz = u(600, 2000)
        s.ring(at, .086 * np.exp(-2.7 * at), hz, .015, 1.7 * hz, .016)


def crawl(s):
    u = s.rng.uniform
    at = .012
    while at < len(s.samples) / SR - .30:
        # Uneven contact patches flatten and peel away in a rolling wave.
        s.noise(at, .085, 85, 630, .072, .107)
        s.noise(at + .025, .032, 530, 3250, .048, .082)
        s.ring(at, .062, u(132, 185), .08, 75, .058, .045)
        for _ in range(23):
            hz = u(180, 720)
            s.ring(at + u(.04, .29), u(.017, .057), hz, u(.009, .026),
                   hz * u(1.1, 1.65), .021, .002)
        at += u(.255, .443)


def roll(s):
    u = s.rng.uniform
    at = .01
    while at < len(s.samples) / SR - .18:
        gain = u(.12, .33)
        s.noise(at, gain, 46, 310, .012, .068)
        s.noise(at, gain * .32, 240, 1450, .006, .043)
        s.ring(at, gain * .38, u(127, 176), .035, 85, .021, .009)
        for _ in range(10):
            hit = at + u(0, .11)
            grit = u(.009, .091)
            s.noise(hit, grit, 580, 4900, .0004, .006)
            s.ring(hit, grit, u(410, 1280), .009)
        at += u(.065, .152)


def fire(s):
    u = s.rng.uniform
    length = len(s.samples) / SR
    for at in np.arange(0, length - .35, .32):
        s.noise(at, u(.028, .080), 60, 430, .12, .36)
        s.noise(at, u(.012, .031), 300, 3100, .15, .27)
    for _ in range(135):
        at = u(.02, length - .2)
        gain = .044 + .33 * u(0, 1) ** 4
        s.noise(at, gain, 730, 9400, .00009, u(.001, .006))
        s.ring(at, gain * .7, u(370, 1580), .008)
        for _ in range(s.rng.integers(2, 8)):
            s.noise(at + u(.002, .13), gain * u(.08, .44), 1800, 11000, .0001, .0024)


def surf(s, side):
    # Shared wave fronts, independent foam and slightly offset left/right arrivals.
    t = np.arange(len(s.samples)) / SR
    for at, width in [(-.9, 1.4), (3.7, 1.9), (9.6, 1.65), (15.0, 1.8), (20.2, 1.5)]:
        phase = (t - at - side * .23 * np.cos(at)) / width
        body = np.exp(-phase ** 2)
        foam = np.exp(-((phase - .49) / 1.21) ** 2)
        s.samples += .11 * body * band(s.rng, t, 44, 355)
        s.samples += .065 * foam * band(s.rng, t, 230, 1850)
        s.samples += .045 * foam ** 1.8 * band(s.rng, t, 1150, 7700)
    s.samples += .018 * band(s.rng, t, 90, 2300)


def band(rng, t, low, high):
    hz = np.fft.rfftfreq(len(t), 1 / SR)
    spectrum = np.fft.rfft(rng.normal(size=len(t)))
    x = np.fft.irfft(spectrum * (1 - np.exp(-(hz / low) ** 2)) * np.exp(-(hz / high) ** 2))
    return x / x.std()


def loop(ffmpeg, name, render, seconds, stereo=False):
    channels = []
    for side in (0, 1) if stereo else (0,):
        s = Sound(5000 + seconds * 10 + side, seconds + 1)
        if stereo:
            render(s, side)
        else:
            render(s)
        # Overlap one second at equal power. The seam itself is contiguous audio.
        x = s.samples
        a = np.linspace(0, np.pi / 2, SR)
        x[:SR] = x[:SR] * np.sin(a) + x[-SR:] * np.cos(a)
        channels.append(x[:-SR])
    audio = np.stack(channels, axis=1)
    audio = np.tanh(audio * (.10 / audio.std()))
    audio *= min(1, .75 / np.max(np.abs(audio)))
    subprocess.run([ffmpeg, "-v", "error", "-y", "-f", "f32le", "-ar", str(SR),
                    "-ac", str(len(channels)), "-i", "pipe:0", "-c:a", "libvorbis",
                    "-q:a", "6", "-bitexact", str(OUT / f"{name}.ogg")],
                   input=audio.astype("<f4").tobytes(), check=True)


def main():
    ffmpeg = os.getenv("IMAGEIO_FFMPEG_EXE") or shutil.which("ffmpeg")
    if not ffmpeg:
        from imageio_ffmpeg import get_ffmpeg_exe
        ffmpeg = get_ffmpeg_exe()
    for i, (name, length) in enumerate([("swallow", .34), ("digest", .51), ("splash", .85)]):
        files = []
        for take in range(TAKES):
            s = Sound(6100 + i * 10 + take, length)
            if name == "splash":
                splash(s)
            else:
                swallow(s, name == "digest")
            filename = name + (f"_{take + 1}" if take else "") + ".wav"
            write_wav(OUT / filename, s.finish(jump=False))
            files.append(filename)
        write_pool(name, files)
    loop(ffmpeg, "crawl", crawl, 5)
    loop(ffmpeg, "roll", roll, 4)
    loop(ffmpeg, "campfire", fire, 12)
    loop(ffmpeg, "surf", surf, 20, stereo=True)


if __name__ == "__main__":
    main()
