"""Render menu gestures, inventory, harvest, cultivation, crafting and water movement."""
import os
import shutil

import numpy as np

from make_audio import OUT, SR, TAKES, Sound, write_pool, write_wav
from make_events import knock
from make_world_audio import band, loop

ACTIONS = (
    "ui_open", "ui_close", "ui_select", "ui_accept", "ui_deny",
    "pack_open", "pack_close", "pack_move", "pack_swap", "pack_space", "pack_store",
    "pack_take", "spit", "pick_fruit", "pick_grain", "pick_fungus", "pick_stone",
    "pick_clay", "plant_bed", "sprout", "ripe", "harvest",
    "grind", "pulp", "soak", "blend", "substrate",
)
VARIATIONS = {"pack_move", "pick_fruit", "pick_grain", "pick_fungus", "pick_stone"}


def grit(s, start, width, count, gain, center=3000):
    u = s.rng.uniform
    for _ in range(count):
        hz = center * u(.55, 1.65)
        s.noise(start + width * u(0, 1), gain * u(.3, 1), hz * .24, hz, .0004, u(.002, .009))


def bubbles(s, start, width, count, freq, gain):
    u = s.rng.uniform
    for _ in range(count):
        hz = freq * 2**u(-1, 1)
        s.ring(start + width * u(0, 1), gain * u(.25, 1), hz, u(.007, .019), hz * 1.5, .012)


def gesture(s, name):
    # A felt tap with a short, pitched tail. Opposite actions share an interval.
    notes = {"ui_open": (392, 587), "ui_close": (494, 330), "ui_select": (660,),
             "ui_accept": (440, 554, 880), "ui_deny": (220, 165)}
    for i, hz in enumerate(notes[name]):
        t = i * (.075 if name == "ui_deny" else .047)
        s.ring(t, .39, hz * 1.04, .035, hz, .008, .003)
        s.ring(t, .072, hz * 2.02, .017, attack=.002)
        s.noise(t, .034, 900, 4600, .0004, .007)


def inventory(s, name):
    u = s.rng.uniform
    if name in ("pack_open", "pack_close"):
        opening = name == "pack_open"
        t = .018 if opening else .136
        s.noise(0, .102, 290, 2650, .042, .043)
        grit(s, .02, .114, 18, .074)
        knock(s, t, .25, 240 if opening else 134)
        s.ring(t, .18, 165 if opening else 332, .046, 372 if opening else 110, .033)
    elif name in ("pack_move", "pack_swap"):
        for i in range(2 if name == "pack_swap" else 1):
            knock(s, .061*i, .19, u(340, 380) + 132*i)
            s.noise(.061*i, .05, 620, 4300, .003, .012)
    elif name == "pack_space":
        s.noise(0, .08, 160, 1620, .018, .048)
        for i in range(3):
            s.ring(.032*i, .24/(1+i), 260*2**i, .073, 523*2**i, .034, .013)
    elif name in ("pack_store", "pack_take"):
        take = name == "pack_take"
        s.ring(0, .37, 122 if take else 375, .065, 475 if take else 82, .052, .014)
        s.noise(.02, .063, 130, 1600, .014, .042)
        knock(s, .115, .17, 315 if take else 121)
    else:
        s.ring(0, .36, 135, .046, 541, .041, .008)
        s.noise(.041, .13, 190, 1910, .008, .027)
        bubbles(s, .065, .096, 6, 685, .092)


def gather(s, name):
    u = s.rng.uniform
    if name == "pick_stone":
        for i in range(4):
            knock(s, .032*i, .29/(1+i), u(140, 255))
        grit(s, .005, .09, 22, .099, 4500)
    elif name == "pick_clay":
        s.noise(0, .18, 88, 740, .017, .055)
        grit(s, .002, .112, 24, .12, 1440)
        s.ring(.074, .24, 106, .044, 263, .027)
    else:
        # A dry stem, then the release. Leave room for the existing swallow.
        s.noise(0, .11, 620, 3650, .012, .024)
        if name == "pick_grain":
            grit(s, .002, .136, 44, .104, 6110)
            s.noise(.046, .095, 1000, 6200, .002, .038)
        elif name == "pick_fruit":
            knock(s, .026, .24, u(413, 478))
            s.ring(.041, .36, 295, .018, 780, .011)
            grit(s, .004, .044, 10, .056)
        else:
            s.ring(.015, .324, u(145, 210), .045, 424, .026, .006)
            s.noise(.042, .115, 280, 1160, .002, .019)
            if name == "harvest":
                knock(s, .084, .17, 421)
                s.ring(.11, .13, 784, .07)


def grow(s, name):
    if name == "plant_bed":
        # Soil settling after the placement impacts.
        for t in [.09, .24, .36]:
            s.noise(t, .12, 85, 760, .018, .044)
            grit(s, t, .113, 28, .067, 2600)
    elif name == "sprout":
        grit(s, 0, .12, 32, .07)
        s.ring(.037, .28, 215, .049, 439, .043)
        s.ring(.118, .22, 411, .045, 640, .013)
    else:
        for i, hz in enumerate([523, 784, 988]):
            s.ring(i*.073, .24, hz*.94, .086, hz, .014, .007)
            s.ring(i*.073, .04, hz*2.01, .045)
        grit(s, 0, .17, 13, .038, 5200)


def craft(s, name):
    if name == "soak":
        s.noise(0, .051, 90, 730, .112, .066)
        bubbles(s, .012, .251, 29, 531, .094)
        s.ring(.224, .32, 174, .065, 506, .055, .009)
        return
    for i, t in enumerate([.0, .107, .192]):
        if name in ("grind", "pulp"):
            knock(s, t, .24, 119 + 12*i)
        if name in ("grind", "substrate"):
            s.noise(t, .114, 140, 1070, .013, .035)
            grit(s, t, .093, 23, .084, 4100 if name == "grind" else 1260)
        if name in ("pulp", "blend", "substrate"):
            s.ring(t, .27, 262 if i % 2 else 94, .048, 85 if i % 2 else 313, .03, .014)
            bubbles(s, t, .061, 10 if name == "pulp" else 4, 380, .11)
    s.ring(.293, .15, 382, .058, 523, .014)


def movement(s, below):
    # Uneven overlapping paddle strokes with fine fizz above, muffled eddies below.
    u = s.rng.uniform
    t = np.arange(len(s.samples)) / SR
    swell = np.zeros_like(t)
    at = .07
    while at < t[-1] - .32:
        width = u(.1, .19)
        swell += u(.6, 1.1) * np.exp(-((t - at)/width)**2)
        if below:
            bubbles(s, at, .214, 9, 195, .071)
        else:
            s.noise(at, .067, 220, 1610, .028, .056)
            bubbles(s, at, .217, 15, 734, .051)
            grit(s, at, .233, 35, .036, 4390)
        at += u(.39, .71)
    s.samples += (.018 + .061*swell) * band(s.rng, t, 45 if below else 170, 260 if below else 898)
    if not below:
        s.samples += (.008 + .03*swell) * band(s.rng, t, 609, 5100)


if __name__ == "__main__":
    exe = os.getenv("IMAGEIO_FFMPEG_EXE") or shutil.which("ffmpeg")
    if not exe:
        from imageio_ffmpeg import get_ffmpeg_exe
        exe = get_ffmpeg_exe()
    for index, name in enumerate(ACTIONS):
        render = (gesture if name.startswith("ui_") else inventory if name.startswith("pack_") or name == "spit"
                  else gather if name.startswith("pick_") or name == "harvest"
                  else grow if name in ("plant_bed", "sprout", "ripe") else craft)
        files = []
        for take in range(TAKES if name in VARIATIONS else 1):
            s = Sound(8800 + index*10 + take, .66 if render in (grow, craft) else .37)
            render(s, name)
            file = name + (f"_{take + 1}" if take else "") + ".wav"
            write_wav(OUT / file, s.finish(jump=render in (gesture, inventory)))
            files.append(file)
        if len(files) > 1:
            write_pool(name, files)
    loop(exe, "swim", lambda s: movement(s, False), 7)
    loop(exe, "dive", lambda s: movement(s, True), 9)
