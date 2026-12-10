#!/usr/bin/env python3
"""
check_metrics.py — reads screenshots/round_latest.png and prints the metric table.
Usage: python tests/check_metrics.py
"""
import sys
import math
import json
import struct
import zlib
import os

SCREENSHOT = os.path.join(os.path.dirname(__file__), "..", "screenshots", "round_latest.png")
RAW_JSON   = os.path.join(os.path.dirname(__file__), "..", "screenshots", "metrics_raw.json")

TARGETS = {
    "hue_groups":        ("<=3",   lambda v: v <= 3),
    "boundary_px":       ("18-60", lambda v: 18 <= v <= 60),
    "shadow_floor":      (">=0.06",lambda v: v >= 0.06),
    "white_edge_ratio":  ("<0.5%", lambda v: v < 0.5),
    "highlight_clip":    ("<2%",   lambda v: v < 2.0),
    "grass_coverage":    ("55-70%",lambda v: 55 <= v <= 70),
    "frame_ms":          ("<16",   lambda v: v < 16.0),
}

# ── minimal PNG decoder (no Pillow dependency) ────────────────────────────────

def _read_png(path: str):
    with open(path, "rb") as f:
        data = f.read()
    assert data[:8] == b'\x89PNG\r\n\x1a\n', "not a PNG"
    pos = 8
    chunks = {}
    while pos < len(data):
        length = struct.unpack_from(">I", data, pos)[0]
        name   = data[pos+4:pos+8]
        body   = data[pos+8:pos+8+length]
        chunks.setdefault(name, []).append(body)
        pos += 12 + length

    ihdr = chunks[b'IHDR'][0]
    width, height = struct.unpack_from(">II", ihdr)
    bit_depth   = ihdr[8]
    color_type  = ihdr[9]  # 2=RGB, 6=RGBA

    assert bit_depth == 8, "only 8-bit PNG supported"
    assert color_type in (2, 6), f"unsupported color type {color_type}"
    channels = 3 if color_type == 2 else 4

    raw = zlib.decompress(b''.join(chunks[b'IDAT']))
    stride = width * channels
    pixels = []
    idx = 0
    prev_row = bytearray(stride)
    for y in range(height):
        f_byte = raw[idx]; idx += 1
        row = bytearray(raw[idx:idx+stride]); idx += stride
        # apply filter
        if f_byte == 0:
            pass
        elif f_byte == 1:
            for i in range(channels, stride):
                row[i] = (row[i] + row[i-channels]) & 0xFF
        elif f_byte == 2:
            for i in range(stride):
                row[i] = (row[i] + prev_row[i]) & 0xFF
        elif f_byte == 3:
            for i in range(stride):
                a = row[i-channels] if i >= channels else 0
                row[i] = (row[i] + (a + prev_row[i]) // 2) & 0xFF
        elif f_byte == 4:
            for i in range(stride):
                a = row[i-channels] if i >= channels else 0
                b = prev_row[i]
                c = prev_row[i-channels] if i >= channels else 0
                p = a + b - c
                pa, pb, pc = abs(p-a), abs(p-b), abs(p-c)
                pr = a if pa <= pb and pa <= pc else (b if pb <= pc else c)
                row[i] = (row[i] + pr) & 0xFF
        pixels.append(bytes(row))
        prev_row = row

    # flatten to list of (r,g,b) floats in [0,1]
    out = []
    for y in range(height):
        row = pixels[y]
        for x in range(width):
            o = x * channels
            out.append((row[o]/255.0, row[o+1]/255.0, row[o+2]/255.0))
    return width, height, out

def _rgb_to_hsv(r, g, b):
    mx = max(r, g, b); mn = min(r, g, b); d = mx - mn
    v = mx
    s = 0.0 if mx == 0 else d / mx
    if d == 0:
        h = 0.0
    elif mx == r:
        h = (g - b) / d % 6
    elif mx == g:
        h = (b - r) / d + 2
    else:
        h = (r - g) / d + 4
    h = h / 6.0
    return h, s, v

def _luminance(r, g, b):
    def lin(c):
        return c/12.92 if c <= 0.04045 else ((c+0.055)/1.055)**2.4
    return 0.2126*lin(r) + 0.7152*lin(g) + 0.0722*lin(b)

# ── metric calculations ───────────────────────────────────────────────────────

GRASS_HUE_CENTER = 100 / 360.0   # ~green
GRASS_HUE_RANGE  = 25 / 360.0
GRASS_SAT_MIN    = 0.3

def _is_grass(r, g, b):
    h, s, v = _rgb_to_hsv(r, g, b)
    if s < GRASS_SAT_MIN or v < 0.15:
        return False
    diff = abs(h - GRASS_HUE_CENTER)
    diff = min(diff, 1.0 - diff)
    return diff < GRASS_HUE_RANGE

SAND_HUE_CENTER = 42 / 360.0
SAND_HUE_RANGE  = 12 / 360.0

def _is_sand(r, g, b):
    h, s, v = _rgb_to_hsv(r, g, b)
    if v < 0.55:
        return False
    diff = abs(h - SAND_HUE_CENTER)
    diff = min(diff, 1.0 - diff)
    return diff < SAND_HUE_RANGE and s < 0.45

def compute_metrics(width, height, pixels):
    results = {}

    total = width * height

    # ── hue groups ──────────────────────────────────────────────────────────
    HUE_BINS = 72  # 5 deg each
    hue_hist = [0] * HUE_BINS
    for r, g, b in pixels:
        h, s, v = _rgb_to_hsv(r, g, b)
        if s > 0.15 and v > 0.15:
            hue_hist[int(h * HUE_BINS) % HUE_BINS] += 1
    total_sat = sum(hue_hist) or 1
    peaks = 0
    for i in range(HUE_BINS):
        prev_b = hue_hist[(i-1) % HUE_BINS]
        next_b = hue_hist[(i+1) % HUE_BINS]
        frac = hue_hist[i] / total_sat * 100
        if hue_hist[i] > prev_b and hue_hist[i] > next_b and frac > 3.0:
            peaks += 1
    results["hue_groups"] = peaks

    # ── grass coverage ───────────────────────────────────────────────────────
    grass_flags = [_is_grass(r, g, b) for (r, g, b) in pixels]
    grass_px    = sum(grass_flags)
    results["grass_coverage"] = round(grass_px / total * 100, 1)

    # ── boundary transition width ─────────────────────────────────────────────
    # Column scan (the boundary runs roughly horizontally in frame): find the
    # first contiguous grass run of >= 8 px down the column, then the first sand
    # pixel below it. Width = thickness of the grass->sand band. Median over columns.
    MIN_RUN = 8
    widths = []
    for x in range(width):
        run_len  = 0
        best_end = -1
        started  = False
        for y in range(height):
            if grass_flags[y * width + x]:
                started  = True
                run_len += 1
            else:
                if started and run_len >= MIN_RUN:
                    best_end = y - 1
                    break
                started = False
                run_len = 0
        if best_end < 0:
            continue
        sand_start = -1
        for y2 in range(best_end + 1, height):
            r, g, b = pixels[y2 * width + x]
            if _is_sand(r, g, b):
                sand_start = y2
                break
        if sand_start > 0:
            widths.append(sand_start - best_end)
    if widths:
        widths.sort()
        results["boundary_px"] = widths[len(widths) // 2]
    else:
        results["boundary_px"] = -1

    # ── shadow floor ──────────────────────────────────────────────────────────
    lums = sorted(_luminance(r, g, b) for r, g, b in pixels)
    dark_5pct = lums[:max(1, int(total * 0.05))]
    results["shadow_floor"] = round(sum(dark_5pct) / len(dark_5pct), 4)

    # ── white edge ratio ──────────────────────────────────────────────────────
    # Bright pixels (L>0.95) sitting directly next to a grass pixel, as a
    # fraction of all grass pixels. This is the fringe that appears when a blade
    # silhouette is not premultiplied.
    bright_next_to_grass = 0
    for y in range(1, height - 1):
        base = y * width
        for x in range(1, width - 1):
            idx = base + x
            if _luminance(*pixels[idx]) <= 0.95:
                continue
            if (grass_flags[idx - 1] or grass_flags[idx + 1]
                    or grass_flags[idx - width] or grass_flags[idx + width]):
                bright_next_to_grass += 1
    results["white_edge_ratio"] = round(bright_next_to_grass / max(grass_px, 1) * 100, 2)

    # ── highlight clipping ────────────────────────────────────────────────────
    clip_px = sum(1 for r, g, b in pixels if _luminance(r, g, b) > 0.98)
    results["highlight_clip"] = round(clip_px / total * 100, 2)

    return results

# ── main ──────────────────────────────────────────────────────────────────────

def main():
    path = os.path.abspath(SCREENSHOT)
    if not os.path.exists(path):
        print(f"ERROR: screenshot not found at {path}")
        sys.exit(1)

    print(f"Reading: {path}")
    width, height, pixels = _read_png(path)
    print(f"Image: {width}x{height}, {len(pixels)} pixels")

    metrics = compute_metrics(width, height, pixels)

    if os.path.exists(RAW_JSON):
        with open(RAW_JSON, "r") as f:
            raw = json.load(f)
        metrics["frame_ms"] = round(float(raw.get("frame_ms", -1)), 2)
        print(f"Render: draw_calls={raw.get('draw_calls')} objects={raw.get('objects')} "
              f"primitives={raw.get('primitives')}")

    print()
    print(f"{'Metric':<22} {'Value':>10}  {'Target':<10}  Verdict")
    print("-" * 60)
    all_pass = True
    for key, (target_str, check_fn) in TARGETS.items():
        val = metrics.get(key, None)
        if val is None:
            verdict = "N/A"
        else:
            ok      = check_fn(val)
            verdict = "PASS" if ok else "FAIL"
            if not ok:
                all_pass = False
        print(f"{key:<22} {str(val):>10}  {target_str:<10}  {verdict}")

    print()
    print("Overall:", "PASS" if all_pass else "FAIL")
    sys.exit(0 if all_pass else 1)

if __name__ == "__main__":
    main()
