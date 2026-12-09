#!/usr/bin/env python3
"""
Full iteration round: capture → compare → measure → meta.json → index line.

Usage:
    python tools/round.py <label> <baseline> [shot ...] [--promote]

    label      new label for this round
    baseline   label to compare against
    shot       optional preset subset; omit for all ten
    --promote  copy verdict.png + metrics.json + meta.json into
               docs/diorama-reviews/<date>-<label>/
"""
import argparse
import datetime
import hashlib
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).parent.parent
SS_ROOT = ROOT / "screenshots" / "islet"
INDEX = ROOT / "docs" / "diorama-reviews" / "index.md"
REVIEWS = ROOT / "docs" / "diorama-reviews"
REFERENCE = ROOT / "ref" / "ref.png"
SUMMARY_SHOTS = ("hero", "beach", "reef", "islet_overview")
SUMMARY_KEYS = ("luma_p50", "clip_high", "saturation_mean",
                "shadow_hue_deg", "water_depth_span", "foam_contrast",
                "frame_ms", "draw_calls")


def godot_bin() -> str:
    exe = os.environ.get("GODOT", "").strip()
    if exe:
        return exe
    for name in ("godot", "godot4"):
        if subprocess.run(["where", name], capture_output=True).returncode == 0:
            return name
    sys.exit("godot not found: set the GODOT environment variable to the executable path")


def run(cmd: list, label: str) -> int:
    printable = " ".join(str(c) for c in cmd)
    print(f">> {label}: {printable}")
    code = subprocess.run(cmd).returncode
    if code != 0:
        print(f"   (exit {code})")
    return code


def sha8(path: Path) -> str:
    if not path.exists():
        return "-"
    return hashlib.sha256(path.read_bytes()).hexdigest()[:8]


def git(*args: str) -> str:
    try:
        out = subprocess.run(["git", "-C", str(ROOT), *args],
                             capture_output=True, text=True)
        return out.stdout.strip()
    except FileNotFoundError:
        return ""


def summary_line(metrics_path: Path, shots: list) -> str:
    if not metrics_path.exists():
        return ""
    data = json.loads(metrics_path.read_text(encoding="utf-8"))
    shot = next((s for s in SUMMARY_SHOTS if s in data), None) or (next(iter(data)) if data else None)
    if shot is None:
        return ""
    row = data[shot]
    pairs = [f"{k}={row[k]:.4g}" for k in SUMMARY_KEYS if isinstance(row.get(k), (int, float))]
    return f"{shot} " + " ".join(pairs)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("label")
    ap.add_argument("baseline")
    ap.add_argument("shots", nargs="*")
    ap.add_argument("--promote", action="store_true")
    args = ap.parse_args()

    label, baseline, shots = args.label, args.baseline, args.shots
    lab_dir = SS_ROOT / label
    base_dir = SS_ROOT / baseline

    if not base_dir.exists():
        sys.exit(f"baseline not found: {base_dir}")

    godot = godot_bin()

    shoot_cmd = [godot, "--path", str(ROOT), "--script", "res://tools/shoot.gd", "--", label, *shots]
    if run(shoot_cmd, "shoot") != 0:
        sys.exit("capture failed")

    compare_cmd = [sys.executable, str(ROOT / "tools" / "compare_islet.py"),
                   str(base_dir), str(lab_dir), str(lab_dir / "compare.png"), "--diff"]
    if shots:
        compare_cmd += ["--shots", *shots]
    run(compare_cmd, "compare")

    metrics_path = lab_dir / "metrics.json"
    measure_cmd = [sys.executable, str(ROOT / "tools" / "measure_islet.py"),
                   str(lab_dir), str(metrics_path)]
    if REFERENCE.exists():
        measure_cmd += ["--reference", str(REFERENCE)]
    run(measure_cmd, "measure")

    meta = {
        "label": label,
        "baseline": baseline,
        "git_commit": git("rev-parse", "--short", "HEAD") or "unknown",
        "dirty": bool(git("status", "--porcelain")),
        "data_hash": f"env={sha8(ROOT / 'data' / 'env.json')} "
                     f"render={sha8(ROOT / 'data' / 'render.json')}",
        "shots": shots or ["all"],
        "verdict": "pending",
    }
    (lab_dir / "meta.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")

    metrics = summary_line(metrics_path, shots)
    print(f"\nMETRICS  {metrics}")
    print(f"LABEL    {label}  commit={meta['git_commit']}  dirty={meta['dirty']}")

    today = datetime.date.today().isoformat()
    row = f"| {today} | {label} | {meta['git_commit']} | | {metrics or '—'} | pending |\n"
    with INDEX.open("a", encoding="utf-8") as fh:
        fh.write(row)
    print("INDEX    appended to docs/diorama-reviews/index.md")

    if args.promote:
        dest = REVIEWS / f"{today}-{label}"
        dest.mkdir(parents=True, exist_ok=True)
        for src, name in ((lab_dir / "compare.png", "verdict.png"),
                          (metrics_path, "metrics.json"),
                          (lab_dir / "meta.json", "meta.json")):
            if src.exists():
                shutil.copy2(src, dest / name)
        print(f"PROMOTED {dest}")

    return 0


if __name__ == "__main__":
    sys.exit(main())
