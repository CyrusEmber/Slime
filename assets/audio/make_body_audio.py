"""Render form changes, charge, impacts, fire, damage and return to life."""
import os
import shutil

import numpy as np

from make_actions import bubbles, grit
from make_audio import OUT, SR, TAKES, Sound, write_pool, write_wav
from make_events import knock
from make_world_audio import band, loop


def transform(s, form):
    # The same elastic intake precedes the different materials locking into place.
    s.ring(0, .23, 86, .085, 320, .10, .021)
    s.noise(.012, .068, 280, 1620, .074, .067)
    if form == "primitive":
        s.ring(.087, .46, 360, .068, 122, .024)
        s.ring(.181, .34, 215, .05, 460, .03)
        bubbles(s, .08, .16, 9, 600, .13)
    elif form == "water":
        s.noise(.064, .13, 400, 5200, .043, .085)
        bubbles(s, .045, .26, 59, 810, .15)
        s.ring(.104, .31, 169, .09, 340, .055)
    elif form == "fire":
        s.noise(.063, .25, 80, 480, .017, .104)
        s.noise(.103, .14, 340, 2800, .027, .08)
        grit(s, .12, .29, 48, .12, 4800)
    elif form in ("stone", "rock"):
        heavy = form == "rock"
        for i, at in enumerate((.055, .119, .165)):
            knock(s, at, .24 + i * .1, (196 - i * 36) * (.65 if heavy else 1.2))
            grit(s, at, .068, 18, .12, 1700 if heavy else 4100)
        s.ring(.17, .44, 174, .108, 57 if heavy else 95, .029)
    elif form == "ice":
        grit(s, .044, .19, 65, .135, 6600)
        for i, hz in enumerate((784, 1175, 1568, 1976, 2349)):
            s.ring(.055 + .031 * i, .21, hz, .093, hz * 1.012)
    else:
        for i, hz in enumerate((196, 294, 392, 588, 784)):
            s.ring(.067 + .038 * i, .25, hz * .965, .174, hz, .04, .012)
            s.ring(.074 + .038 * i, .14, hz + 3, .139, attack=.01)


def impact(s, name):
    u = s.rng.uniform
    scale = u(.88, 1.12)
    if name == "soft_bump":
        s.noise(0, .21, 90, 640, .002, .029)
        s.ring(.002, .46, 268 * scale, .041, 79, .011)
        s.ring(.038, .18, 136, .025, 260 * scale, .026)
        bubbles(s, .01, .049, 7, 445, .092)
    elif name == "tree_fall":
        for at in (0, .032, .055, .104):
            knock(s, at, .42, u(88, 213))
        s.noise(.072, .29, 45, 186, .009, .125)
        s.noise(.091, .083, 630, 3950, .04, .124)
        grit(s, .06, .47, 65, .129, 2500)
    else:
        ice = name == "ice_hit"
        s.noise(0, .33, 135, 2560 if ice else 1060, .0007, .021)
        s.ring(0, .43, 237 * scale, .054, 135 if ice else 70, .011)
        grit(s, .002, .087, 19, .14, 5400 if ice else 2260)
        for hz in ((995, 1750, 2735) if ice else (284, 453, 789)):
            s.ring(.003, .19, hz * scale, .051 if ice else .019)


def one_shot(s, name):
    if name == "charged":
        for at, hz in ((0, 587), (.053, 880)):
            s.ring(at, .27, hz * .92, .059, hz, .009, .003)
            s.ring(at, .075, hz * 2, .034)
        bubbles(s, 0, .055, 5, 1050, .07)
    elif name == "bow_draw":
        for i in range(9):
            at = i * .033
            s.noise(at, .067, 840, 3640, .002, .021)
            s.ring(at, .12, 285 + i * 23, .017, 320 + i * 25, .015)
        s.noise(.002, .11, 150, 850, .075, .144)
    elif name == "ignite":
        s.noise(.003, .23, 1200, 6100, .001, .016)
        s.noise(.021, .36, 72, 610, .022, .075)
        grit(s, .04, .22, 28, .15, 4400)
    elif name == "snuff":
        s.noise(0, .19, 270, 1240, .008, .048)
        s.noise(.026, .117, 1800, 6800, .012, .093)
        grit(s, .012, .142, 19, .09, 5400)
    elif name in ("scald", "companion_hurt", "fall_hurt"):
        pitch = {"scald": 392, "companion_hurt": 587, "fall_hurt": 256}[name]
        hz = pitch * s.rng.uniform(.93, 1.07)
        if name == "fall_hurt":
            s.noise(.012, .23, 84, 630, .003, .053)
            bubbles(s, .025, .076, 13, 336, .19)
        else:
            s.noise(0, .14, 1250, 4890, .002, .057)
            grit(s, .012, .077, 14, .089)
        s.ring(.024, .32, hz * 1.37, .073, hz * .53, .058, .004)
        s.ring(.024, .1, hz * 2.74, .034, hz * 1.06, .058)
    elif name == "stagger":
        knock(s, 0, .28, 232)
        s.noise(0, .105, 300, 1530, .016, .075)
        s.noise(.135, .32, 60, 405, .003, .071)
        grit(s, .122, .19, 26, .11, 2000)
    elif name == "death":
        # The little bubble intervals reverse on revival.
        for i, hz in enumerate((392, 294, 196)):
            at = .118 * i
            s.ring(at, .29, hz, .116, hz * .49, .094, .006)
            bubbles(s, at, .069, 8, hz * 1.4, .125)
        s.noise(.18, .1, 76, 345, .019, .115)
    elif name == "revive":
        bubbles(s, .004, .21, 17, 494, .12)
        for i, hz in enumerate((392, 587, 784)):
            s.ring(.022 + .081 * i, .24, hz * .87, .149, hz, .017, .003)
            s.ring(.022 + .081 * i, .056, hz * 2, .113, attack=.01)


def contact_sounds():
    # A single patch of gel seals or breaks free. The solver supplies the rhythm.
    for i, name in enumerate(("gel_press", "gel_peel")):
        s = Sound(12950 + i, .21)
        if name == "gel_press":
            s.noise(0, .16, 105, 990, .003, .022)
            s.ring(.002, .42, 184, .031, 72, .019, .004)
            s.ring(.006, .16, 321, .023, 147, .013)
            bubbles(s, .005, .044, 8, 344, .11)
        else:
            s.noise(0, .089, 460, 2560, .011, .023)
            s.ring(.003, .21, 103, .039, 265, .029, .009)
            s.ring(.031, .32, 279, .019, 586, .018)
            bubbles(s, .008, .053, 11, 690, .14)
        write_wav(OUT / (name + ".wav"), s.finish(jump=False))


def charge(s):
    # Leave the pitch climb to the live jump controller, including a long hold.
    t = np.arange(len(s.samples)) / SR
    phase = 2 * np.pi * 196 * t + .13 * np.sin(2 * np.pi * 3 * t)
    pulse = .69 + .17 * np.cos(2 * np.pi * 4 * t)
    s.samples += pulse * (.56 * np.sin(phase) + .14 * np.sin(2 * phase))
    s.samples += .14 * band(s.rng, t, 190, 930)
    bubbles(s, 0, len(t) / SR - .05, 79, 440, .18)


def flames(s, brush):
    t = np.arange(len(s.samples)) / SR
    air = band(s.rng, t, 2, 6)
    s.samples += (.21 + .043 * air) * band(s.rng, t, 77, 375 if brush else 585)
    s.samples += (.047 - .012 * air) * band(s.rng, t, 1120, 4680 if brush else 2850)
    end = len(t) / SR - .05
    grit(s, 0, end, round(end * (66 if brush else 22)), .28, 4400 if brush else 2880)
    for at in s.rng.uniform(0, end, round(end * (6 if brush else 2))):
        s.noise(at, .37, 550, 3640, .0003, .008)
        s.ring(at, .31, s.rng.uniform(250, 840), .012)


def main():
    contact_sounds()
    ffmpeg = os.getenv("IMAGEIO_FFMPEG_EXE") or shutil.which("ffmpeg")
    if not ffmpeg:
        from imageio_ffmpeg import get_ffmpeg_exe
        ffmpeg = get_ffmpeg_exe()
    forms = ("primitive", "water", "fire", "stone", "rock", "ice", "resonance")
    impacts = ("soft_bump", "stone_hit", "ice_hit", "tree_fall")
    singles = ("charged", "bow_draw", "ignite", "snuff", "scald", "fall_hurt",
               "companion_hurt", "stagger", "death", "revive")
    for i, name in enumerate(tuple("shift_" + form for form in forms) + impacts + singles):
        files = []
        count = TAKES if name in ("soft_bump", "stone_hit", "ice_hit", "scald") else 1
        duration = .96 if name in ("death", "revive", "shift_resonance", "tree_fall") else .52
        for take in range(count):
            s = Sound(9800 + i * 10 + take, duration)
            if name.startswith("shift_"):
                transform(s, name[6:])
            elif name in impacts:
                impact(s, name)
            else:
                one_shot(s, name)
            filename = name + (f"_{take + 1}" if take else "") + ".wav"
            write_wav(OUT / filename, s.finish(jump=False))
            files.append(filename)
        if count > 1:
            write_pool(name, files)
    loop(ffmpeg, "charge", charge, 3)
    loop(ffmpeg, "blaze", lambda s: flames(s, False), 6)
    loop(ffmpeg, "brush_fire", lambda s: flames(s, True), 9)


if __name__ == "__main__":
    main()
