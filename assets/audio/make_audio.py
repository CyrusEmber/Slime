import math
import struct
import wave
from pathlib import Path

SR = 44100
OUT = Path(__file__).parent


def write_wav(name, samples):
    path = OUT / name
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(
            struct.pack("<h", max(-32767, min(32767, int(s * 32767)))) for s in samples
        ))
    print("wrote", path, "%.2fs" % (len(samples) / SR))


def squish():
    dur = 0.22
    n = int(SR * dur)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        env = math.exp(-t * 18.0)
        f0 = 320.0 * math.exp(-t * 9.0) + 70.0
        phase += 2.0 * math.pi * f0 / SR
        tone = math.sin(phase) * 0.55
        noise = (math.sin(i * 12.9898) * 43758.5453) % 1.0 - 0.5
        out.append((tone + noise * 0.35 * math.exp(-t * 30.0)) * env)
    return out


def blip():
    dur = 0.16
    n = int(SR * dur)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        env = math.exp(-t * 14.0)
        f0 = 420.0 + 380.0 * t
        phase += 2.0 * math.pi * f0 / SR
        out.append(math.sin(phase) * 0.4 * env)
    return out


write_wav("squish.wav", squish())
write_wav("jump.wav", blip())
