#!/usr/bin/env python3
"""Build reference comparisons and paired slow replays from saved splash captures."""

import argparse
import json
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageOps

# This checkout tracks an older compare_islet cache. Keep review runs out of it.
sys.dont_write_bytecode = True
from compare_islet import font
from round import ROOT, capture_path, digest, read_json

REFERENCE = ROOT / "ref" / "water splash.png"
VIEWS = ("vertical", "oblique")
PHASES = ((100, "Contact and opening"), (167, "Crown and drop breakup"), (267, "Collapse and return wash"))
CAMERA_KEYS = ("frame_px", "camera_position_m", "camera_fov_deg", "water_grid_spacing_m")
REPLAY_KEYS = ("camera_direction", "water_phase")
CAPTURE_CROP = (213 / 1280, 75 / 720, 970 / 1280, 715 / 720)
BACKGROUND = "#f3f6f5"
INK = "#17333b"
REPLAY_END_MS = 600
SLOWDOWN = 3


def matched_times(before, after):
    for key in CAMERA_KEYS:
        if before[key] != after[key]:
            raise ValueError(f"camera or render settings differ: {key}")
    mode = before.get("capture_mode", "impact")
    if mode != after.get("capture_mode", "impact"):
        raise ValueError("capture modes differ; use the same probe mode on both builds")
    for key in REPLAY_KEYS:
        if mode == "impact-replay" and before[key] != after[key]:
            raise ValueError(f"replay settings differ: {key}")

    times = {}
    for view in VIEWS:
        a, b = before[view], after[view]
        for key in ("launch_x_mps", "impact_xz_m", "impact_velocity_mps"):
            if a[key] != b[key]:
                raise ValueError(f"{view} setup differs: {key}")
        if a["frames"].keys() != b["frames"].keys():
            raise ValueError(f"{view} capture times differ")
        samples = sorted(int(time) for time in a["frames"])
        required = {time for time, _ in PHASES}
        if not required.issubset(samples):
            raise ValueError(f"{view} is missing one of the review phases: {sorted(required)} ms")
        replay = [time for time in samples if time <= REPLAY_END_MS]
        if mode == "impact-replay":
            expected = [round(tick * 1000 / 60) for tick in range(1, 37)]
            if replay != expected:
                raise ValueError(f"{view} replay must contain every 60 Hz step through 600 ms")
        times[view] = replay
    return mode, times


def crop(image, fractions):
    width, height = image.size
    left, top, right, bottom = fractions
    return image.crop((round(left * width), round(top * height),
                       round(right * width), round(bottom * height)))


def capture_tile(folder, view, time, resolution):
    path = folder / f"{view}_{time:04d}ms.png"
    with Image.open(path) as image:
        if image.size != resolution:
            raise ValueError(f"unexpected frame dimensions: {path}")
        return crop(image.convert("RGB"), CAPTURE_CROP)


def place(canvas, image, x, y, width, height):
    tile = ImageOps.contain(image, (width, height), Image.Resampling.LANCZOS)
    canvas.paste(tile, (x + (width - tile.width) // 2, y + (height - tile.height) // 2))


def write_sheet(path, before, after, view, resolution, panels):
    width, height = 480, 427
    margin, gap, start, step = 18, 12, 76, height + 39
    sheet = Image.new("RGB", (2 * margin + 3 * width + 2 * gap, start + 3 * step + margin), BACKGROUND)
    draw = ImageDraw.Draw(sheet)
    title, label, caption = font(27), font(22), font(19)
    draw.text((margin, 10), f"{view.title()} entry", font=title, fill=INK)
    columns = [margin + col * (width + gap) for col in range(3)]
    for x, name in zip(columns, ("Reference by phase", f"Before · {before.name}", f"After · {after.name}")):
        draw.text((x, 48), name, font=label, fill=INK)
    for row, (time, phase) in enumerate(PHASES):
        y = start + row * step
        draw.text((margin, y), f"{time} ms  {phase}", font=caption, fill=INK)
        panels_at_time = [panels[row], capture_tile(before, view, time, resolution),
                          capture_tile(after, view, time, resolution)]
        for x, tile in zip(columns, panels_at_time):
            place(sheet, tile, x, y + 28, width, height)
    sheet.save(path)


def write_replay(path, before, after, view, resolution, times, dense):
    width, height = 420, 332
    margin, gap, top = 12, 12, 56
    caption = font(19)
    rate = "1/3 speed" if dense else "sampled stills at 1/3 speed"
    frames = []
    for time in times:
        sheet = Image.new("RGB", (2 * margin + 2 * width + gap, top + height + margin), BACKGROUND)
        draw = ImageDraw.Draw(sheet)
        draw.text((margin, 8), f"{view.title()} entry · {time} ms · {rate}", font=caption, fill=INK)
        for col, (folder, label) in enumerate(((before, "Before"), (after, "After"))):
            x = margin + col * (width + gap)
            draw.text((x, 33), label, font=caption, fill=INK)
            place(sheet, capture_tile(folder, view, time, resolution), x, top, width, height)
        frames.append(sheet)
    # GIF uses centiseconds. Round the timeline so fractional steps do not accumulate drift.
    display_times = [10 * round(SLOWDOWN * time / 10) for time in times]
    delays = [b - a for a, b in zip(display_times, display_times[1:])]
    frames[0].save(path, save_all=True, append_images=frames[1:], duration=[*delays, 400], loop=0)


def review(before, after, output, reference):
    if len({before, after, output}) != 3:
        raise ValueError("baseline, candidate and output must use distinct labels")
    if output.exists():
        raise FileExistsError(f"review already exists: {output}")
    baseline_metrics, candidate_metrics = (folder / "metrics.json" for folder in (before, after))
    a, b = read_json(baseline_metrics), read_json(candidate_metrics)
    mode, times = matched_times(a, b)
    resolution = tuple(a["frame_px"])
    with Image.open(reference) as image:
        panels = [crop(image.convert("RGB"), (col / 3 + 0.005, 0.046,
                                             (col + 1) / 3 - 0.005, 0.857)) for col in range(3)]
    with tempfile.TemporaryDirectory(dir=output.parent) as tmp:
        staged = Path(tmp) / "review"
        staged.mkdir()
        for view in VIEWS:
            write_sheet(staged / f"compare_{view}.png", before, after, view, resolution, panels)
            write_replay(staged / f"replay_{view}.gif", before, after, view, resolution, times[view],
                         dense=mode == "impact-replay")
        manifest = {
            "baseline": before.name, "candidate": after.name, "reference": reference.name,
            "baseline_metrics_sha256": digest(baseline_metrics),
            "candidate_metrics_sha256": digest(candidate_metrics),
            "reference_sha256": digest(reference),
            "capture_mode": mode, "replay_sample_ms": times,
            "comparison_sample_ms": [time for time, _ in PHASES],
        }
        (staged / "review.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
        (staged / "self_review.md").write_text(
            "# Splash self-review\n\n"
            f"Baseline: `{before.name}` · Candidate: `{after.name}`\n\n"
            "Inspect both entry directions. Record the observation and the next change for each miss.\n\n"
            "| Reference criterion | Observation and next change |\n"
            "| --- | --- |\n"
            "| The skirt lifts from the disturbed waterline | |\n"
            "| At peak, pooled beads stretch, pinch and detach near the lip | |\n"
            "| Falling sheet gives way to short near-body waves and an expanding outer wave | |\n\n"
            "Visual verdict: pending self-review\n",
            encoding="utf-8",
        )
        staged.rename(output)
    if mode != "impact-replay":
        print("Sparse inputs: the GIFs step through saved poses. Use impact-replay on both builds for full motion.")
    print(output)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline", help="fixed capture label")
    parser.add_argument("candidate", help="candidate capture label")
    parser.add_argument("output", help="fresh review label")
    parser.add_argument("--reference", type=Path, default=REFERENCE, help="three-panel reference image")
    args = parser.parse_args(argv)
    try:
        review(capture_path(args.baseline), capture_path(args.candidate), capture_path(args.output), args.reference)
    except (OSError, ValueError, KeyError, TypeError) as error:
        print(f"splash review failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
