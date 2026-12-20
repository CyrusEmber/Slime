"""Render the slime's dry one-shots and their Godot variation pools (NumPy)."""

import argparse
import wave
from pathlib import Path

import numpy as np

SR = 44100
OUT = Path(__file__).parent
TAKES = 3


class Sound:
    def __init__(self, seed, duration):
        self.rng = np.random.default_rng(seed)
        self.samples = np.zeros(round(duration * SR))

    def _layer(self, at, attack, decay):
        """Time in seconds, decay per e-fold. Keep the first sample silent."""
        start = round(at * SR)
        layer = self.samples[start:start + round((attack + 8 * decay) * SR)]
        t = np.arange(len(layer)) / SR
        env = -np.expm1(-t / attack) * np.exp(-t / decay)
        return layer, t, env / env.max()

    def ring(self, at, gain, hz, decay, end_hz=None, glide=.025, attack=.0006):
        layer, t, env = self._layer(at, attack, decay)
        end = hz if end_hz is None else end_hz
        # Integrate the pitch curve so that a quick bend has no phase jump.
        cycles = end * t - (hz - end) * glide * np.expm1(-t / glide)
        layer += gain * env * np.sin(2 * np.pi * cycles)

    def noise(self, at, gain, low, high, attack, decay):
        layer, t, env = self._layer(at, attack, decay)
        n = 1 << (len(t) - 1).bit_length()
        hz = np.fft.rfftfreq(n, 1 / SR)
        band = (1 - np.exp(-(hz / low) ** 2)) * np.exp(-(hz / high) ** 2)
        texture = np.fft.irfft(np.fft.rfft(self.rng.normal(size=n)) * band)[:len(t)]
        layer += gain * env * texture / texture.std()

    def finish(self, jump):
        # Short fades and soft saturation keep individual grit transients in check.
        x = np.tanh(self.samples * 1.35)
        x -= x.mean()
        x[-882:] *= np.linspace(1, 0, 882) ** 2
        x[:12] *= np.linspace(0, 1, 12)
        # Match energy across takes without promoting quiet tails to full scale.
        energy = np.sqrt(np.sum(x * x) / (SR * .1))
        x *= min((.125 if jump else .19) / energy, .56 / np.abs(x).max())
        return x


def gel(s, jump, material):
    u = s.rng.uniform
    pitch = u(.92, 1.07)
    if jump:
        # The seal peels away, then the body springs up into a short vowel.
        s.noise(0, .09, 310, 2450, .002, .021)
        s.ring(0, .34, 175 * pitch, .030, 87, .013)
        s.ring(.013, .40, 130, .047, 530 * pitch, .052, .014)
        s.ring(.016, .12, 297, .035, 1020 * pitch, .050, .010)
        s.noise(.018, .047, 650, 4500, .021, .044)
    else:
        # Broad contact, compression, then a quieter recoil.
        s.noise(0, .15, 110, 1250, .001, .032)
        s.noise(.003, .052, 1300, 5600, .002, .021)
        s.ring(0, .52, 225 * pitch, .052, 70, .017, .002)
        s.ring(.006, .21, 410 * pitch, .035, 155, .022)
        s.ring(u(.050, .077), .14, 155, .032, 325 * pitch, .028, .007)

    if material == "fire":
        s.samples *= .31 if jump else .54
        # On launch the air opens up. On landing it flares, then dies down.
        s.noise(0, .18, 64, 430, .032 if jump else .004, .084)
        s.noise(.012, .091, 280, 1450, .047 if jump else .010, .090)
        s.noise(.053 if jump else 0, .046, 1200, 4300, .042 if jump else .007, .070)
        for _ in range(10):
            at = u(.032, .33)
            s.noise(at, u(.024, .095) * np.exp(-4 * at), 900, 8300, .0001, u(.001, .005))
        return

    water = material == "water"
    if water:
        s.samples *= .65
        s.noise(0, .074, 900, 6200, .006, .042)
        s.noise(.034, .048, 380, 2100, .014, .048)
    # A few large pockets in gel, a spray of progressively smaller ones in water.
    count = (28 if jump else 45) if water else 7
    for _ in range(count):
        at = u(.005, .20 if water else .095)
        hz = 2 ** u(8.1, 11.4 if water else 9.5) * (1 + 2 * at)
        gain = u(.035, .145) * np.exp(-at * 8)
        s.ring(at, gain, hz, u(.005, .018), hz * u(1.25, 1.85), .012)
    if water:
        for at, hz in [(.036, 580), (u(.10, .14), 910), (u(.16, .21), 1330)]:
            s.ring(at, .23 * np.exp(-at * 6), hz * pitch, .022, hz * 1.55, .017)


def mineral(s, jump, material):
    u = s.rng.uniform
    pitch = u(.94, 1.06) * (1.35 if jump else 1)
    s.ring(0, .46, 150 * pitch, .052, 61 * pitch, .011)
    s.noise(0, .22, 55, 430, .001, .041)
    s.noise(.001, .13, 420, 3200, .0003, .019)
    if material == "ice":
        # Inharmonic, slowly dying modes under the initial crack.
        for hz, gain in [(490, .14), (1320, .105), (2220, .07), (3810, .036)]:
            s.ring(.002, gain, hz * pitch, u(.075, .115))
        for _ in range(5):
            at = u(.008, .115)
            s.noise(at, .08, 2300, 10000, .0001, .003)
            s.ring(at, .07, u(1900, 4300), .026)
        return

    if material == "stone":
        # Loose armor plates close a few milliseconds apart.
        if jump:
            s.samples *= .32
            s.noise(.012, .095, 170, 1500, .043, .048)
        gains = (.12, .19, .24) if jump else (.31, .19, .11)
        for at, gain in zip((0, u(.021, .036), u(.057, .082)), gains):
            hz = u(330, 490) * pitch
            s.noise(at, gain * .40, 780, 4600, .0002, .010)
            for ratio in (1, 2.31, 3.87, 5.43):
                s.ring(at, gain / ratio, hz * ratio, .022 / ratio)
    else:
        s.noise(.014, .15, 90, 760, .012, .061)
        s.ring(.012, .20, 185 * pitch, .040)

    # Individual grains skitter and settle after the heavy impact.
    for _ in range(26 if jump else 44):
        at = u(.004, .22)
        gain = u(.035, .17) * np.exp(-at * 9)
        s.noise(at, gain, 870, u(2500, 7200), .0002, u(.001, .006))
        s.ring(at, gain, u(560, 1800), .005)


def write_wav(path, samples):
    with wave.open(str(path), "wb") as w:
        w.setparams((1, 2, SR, 0, "NONE", "not compressed"))
        w.writeframes(np.rint(samples * 32767).astype("<i2").tobytes())


def write_pool(name, files):
    lines = ['[gd_resource type="AudioStreamRandomizer" format=3]', '']
    for i, path in enumerate(files):
        lines.append(f'[ext_resource type="AudioStream" path="res://assets/audio/{path}" id="{i + 1}"]')
    lines += ['', '[resource]', 'random_pitch = 1.03', f'streams_count = {len(files)}']
    for i in range(len(files)):
        lines.append(f'stream_{i}/stream = ExtResource("{i + 1}")')
    (OUT / f"{name}.tres").write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview", type=Path, help="Also write a dry audition WAV outside the game assets")
    args = parser.parse_args()
    preview = np.zeros(8 * SR)
    for index, material in enumerate(("primitive", "water", "fire", "stone", "rock", "ice")):
        for jump in (True, False):
            if jump and material in ("rock", "ice"):
                continue
            name = material + ("_jump" if jump else "_land")
            if material == "primitive":  # Preserve the original WAV paths and UIDs.
                name = "jump" if jump else "squish"
            files = []
            for take in range(TAKES):
                duration = {"ice": .55, "fire": .45}.get(material, .30 if jump else .36)
                sound = Sound(100 * index + 10 * int(jump) + take, duration)
                synth = gel if material in ("primitive", "water", "fire") else mineral
                synth(sound, jump, material)
                samples = sound.finish(jump)
                filename = name + (f"_{take + 1}" if take else "") + ".wav"
                write_wav(OUT / filename, samples)
                files.append(filename)
                if take == 0:
                    start = .15 + 1.45 * index + (0 if jump or index >= 4 else .68)
                    offset = round(start * SR)
                    preview[offset:offset + len(samples)] = samples * (1 if jump else .76)
            write_pool(name, files)
            print(name, len(files), "takes")
    if args.preview:
        write_wav(args.preview, preview)


if __name__ == "__main__":
    main()
