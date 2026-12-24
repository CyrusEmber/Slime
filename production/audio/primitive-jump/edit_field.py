"""Render mono one-shots from the exact CC0 MP3s listed beside this file."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import wave

import imageio_ffmpeg
import numpy as np

RATE = 24000
source, output = map(Path, sys.argv[1:])
recordings = {}
for key, info in json.loads(Path(__file__).with_name("field-recordings.json").read_text()).items():
    if key == "suction":  # Only the retired second mix used this take.
        continue
    path = source / (key + ".mp3")
    if hashlib.sha256(path.read_bytes()).hexdigest() != info["sha256"]:
        raise ValueError(f"Unexpected recording: {path}")
    raw = subprocess.check_output([imageio_ffmpeg.get_ffmpeg_exe(), "-v", "error", "-i",
                                   str(path), "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"])
    recordings[key] = np.frombuffer(raw, "<f4")


def cut(name, start, duration, speed, low, high, delay=0):
    # Resample first so the filter frequencies describe the final sound.
    t = np.arange(round(duration * RATE)) / RATE
    src = recordings[name]
    x = np.interp((start + t * speed) * RATE, np.arange(len(src)), src, right=0)
    fade = np.minimum(1, np.minimum(t / .004, (duration - t) / (duration * .31)))
    f = np.fft.rfftfreq(len(t), 1 / RATE)
    band = (1 - np.exp(-(f / low) ** 4)) / (1 + (f / high) ** 6)
    x = np.fft.irfft(np.fft.rfft(x * fade) * band, n=len(t)) * fade
    rms = np.mean(x ** 2) ** .5
    if rms < 1e-6:
        raise ValueError((name, start))
    return np.pad(x / max(rms, np.max(abs(x)) / 7), (round(delay * RATE), 0))


def render(label, index, *layers):
    mix = np.zeros(max(map(len, layers)))
    for layer in layers:
        mix[:len(layer)] += layer
    mix *= min(.115 / np.mean(mix ** 2) ** .5, .78 / np.max(abs(mix)))
    with wave.open(str(output / f"{label}_{index}.wav"), "wb") as stream:
        stream.setparams((1, 2, RATE, 0, "NONE", ""))
        stream.writeframes(np.rint(mix * 32767).astype("<i2").tobytes())


for i in range(3):
    goo = ["goo", "goo2", "goo3"][i]
    splash = f"splash{i+1}"
    ice = f"ice{i+1}"
    steel = f"steel{i+1}"
    peel = [.22, .065, .05][i]
    wet = [.045, .09, .015][i]
    ring = [.045, .045, .085][i]
    crack = [1.31, .68, .16][i]
    grain = [2.77, 3.45, 4.15][i]
    render("grass_lift", i, cut("grass", [.52, 1.45, 2.21][i], .23, 1.07, 450, 9400))
    render("grass_land", i, cut("grass", [.30, 1.22, 3.0][i], .39, 1, 170, 9000))
    render("rock_lift", i, cut("stone", [1.50, 1.89, 2.28][i], .14, 1.08, 380, 6200))
    render("rock_land", i, cut("stone", [2.68, 3.06, .36][i], .26, .83, 70, 5200))
    render("wood_lift", i, cut("wood", [.27, 1.205, 2.18][i], .19, 1, 155, 3900))
    render("wood_land", i, cut("wood", [2.94, 3.89, 4.86][i], .31, .83, 62, 3800))
    render("sand_lift", i, cut("sand", grain + .12, .24, .91, 400, 6700))
    render("sand_land", i, cut("sand", grain, .37, .79, 120, 4700))
    render("dirt_lift", i, cut("dirt", [3.98, 4.8, 5.75][i], .19, 1.04, 300, 6000))
    render("dirt_land", i, cut("dirt", [.27, 1.18, 2.08][i], .32, .82, 95, 5400))
    render("metal_lift", i, cut(steel, ring, .19, .89, 430, 5600))
    render("metal_land", i, cut(steel, ring, .49, .55, 100, 3800))
    render("water_lift", i, cut(splash, wet + .22, .31, 1.14, 240, 8000))
    render("water_land", i, cut(splash, wet, .54, .97, 70, 8000))
    render("soft_lift", i, cut("mud", [1.27, 2.57, 3.32][i], .2, .91, 100, 1150))
    render("soft_land", i, cut("mud", [2.5, 3.25, 4.56][i], .35, .68, 55, 820),
           .68 * cut("stone", [1.50, 1.89, 2.28][i], .28, .58, 48, 260))
    render("gel_lift", i, cut(goo, peel + .075, .26, 1.13, 240, 5400))
    render("gel_land", i, cut(goo, peel, .39, .58, 95, 2600),
           .72 * cut("mud", [4., 1.2, 2.5][i], .32, 1.12, 110, 4200))
    render("ice_lift", i, cut(ice, [.55, .4, .11][i], .19, 1.06, 470, 9000))
    render("ice_land", i, cut(ice, crack, .36, .8, 120, 8200))
