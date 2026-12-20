"""Measure the saved islet frames; the reef transect is calibrated to its named camera."""

import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image


def image_stats(image):
    rgb = np.asarray(image.convert("RGB"), dtype=np.float32) / 255
    hsv = np.asarray(image.convert("HSV"), dtype=np.float32)
    hue = hsv[:, :, 0] * (360 / 255)
    peak = rgb.max(axis=2)
    saturation = (peak - rgb.min(axis=2)) / peak.clip(1e-6)
    luma = rgb @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    hist = np.histogram(hue, bins=24, range=(0, 360))[0] / hue.size
    p = np.pad(luma, 1, mode="edge")
    gx = (p[:-2, 2:] + 2*p[1:-1, 2:] + p[2:, 2:]) - (p[:-2, :-2] + 2*p[1:-1, :-2] + p[2:, :-2])
    gy = (p[2:, :-2] + 2*p[2:, 1:-1] + p[2:, 2:]) - (p[:-2, :-2] + 2*p[:-2, 1:-1] + p[:-2, 2:])
    bits = np.asarray(image.convert("RGB"), dtype=np.uint16) >> 3
    color_ids = (bits[:, :, 0] << 10) | (bits[:, :, 1] << 5) | bits[:, :, 2]
    shadow = np.deg2rad(hue[(luma < 0.25) & (saturation > 0.05)])
    scores = dict(
        shadow_sample_count=int(shadow.size),
        luma_p50=float(np.median(luma)), clip_high=float((luma > 0.98).mean()),
        clip_low=float((luma < 0.02).mean()), saturation_mean=float(saturation.mean()),
        edge_density=float(np.hypot(gx, gy).mean() / 4),
        unique_colors_5bit=int(np.unique(color_ids).size),
        top8_hue_share=float(np.sort(hist)[-8:].sum()),
        green_share=float(((hue >= 70) & (hue <= 150)).mean()),
        sand_share=float(((hue >= 20) & (hue <= 55) & (saturation < 0.45)).mean()),
        blue_share=float(((hue >= 175) & (hue <= 250) & (saturation > 0.15)).mean()),
    )
    if shadow.size:
        scores["shadow_hue_deg"] = float(np.rad2deg(np.arctan2(np.sin(shadow).mean(), np.cos(shadow).mean())) % 360)
    return scores, luma, rgb.mean(axis=(0, 1)), hist


def measure(directory, reference=None, roi=None):
    manifest = json.loads((directory / "shots.json").read_text(encoding="utf-8"))
    if roi and roi[0] not in manifest:
        raise ValueError(f"Unknown ROI shot: {roi[0]}")
    results = json.loads((directory / "render_metrics.json").read_text(encoding="utf-8"))
    if reference:
        with Image.open(reference) as image:
            ref, _, ref_channels, ref_hist = image_stats(image)
    for name, shot in manifest.items():
        with Image.open(directory / f"{name}.png") as image:
            measured, luma, channels, hist = image_stats(image)
        scores = results[name]
        scores.update(measured)
        if roi and name == roi[0]:
            _, x0, y0, x1, y1 = roi
            height, width = luma.shape
            if not (0 <= x0 < x1 <= width and 0 <= y0 < y1 <= height):
                raise ValueError(f"ROI for {name} must be a non-empty rectangle within {width}x{height}")
            scores["roi_luma_mean"] = float(luma[y0:y1, x0:x1].mean())
        if reference:
            scores.update(delta_luma=float(np.abs(channels - ref_channels).mean()),
                          delta_hue_hist=float(np.abs(hist - ref_hist).sum()),
                          delta_sat=abs(scores["saturation_mean"] - ref["saturation_mean"]),
                          delta_edge=abs(scores["edge_density"] - ref["edge_density"]))
        if name == "reef":
            # The scaled view reaches the shore in a narrow gap between rocks.
            # Water coverage ends at row 396. The brighter offshore band is a caustic.
            legacy = np.allclose(shot["eye"], [2.6, 6.5398, 2.6004], atol=0.001)
            scaled = np.allclose(shot["eye"], [8.4, 6.5398, -1.6796], atol=0.001)
            calibrated = (
                luma.shape == (720, 1280)
                and shot.get("resolution", [1280, 720]) == [1280, 720]
                and shot["target_xz"] == [2.6, -1.48]
                and (legacy or scaled)
                and shot["fov_deg"] == 28
            )
            if not calibrated:
                raise ValueError("Recalibrate the reef transect for these camera settings.")
            if scaled:
                column = np.median(luma[:, 134:154], axis=1)
                depth, foam = slice(24, 348), slice(372, 396)
            else:
                column = np.median(luma[:, 140:189], axis=1)
                depth, foam = slice(24, 294), slice(318, 342)
            scores["water_depth_span"] = float(np.ptp(column[depth]))
            scores["foam_contrast"] = float(np.ptp(column[foam]))
    return results


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("capture", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--reference", type=Path)
    parser.add_argument("--roi", nargs=5, metavar=("SHOT", "X0", "Y0", "X1", "Y1"))
    args = parser.parse_args()
    try:
        roi = (args.roi[0], *map(int, args.roi[1:])) if args.roi else None
        values = measure(args.capture, args.reference, roi)
    except ValueError as exc:
        parser.error(str(exc))
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(values, indent=2) + "\n", encoding="utf-8")
    for name, scores in values.items():
        print("METRIC", name, " ".join(f"{key}={value:.4f}" for key, value in scores.items()))
