"""Run after exporting all four complete MusicXML parts with Muse Woodwinds."""
import json
from pathlib import Path
import runpy
import sys

import numpy as np

HERE = Path(__file__).resolve().parent
BANJO = HERE.parent / "fire-13-banjo"
ARRANGE = HERE.parent / "fire-13-arrange"
EDITS = runpy.run_path(str(HERE / "score.py"))["EDITS"]
sys.path[:0] = [str(BANJO), str(ARRANGE)]
rhythm = runpy.run_path(str(BANJO / "touch.py"))
arrange = runpy.run_path(str(ARRANGE / "mix.py"))
SR, BAR, START, N, p, q, read, first = (
    arrange[k] for k in ("SR", "BAR", "START", "N", "p", "q", "read", "first"))
p.HERE = HERE


def backing():
    ref = first["line"](False)
    ref *= 10**((q.measure(first["original_plucks"]())[0]-q.measure(ref)[0])/20)
    banjo = arrange["level"](rhythm["play"](rhythm["M"]), q.measure(ref[:N])[0])
    return arrange["original_part"]("cello") + arrange["piano"]("original") + banjo


def clarinet(name):
    tracks = json.loads((HERE / (name+".json")).read_text(encoding="utf-8-sig"))["newTracks"]
    assert [(t["category"], t["soundId"]) for t in tracks if t["instrumentId"] != "metronome"] == [
        ("Muse Woodwinds", "127")]
    x = read(HERE / (name+".wav")).astype(np.float32)
    assert x.shape == (123*SR, 2) and 0 < abs(x).max() < 1
    # Follow the same phrase dynamics as M. Partially compensate for the
    # lighter writing so the remaining notes don't jump out after a breath.
    target = np.array(arrange["recipe"]["prev"]["LEVELS"]["clarinet"][:9])*.001
    rms = x[:9*BAR].reshape(9, -1).std(axis=1)
    assert min(rms) > .0001
    for i in EDITS[name]:
        target[i-1] *= {"01-release":.87, "02-reply":.90, "03-spring":.96, "04-dialogue":.97}[name]
    gains = np.clip(target / rms, .15, 6)
    anchors = np.column_stack((np.arange(9)+.25, np.arange(9)+.75)).ravel()
    out = np.zeros((N, 2))
    out[START:] = x[:N-START] * np.interp(
        np.arange(N-START)/BAR, anchors, np.repeat(gains, 2))[:, None]
    return out


def main():
    bed = backing()
    original = arrange["original_part"]("clarinet")
    fade = np.ones((N, 1))
    fade[:960, 0] = np.linspace(0, 1, 960)
    fade[-7200:, 0] = np.linspace(1, 0, 7200)
    master = (bed + original) * fade
    old = read(BANJO / "M.mp3")
    corr = [np.corrcoef(x, y)[0, 1] for x, y in zip(old.T, master.T, strict=True)]
    print("M L/R correlation", corr)
    assert min(corr) > .999
    goal = q.measure(master)[0]
    scale = 10**((-21 - goal)/20)
    shared = bed * fade * scale
    takes = [master*scale]
    for name in EDITS:
        reed = clarinet(name)
        # Match the mixes by moving only the clarinet fader.
        for _ in range(2):
            error = goal - q.measure((bed+reed)*fade)[0]
            reed *= 10**(1.45*error/20)
        solo = reed * fade * scale
        take = shared + solo
        assert abs((take - solo) - shared).max() < 1e-12
        takes.append(take)
    labels = ["00-M", *EDITS]
    for label, take in zip(labels, takes, strict=True):
        p.export(label, take)
    p.export("M-00-04", np.concatenate(takes))
    decoded = read(HERE / "M-00-04.mp3")
    assert decoded.shape == (60*SR, 2)
    stats = []
    for label, clip in zip(labels, np.split(decoded, 5), strict=True):
        single = read(HERE / (label+".mp3"))
        assert single.shape == (N, 2)
        assert np.corrcoef(single.ravel(), clip.ravel())[0, 1] > .999
        stats.append(q.measure(clip))
    print("LUFS / dBTP", stats)
    assert np.ptp(np.array(stats)[:, 0]) < .25 and max(t for _, t in stats) < -1


if __name__ == "__main__":
    main()
