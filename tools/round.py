#!/usr/bin/env python3
"""Capture and compare a round, or promote its recorded evidence without recapturing."""
import argparse
import datetime
import filecmp
import hashlib
import json
import math
import os
import shutil
import subprocess
import sys
import tempfile
from contextlib import contextmanager
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SS_ROOT = ROOT / "screenshots" / "islet"
REVIEWS = ROOT / "docs" / "diorama-reviews"
INDEX = REVIEWS / "index.md"
REFERENCE = ROOT / "ref" / "ref.png"
TARGETS_FILE = ROOT / "data" / "metric_targets.json"
SUMMARY_SHOTS = ("hero", "beach", "reef", "islet_overview")
SUMMARY_KEYS = ("luma_p50", "clip_high", "saturation_mean", "shadow_hue_deg",
                "water_depth_span", "foam_contrast", "frame_ms", "draw_calls")
REVIEW_FILES = {"compare.png": "verdict.png", "metrics.json": "metrics.json", "meta.json": "meta.json"}


def load_targets():
    return json.loads(TARGETS_FILE.read_text(encoding="utf-8"))


def check_targets(metrics, *, reference=None):
    """Print PASS/FAIL per metric key against data/metric_targets.json. Returns True if all pass."""
    targets = load_targets()
    if reference is None:
        reference = any(key.startswith("delta_") for row in metrics.values() for key in row)
    if not targets.get("all_shots") or (reference and not targets.get("reference")):
        raise ValueError("missing metric targets")
    all_pass = True
    for shot_name, shot_metrics in metrics.items():
        buckets = [targets["all_shots"]]
        if reference:
            buckets.append(targets["reference"])
        if shot_name in targets:
            buckets.append(targets[shot_name])
        for bucket in buckets:
            for key, bounds in bucket.items():
                if key == "shadow_hue_deg":
                    count = shot_metrics.get("shadow_sample_count")
                    if type(count) is int and count == 0 and key not in shot_metrics:
                        print(f"N/A   {shot_name}.{key} (no colored shadow samples)")
                        continue
                    if "shadow_sample_count" in shot_metrics and (type(count) is not int or count <= 0):
                        raise ValueError(f"inconsistent {shot_name}.shadow_sample_count")
                val = shot_metrics.get(key)
                if type(val) not in (float, int) or not math.isfinite(val):
                    raise ValueError(f"missing or invalid metric {shot_name}.{key}")
                lo = bounds.get("min")
                hi = bounds.get("max")
                ok = (lo is None or val >= lo) and (hi is None or val <= hi)
                bound_str = ""
                if lo is not None and hi is not None:
                    bound_str = f"[{lo}, {hi}]"
                elif lo is not None:
                    bound_str = f">= {lo}"
                else:
                    bound_str = f"<= {hi}"
                label = "PASS" if ok else "FAIL"
                if ok and "warn_above" in bounds and val > bounds["warn_above"]:
                    label = "WARN"
                    bound_str += f" (normal <= {bounds['warn_above']})"
                measured = f"{val:.0f}" if key == "primitives" else f"{val:.4g}"
                print(f"{label}  {shot_name}.{key}={measured}  target={bound_str}")
                if not ok:
                    all_pass = False
    return all_pass


def capture_path(label):
    if (not label or label in {".", ".."} or label != label.strip() or label.endswith(".")
            or any(c in '<>:"/\\|?*' or ord(c) < 32 for c in label)):
        raise ValueError(f"invalid capture label: {label!r}")
    path = SS_ROOT / label
    if path.resolve().parent != SS_ROOT.resolve() or path.is_symlink():
        raise ValueError(f"capture path must stay in {SS_ROOT}: {label!r}")
    return path


def run(command, stage):
    print(f">> {stage}: {subprocess.list2cmdline(list(map(str, command)))}", flush=True)
    subprocess.run(command, check=True)


def git(*args):
    return subprocess.check_output(["git", "-C", str(ROOT), *args], text=True).strip()


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def metrics_line(folder, shots):
    with Image.open(folder / "compare.png") as comparison:
        comparison.verify()
    metrics = read_json(folder / "metrics.json")
    captured = set(read_json(folder / "shots.json"))
    if not captured or set(metrics) != captured or (shots and captured != set(shots)):
        raise ValueError(f"metrics and captured shots disagree in {folder}")
    for name, row in metrics.items():
        for key in ("luma_p50", "frame_ms", "draw_calls"):
            if not isinstance(row.get(key), (int, float)) or not math.isfinite(row[key]):
                raise ValueError(f"invalid metric {name}.{key} in {folder}")
    shot = next((s for s in SUMMARY_SHOTS if s in metrics), next(iter(metrics)))
    pairs = [f"{key}={metrics[shot][key]:.4g}" for key in SUMMARY_KEYS if key in metrics[shot]]
    return f"{shot} " + " ".join(pairs)


@contextmanager
def index_lock():
    # OS releases the lock if the process exits. Only the short index/publish step is serialized.
    with (SS_ROOT / ".round.lock").open("a+b") as lock:
        if os.name == "nt":
            import msvcrt
            lock.seek(0)
            msvcrt.locking(lock.fileno(), msvcrt.LK_LOCK, 1)
        else:
            import fcntl
            fcntl.flock(lock, fcntl.LOCK_EX)
        yield


def record_index(label, commit, metrics, publish=None):
    with index_lock():
        lines = INDEX.read_text(encoding="utf-8").splitlines()
        matches = []
        for i, line in enumerate(lines):
            cells = line.strip("|").split("|")
            if line.startswith("|") and len(cells) == 6 and cells[1].strip().casefold() == label.casefold():
                matches.append(i)
        if publish:
            if len(matches) != 1:
                raise ValueError(f"expected one reviewed index entry for {label}, found {len(matches)}")
            i = matches[0]
            fields = [s.strip() for s in lines[i].strip("|").split("|")]
            if len(fields) != 6 or fields[2] != commit or fields[4] != metrics:
                raise ValueError(f"capture and index disagree for {label}")
            if fields[-1] not in {"pending", "keep"}:
                raise ValueError(f"round {label} has verdict {fields[-1]}")
            date = datetime.date.fromisoformat(fields[0])
            if fields[-1] == "keep":
                publish(date)
                return
            fields[-1] = "keep"
            lines[i] = "| " + " | ".join(fields) + " |"
        else:
            if matches:
                raise ValueError(f"round label already indexed: {label}")
            header = next((i for i, line in enumerate(lines) if line.startswith("| Date | Label |")), None)
            if header is None:
                lines.extend(["", "| Date | Label | Commit | Change | Metrics | Verdict |", "|---|---|---|---|---|---|"])
                header = len(lines) - 2
            end = header + 2
            while end < len(lines) and lines[end].startswith("|"):
                end += 1
            lines.insert(end, f"| {datetime.date.today()} | {label} | {commit} | | {metrics} | pending |")
        with tempfile.TemporaryDirectory(dir=INDEX.parent) as temporary:
            updated = Path(temporary) / INDEX.name
            updated.write_text("\n".join(lines) + "\n", encoding="utf-8")
            published = publish(date) if publish else None
            try:
                updated.replace(INDEX)
            except OSError:
                if published:
                    published.rename(Path(temporary) / "unpublished")
                raise


def source_hash():
    """Include new runtime inputs even before they are added to the Git index."""
    hasher = hashlib.sha256()
    names = git("ls-files", "-z", "--cached", "--others", "--exclude-standard", "--",
                "project.godot", "scripts", "scenes", "data", "assets", "tools/shoot.gd")
    for name in sorted(names.split("\0")):
        path = ROOT / name
        if name and path.is_file() and not name.startswith("assets/models/source/") and not path.is_symlink():
            hasher.update(name.encode() + b"\0" + digest(path).encode())
    return hasher.hexdigest()


def attachment(folder, name):
    path = folder / name
    reserved = {n.casefold() for n in (*REVIEW_FILES, *REVIEW_FILES.values())}
    if (path.name != name or path.is_symlink() or path.resolve().parent != folder.resolve()
            or name.casefold() in reserved or not path.is_file() or not path.stat().st_size
            or path.suffix.lower() not in {".png", ".jpg", ".gif", ".mp4", ".json", ".md"}):
        raise ValueError(f"invalid or missing review attachment: {name}")
    return path


def attach(folder, names):
    with index_lock():
        meta = read_json(folder / "meta.json")
        rows = [line.strip("|").split("|") for line in INDEX.read_text(encoding="utf-8").splitlines()
                if line.startswith("|") and line.count("|") == 7]
        if meta["label"] != folder.name or not any(
                row[1].strip() == folder.name and row[-1].strip() == "pending" for row in rows):
            raise ValueError("only pending rounds can receive evidence")
        hashes = meta["evidence_sha256"]
        for name in names:
            value = digest(attachment(folder, name))
            if hashes.setdefault(name, value) != value:
                raise ValueError(f"reviewed attachment changed: {name}")
        with tempfile.TemporaryDirectory(dir=folder) as tmp:
            updated = Path(tmp) / "meta.json"
            updated.write_text(json.dumps(meta, indent=2), encoding="utf-8")
            updated.replace(folder / "meta.json")
    print("ATTACHED", *names)


def publish_files(folder, date, files, meta):
    def verify(directory):
        if read_json(directory / "meta.json") != meta:
            raise ValueError("round changed during promotion, review the updated evidence")
        for name, expected in meta["evidence_sha256"].items():
            if digest(directory / files[name]) != expected:
                raise ValueError(f"evidence changed since capture: {name}")

    dest = REVIEWS / f"{date}-{folder.name}"
    if dest.exists():
        verify(dest)
        for original, published in files.items():
            if not filecmp.cmp(folder / original, dest / published, shallow=False):
                raise ValueError(f"published evidence differs: {dest / published}")
        return
    with tempfile.TemporaryDirectory(dir=REVIEWS) as temporary:
        staged = Path(temporary) / "review"
        staged.mkdir()
        for original, published in files.items():
            shutil.copyfile(folder / original, staged / published)
        verify(staged)
        staged.rename(dest)
    return dest


def promote(folder, baseline, shots):
    meta = read_json(folder / "meta.json")
    if meta["label"] != folder.name or (baseline and meta["baseline"] != baseline):
        raise ValueError("requested label or baseline differs from the saved round")
    saved_shots = meta["shots"]
    if shots and shots != saved_shots:
        raise ValueError("requested shots differ from the saved round")
    metrics = metrics_line(folder, [] if saved_shots == ["all"] else saved_shots)
    files = REVIEW_FILES.copy()
    hashes = meta["evidence_sha256"]
    if not {"compare.png", "metrics.json"} <= hashes.keys():
        raise ValueError("incomplete evidence hashes")
    for name in hashes:
        if name not in ("compare.png", "metrics.json"):
            attachment(folder, name)
            files[name] = name

    record_index(folder.name, meta["git_commit"], metrics, lambda date: publish_files(folder, date, files, meta))
    print(f"METRICS  {metrics}\nPROMOTED {folder.name}")


def capture(folder, baseline, shots):
    if folder.resolve() == baseline.resolve():
        raise ValueError("round and baseline must have distinct labels")
    if not (baseline / "shots.json").is_file():
        raise ValueError(f"baseline missing: {baseline}. On the chosen base revision, capture it first with "
                         f"python tools/capture.py --script res://tools/shoot.gd -- {baseline.name} [shots...]")
    godot = os.getenv("GODOT") or shutil.which("godot") or shutil.which("godot4")
    if not godot:
        raise ValueError("set GODOT to the Godot executable")
    commit = git("rev-parse", "--short", "HEAD")
    meta = {"label": folder.name, "baseline": baseline.name, "git_commit": commit,
            "source_sha256": source_hash(),
            "reference_sha256": digest(REFERENCE) if REFERENCE.is_file() else None,
            "dirty": bool(git("status", "--porcelain")), "shots": shots or ["all"],
            "data_hash": "environment=" + digest(ROOT / "data/environment.json")[:8]
                         + " render=" + digest(ROOT / "data/render.json")[:8]}
    folder.mkdir(exist_ok=False)
    try:
        run([sys.executable, ROOT / "tools/capture.py", "--script", "res://tools/shoot.gd", "--", folder.name, *shots], "shoot")
        compare = [sys.executable, ROOT / "tools/compare_islet.py", baseline, folder, folder / "compare.png", "--diff"]
        if shots:
            compare.extend(["--shots", *shots])
        run(compare, "compare")
        measure = [sys.executable, ROOT / "tools/measure_islet.py", folder, folder / "metrics.json"]
        if meta["reference_sha256"]:
            measure.extend(["--reference", REFERENCE])
        run(measure, "measure")
        all_metrics = read_json(folder / "metrics.json")
        targets_ok = check_targets(all_metrics, reference=bool(meta["reference_sha256"]))
        metrics = metrics_line(folder, shots)
        meta["targets_ok"] = targets_ok
        meta["evidence_sha256"] = {name: digest(folder / name) for name in ("compare.png", "metrics.json", "shots.json")}
        (folder / "meta.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
        record_index(folder.name, commit, metrics)
    except BaseException:
        # mkdir above reserved this previously absent capture; make a failed label retryable.
        if folder.resolve().parent == SS_ROOT.resolve() and not folder.is_symlink():
            shutil.rmtree(folder)
        raise
    targets_line = "TARGETS ok" if targets_ok else "TARGETS FAIL"
    print(f"METRICS  {metrics}\n{targets_line}\nLABEL    {folder.name}  commit={commit}  dirty={meta['dirty']}")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("label", help="unique round label")
    parser.add_argument("baseline", nargs="?", help="label of the existing baseline capture")
    parser.add_argument("shots", nargs="*", help="preset subset")
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--attach", nargs="+", metavar="FILE", help="lock extra evidence in the pending capture folder")
    action.add_argument("--promote", action="store_true", help="publish a completed round from its saved files")
    args = parser.parse_args(argv)
    try:
        folder = capture_path(args.label)
        if args.attach:
            if args.baseline or args.shots:
                parser.error("use LABEL --attach FILE [FILE ...]")
            attach(folder, args.attach)
        elif args.promote:
            promote(folder, args.baseline, args.shots)
        else:
            if not args.baseline:
                parser.error("capture requires a baseline label")
            capture(folder, capture_path(args.baseline), args.shots)
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        print(f"round failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
