"""Compare Starfire 13 with six arrangement changes and their requested blend.

Render fire-12/{cello,clarinet}.musicxml and the four parts from score.py
to WAV plus --tracks-diff JSON here using the MuseSounds sound profile.
"""
import json
from pathlib import Path
import runpy

import numpy as np

from score import HANDOFF

HERE = Path(__file__).resolve().parent
study = runpy.run_path(str(HERE.parent / "fire-13-banjo/mix.py"))
album, first, p, q, SR, BAR, N, HOME = (
    study[k] for k in ("album", "first", "p", "q", "SR", "BAR", "N", "HOME"))
read = album["study"]["read_audio"]
recipe = album["m"]
START = album["START"]
p.HERE = HERE
LABELS = ["00-original", "01-pizz", "02-offbeat", "03-relay", "04-split",
          "05-spiccato", "06-sparse", "07-combined"]


def level(x, loud):
    return x * 10**((loud - q.measure(x)[0]) / 20)


def original_part(name):
    # Use the album's full-performance automation on the new lossless take.
    take = recipe["new_take"]
    take.__globals__["HERE"] = HERE
    x = np.zeros((N, 2))
    x[START:] = take(name)[:N-START]
    return x


def strings(name, target):
    tracks = json.loads((HERE / (name+".json")).read_text(encoding="utf-8-sig"))["newTracks"]
    ids = [(t["category"], t["soundId"]) for t in tracks if t["instrumentId"] != "metronome"]
    assert ids == [("Muse Strings", "104" if name == "violin" else "106")]
    data = read(HERE / (name+".wav"))
    assert data.shape == (15*SR, 2) and 0 < abs(data).max() < 1
    # Smooth broad dynamic differences between measures; retain all attacks.
    rms = data[:N].reshape(8, -1).std(axis=1)
    active = rms > rms.max() * .1
    assert active.sum() == {"violin":6, "sparse":7}.get(name, 8)
    trim = np.clip((np.median(rms[active]) / rms[active])**.65, .45, 2.25)
    gain = np.interp(np.arange(N-START)/BAR, np.flatnonzero(active)+.4, trim)
    x = np.zeros((N, 2))
    x[START:] = data[:N-START] * gain[:, None]
    return level(x, target)


def piano(mode):
    # Keep the four original voicings, velocity ratios and Salamander samples.
    track = np.zeros((N, 2))
    for bar, _, length, chord, touch in recipe["ten"]["PIANO"][:4]:
        if mode == "sparse" and bar <= 4:
            continue
        block = np.zeros((p.SLOT, 2))
        for i, (k, v) in enumerate(zip(chord.split(), touch, strict=True)):
            key = 12*(1+int(k[1]))+"C D EF G A B".index(k[0])
            offset, duration = 0, length
            if mode == "offbeat":
                offset, duration = {2:1, 4:4, 6:1, 8:4}[bar], 1
            if mode == "split":
                offset, duration = (0, 2) if i == 0 else (2, 1.5)
            delay = round(.010*i*SR)
            at = offset*p.EIGHTH + delay
            hold = round(duration*p.EIGHTH) - delay - round(.035*SR)
            y = p.sample(key)[:hold+round(.23*SR)].copy()
            y[hold:] *= np.exp(np.linspace(0, -6, len(y)-hold))[:, None]
            block[at:at+len(y)] += y*(.052*.78*(v/80)**1.65)
        start = START+(bar-1)*BAR
        track[start:] += p.room(block)[:N-start]
    return track


def arrangements():
    reed, cello = original_part("clarinet"), original_part("cello")
    ref = first["line"](False)
    gain = 10**((q.measure(first["original_plucks"]())[0] - q.measure(ref)[0])/20)
    banjo = ref[:N]*gain
    keys = piano("original")
    assert np.max(abs(keys - recipe["extra_piano"]()[:N])) < 1e-7
    base = cello + keys + banjo
    accepted = read(album["HERE"] / "fire-13.mp3")[:N]
    corr = [np.corrcoef(a, b)[0, 1] for a, b in zip(accepted.T, (base+reed).T)]
    print("Original L/R correlation", corr, flush=True)
    assert min(corr) > .999
    bass_level = q.measure(cello)[0]
    key_level = q.measure(keys)[0]
    banjo_level = q.measure(banjo)[0]
    pizz = strings("pizz", bass_level)
    off = level(piano("offbeat"), key_level+1)
    split = level(piano("split"), key_level+1)
    relay = strings("relay", bass_level)
    reply = [(1, 0, .85, .85), (2, 1, .77, .69), (4, 2, 1.5, .91)]
    answers = level(study["play"]([reply]*8), banjo_level)
    sparse = strings("sparse", bass_level-1)
    keep = study["play"]([HOME[:1] if j in HANDOFF else HOME for j in range(1, 9)]) * gain
    violin = strings("violin", q.measure(banjo - keep)[0] - 1)
    # M from the earlier rhythm trial, with the same delayed bars 2, 5 and 6.
    delayed = [(1, 0, .83, .70), (2, 1, .8, .82), (3, 2, 1.75, .97)]
    m = level(study["play"]([delayed if j in (2, 5, 6) else HOME for j in range(1, 9)]),
              banjo_level)
    beds = [base, pizz + keys + banjo, cello + off + banjo, relay + keys + answers,
            cello + split + banjo, cello + keys + keep + violin,
            sparse + piano("sparse") + banjo, pizz + off + m]
    return beds, [accepted] + [reed + bed for bed in beds[1:]]


def export(name, clips, singles):
    for x in clips:
        x[:960] *= np.linspace(0, 1, 960)[:, None]
        x[-7200:] *= np.linspace(1, 0, 7200)[:, None]
    stats = [q.measure(x) for x in clips]
    target = min(-21, min(loud-peak for loud, peak in stats)-2)
    takes = [x*10**((target-loud)/20) for x, (loud, _) in zip(clips, stats, strict=True)]
    if singles:
        for label, x in zip(LABELS, takes, strict=True):
            p.export(label, x)
    p.export(name, np.concatenate(takes))
    decoded = read(HERE / (name+".mp3"))
    assert decoded.shape == (96*SR, 2)
    levels = []
    for label, clip in zip(LABELS, np.split(decoded, 8), strict=True):
        levels.append(q.measure(clip))
        if singles:
            solo = read(HERE / (label+".mp3"))
            assert solo.shape == (N, 2)
            assert np.corrcoef(solo.ravel(), clip.ravel())[0, 1] > .999
    values = np.array(levels)
    print(name, "LUFS / dBTP", values, flush=True)
    assert np.ptp(values[:, 0]) < .25 and values[:, 1].max() < -1


if __name__ == "__main__":
    backing, full = arrangements()
    export("opening-00-07", full, True)
    export("backing-00-07", backing, False)
