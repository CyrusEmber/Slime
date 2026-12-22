"""One Fire performance, with piano and percussion alternatives. Run from Slime."""
from functools import lru_cache
from importlib.util import module_from_spec, spec_from_file_location
import json
from pathlib import Path
import subprocess

import numpy as np

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("echo", HERE.parent / "slime-echo-01" / "render.py")
echo = module_from_spec(spec)
spec.loader.exec_module(echo)
p, band = echo.p, echo.band
p.HERE = HERE
SR = p.SR

# Concert MIDI pitch, source bar (1-based), position within bar in seconds,
# and attack tuning in cents. Take the clear portion before a change of bow/breath.
TAKES = {
    "violin": {
        69:(16,.05,0), 72:(29,.15,5), 74:(58,.10,3), 76:(36,.86,0),
        77:(60,.19,-10), 79:(36,.13,-6), 81:(54,.23,-9),
    },
    "clarinet": {
        62:(14,.04,-1), 64:(69,.025,9), 65:(51,.035,5), 67:(19,.06,0),
        69:(17,.02,-2), 72:(55,.045,0), 74:(45,.04,0), 76:(46,.04,0),
        77:(67,.065,0),
    },
    "cello": {
        43:(7,.025,0), 45:(69,.11,-4), 48:(25,.265,4),
        50:(58,.40,0), 53:(65,.075,5), 55:(36,.18,-6),
    },
}
CELLO = [
    "D3:2:70 r:1 A2*:1:51 r:1 C3*:1:46", "F3:3:59 C3:2:51 r:1",
    "F3:2:65 r:1 C3*:1:53 r:2", "D3:3:61 A2:2:45 r:1",
    "G2:2:69 r:1 D3:2:54 r:1", "C3:2:63 r:1 G2:2:51 r:1",
    "A2:3:70 E3:2:56 r:1", "D3:2:60 r:1 D3:3:58",
]
REED = [
    "r:1 F4:3:52 r:2", "A4:2:51 r:1 G4*:1:45 A4:2:50",
    "r:1 C5:2:51 A4:2:45 r:1", "F4:2:49 r:1 A4:2:43 r:1",
    "r:6", "r:6", "r:1 G4:2:52 C5:2:51 r:1", "A4:2:45 r:1 F4:3:43",
]


@lru_cache(None)
def source(part):
    folder = "stone-fire-01" if part == "violin" else "stone-fire-03"
    label = "fire" if part == "violin" else part
    path = HERE.parent / folder / (label + "-lead.wav")
    raw = p.ffmpeg("-i", str(path), "-ar", str(SR), "-ac", "1", "-f", "f32le", "-")
    return np.frombuffer(raw, "<f4")


def note(part, key, duration, short, connected):
    # Bar 60 changes bow too early for the sustained F. Use the long D instead.
    root = 74 if part == "violin" and key == 77 and duration > .5 else min(
        TAKES[part], key=lambda n: abs(n - key))
    bar, offset, cents = TAKES[part][root]
    start = round(((bar-1)*1.5 + offset)*SR)
    ratio = 2**((key-root-cents/100)/12)
    gate = duration * (.58 if short else 1.0 if connected else .91)
    release = .055 if short else .074
    t = np.arange(round((gate+release)*SR))/SR
    raw = source(part)[start:start+round((gate+release)*ratio*SR)+2]
    x = np.interp(t*SR*ratio, np.arange(len(raw)), raw)
    attack = .014 if short else .026 if connected else .039
    rise = np.clip(t/attack, 0, 1)
    fall = np.clip((gate+release-t)/release, 0, 1)
    envelope = np.sin(rise*np.pi/2)**2 * np.sin(fall*np.pi/2)**2
    envelope *= np.interp(t/gate, [0,.22,.7,1.2], [.9,1,.91,.63] if short else [.78,.94,1,.81])
    assert np.max(abs(x)) > .0001
    return x * envelope / np.sqrt(np.mean(x*x))


def voice(part, lines, pan):
    mono = np.zeros(p.SLOT)
    for i, line in enumerate(lines):
        step = 0
        for token in line.split():
            name, count, *vel = token.split(":")
            n = int(count)
            if name != "r":
                key = (1+int(name[1]))*12 + "C D EF G A B".index(name[0])
                v = int(vel[0])
                x = note(part, key, n*.25, "*" in name, "+" in name)
                delay = {"violin":.146, "clarinet":.151, "cello":.132}[part] + (64-v)*.00045
                start = round((i*1.5+step*.25+delay)*SR)
                mono[start:start+len(x)] += x*(v/72)**1.52
            step += n
        assert step == 6
    return p.room(mono[:,None]*[1-pan, 1+pan])


def percussion():
    """Damped membrane modes, a fingertip transient and loose pairs of jingles."""
    rng = np.random.default_rng(618)
    out = np.zeros((p.SLOT, 2))
    t = np.arange(round(.45*SR))/SR
    for bar in range(8):
        hits = [(0, 1, "dum"), (3, .56, "tak")]
        if bar in (3, 7):
            hits = [(0, .64, "dum"), (3, .72, "dum")]
        else:
            hits += [(1.98, .38, "ring"), (5, .5, "ring")]
        if bar in (2,5,6):
            hits += [(4.5,.33,"tak")]
        for step, gain, kind in hits:
            start = round((.158+1.5*bar+.25*step+rng.uniform(-.007,.007))*SR)
            noise = rng.normal(size=len(t))
            if kind == "ring":
                x = np.zeros_like(t)
                for delay in (0,.012,.025):
                    dt = np.maximum(t-delay, 0)
                    for freq in rng.uniform(3900,10300,9):
                        x += np.sin(2*np.pi*freq*dt)*np.exp(-dt*rng.uniform(20,55))
                x += 2*np.diff(noise,prepend=0)*np.exp(-t*34)
                x *= .045
                pan = .23
            else:
                f = (146.83 if kind == "dum" else 306)*rng.uniform(.985,1.015)
                phase = 2*np.pi*f*(t+.004*(1-np.exp(-t/.012)))
                x = sum(a*np.sin(r*phase)*np.exp(-t*r*13)
                        for r,a in [(1,1),(1.59,.6),(2.14,.35),(2.65,.19)])
                x += np.convolve(noise,np.ones(6)/6,"same")*np.exp(-t*86)
                if kind == "tak":
                    x *= np.exp(-t*18)
                pan = -.12
            x *= np.minimum(t/.0015,1)*np.minimum((t[-1]-t)/.015,1)
            out[start:start+len(t)] += gain*x[:,None]*[1-pan,1+pan]
    return p.room(out)


def rms(x):
    return np.sqrt(np.mean(x*x))


def measure(data):
    result = subprocess.run([p.FFMPEG, "-hide_banner", "-nostats", "-f", "f32le",
                             "-ar", str(SR), "-ac", "2", "-i", "-", "-af",
                             "loudnorm=print_format=json", "-f", "null", "-"],
                            input=data.astype("<f4").tobytes(), stderr=subprocess.PIPE, check=True)
    msg = result.stderr.decode(errors="replace")
    stats = json.loads(msg[msg.rindex("{"):msg.rindex("}")+1])
    return float(stats["input_i"]), float(stats["input_tp"])


def main():
    melody = band.fire.MELODIES["B"]
    assert all(melody[i] == p.SPARK for i in (0,2,6))
    # Pass the fifth and sixth bars to the clarinet, with violin answering below.
    violin = list(melody)
    violin[4:6] = ["r:3 B4:2:44 r:1", "G4:2:48 r:1 E4:2:42 r:1"]
    reed = list(REED)
    reed[4:6] = melody[4:6]
    replies = band.REPLIES.copy()
    replies[3] = replies[7] = echo.FLICKER
    quartet = (voice("violin", violin, -.10) + voice("clarinet", reed, .17)
               + .76*voice("cello", CELLO, -.05) + .91*echo.strings("fire", replies))
    keys = p.room(sum(p.play(line, left=True) for line in (band.ROOTS,band.INNER,band.UPPER)))
    drums = percussion()
    layers = [np.zeros_like(quartet), keys*rms(quartet)/rms(keys)*.48,
              drums*rms(quartet)/rms(drums)*.245]
    mixes = [quartet + layer for layer in layers]
    levels = np.array([measure(x*.04) for x in mixes])
    target = min(-20.5, min(levels[:,0]-levels[:,1])-2)
    takes, actual = [], []
    for name, mix, (lufs, peak) in zip("ABC", mixes, levels):
        take = mix*.04*10**((target-lufs)/20)
        p.export(name, take)
        raw = p.ffmpeg("-i", str(HERE/(name+".mp3")), "-f", "f32le", "-")
        loudness, tp = measure(np.frombuffer(raw, "<f4"))
        print(name, loudness, "LUFS", tp, "dBTP")
        assert tp < -1
        actual.append(loudness)
        takes.append(take)
    assert max(actual)-min(actual) < .3
    p.export("ABC", np.concatenate(takes))


if __name__ == "__main__":
    main()
