"""Prepare original action takes and seamless movement beds for pack_contacts.gd."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import wave

import imageio_ffmpeg
import numpy as np

RATE = 48000
source, work = map(Path, sys.argv[1:])


def read(path):
    with wave.open(str(path)) as f:
        if f.getsampwidth() != 2:
            raise ValueError(path)
        pcm = np.frombuffer(f.readframes(f.getnframes()), "<i2")
        mono = pcm.reshape(-1, f.getnchannels()).mean(axis=1)
        if f.getframerate() == RATE:
            return mono
        return np.interp(np.arange(0, len(mono), f.getframerate()/RATE), np.arange(len(mono)), mono)


def reel(row):
    path = source / row["file"]
    if hashlib.sha256(path.read_bytes()).hexdigest() != row["sha256"]:
        raise ValueError(path)
    return read(path)


def write(name, samples, rms):
    x = samples - samples.mean()
    x *= min(.72 / abs(x).max(), rms / np.sqrt(np.mean(x*x)))
    with wave.open(str(work / (name + ".wav")), "wb") as f:
        f.setparams((1, 2, RATE, 0, "NONE", ""))
        f.writeframes(np.rint(32767*x).astype("<i2").tobytes())
    if name == "air_rush" or name.startswith("move_"):
        subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(), "-v", "error", "-n",
                        "-i", str(work / (name + ".wav")), "-c:a", "libvorbis",
                        "-q:a", "5", str(work / (name + ".ogg"))], check=True)


def cut(x, start, length, speed=1.0):
    n = round(length * RATE)
    t = np.arange(n) / RATE
    block = x[round(start*RATE):round((start + speed*length)*RATE)+1]
    y = np.interp(speed * t * RATE, np.arange(len(block)), block)
    y -= y.mean()
    return y * np.clip(np.minimum(t/.006, (length-t)/.046), 0, 1)


def takes(name, x, starts, length, speed=1.0):
    for i, start in enumerate(starts):
        write(f"{name}_{i}", cut(x, start, length, speed), .095)


def loop(x, seconds):
    n = round(seconds * RATE)
    overlap = len(x) - n
    alpha = np.linspace(0, np.pi/2, overlap)
    y = x[:n].copy()
    y[:overlap] = x[n:] * np.cos(alpha) + y[:overlap] * np.sin(alpha)
    return y


def texture(material, clips):
    # Short overlapped grains skip the attack so rolling never sounds like footfalls.
    rng = np.random.default_rng(53)
    length = int(1.8 * RATE)
    bed = np.zeros(length)
    for i in range(0, length, 1440):
        x = clips[rng.integers(len(clips))]
        speed = rng.uniform(.56, 1.04)
        start = rng.uniform(.18, .54) * len(x)
        n = min(round(.115*RATE), int((len(x) - start) / speed))
        grain = np.interp(start + speed*np.arange(n), np.arange(len(x)), x)
        grain -= grain.mean()
        grain /= max(2, np.sqrt(np.mean(grain*grain)))
        bed[(i + rng.integers(720) + np.arange(n)) % length] += grain * np.hanning(n)
    write("move_" + material, bed, .105)


recipe = json.loads(Path(__file__).with_name("sources.json").read_text(encoding="utf-8"))
gel, outside = map(reel, recipe["reels"])
takes("guard_brace", gel, [.16, 1.12, 2.03], .235, .76)
takes("guard_block", gel, [4.056, 5.054, 6.037], .196)
takes("guard_release", gel, [9.116, 16.216, 17.207], .267, 1.04)
takes("water_exit", outside, [.135, .605, 2.701], .44, 1.10)
write("air_rush", loop(outside[8*RATE:11*RATE], 2.52), .10)
for i, start in enumerate([12.095, 12.956, 17.14]):
    # Push air under the leading snap, then leave a short decaying slipstream.
    rush = cut(outside, 6.54 + .13*i, .32, 1.30)
    snap = cut(gel, start, .32, .86)
    t = np.arange(len(rush)) / RATE
    envelope = (1 - np.exp(-t/.024)) * np.exp(-t/.092)
    write(f"pounce_{i}", rush / abs(rush).max() * envelope + .24*snap/abs(snap).max(), .105)

for first in sorted(work.glob("bed_*_0.wav")):
    material = first.stem.split("_")[1]
    texture(material, [read(work / f"bed_{material}_{i}.wav") for i in range(3)])
