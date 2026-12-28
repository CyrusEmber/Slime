"""Shore diagnostics. Keep these instrumented runs separate from real-time references."""
import argparse
import csv
import json
import math
import statistics
from pathlib import Path

if __package__:
    from . import activity_route as route
else:
    import activity_route as route


def stats(values):
    series = sorted(values)
    if not series:
        return None
    return [len(series), *(round(v, 3) for v in (statistics.mean(series), statistics.median(series),
                                               series[int(.95 * len(series))], series[-1]))]


def analyze(log, *, retain_failed=False):
    env, marks, frames = route.parse(log, shore=True)
    rows, gpu = [], []
    for line in log.splitlines():
        if line.startswith("SHORE_ROWS "):
            rows.extend(json.loads(line[11:]))
        if line.startswith("SHORE_GPU "):
            gpu.extend(json.loads(line[10:]))
    start = {name: i for i, name in marks}
    if (env.get("capture") or env.get("scale") != 1 or env.get("rate") != 60 or env.get("msaa") != 2
            or env.get("size") != "(3840, 2160)" or not gpu or len(rows) != start["gate"] - start["bank"]):
        raise ValueError("Incomplete shore profile")
    previous = -1
    for index, frame, timings in gpu:
        if (not start["bank"] <= index < start["gate"] or frame < previous or timings.get("Total", 0) <= 0
                or any(not math.isfinite(t) or t < 0 for t in timings.values())):
            raise ValueError("Invalid GPU timestamp")
        previous = frame
    groups = {}
    for i, row in enumerate(rows, start["bank"]):
        label = "bank" if i < start["dry"] else "dry"
        if (row["frame"] != i or row["stage"] != label or type(row["contact"]) is not bool
                or (row["air"] and row["air_width"] != 3840)
                or any(not math.isfinite(row[k]) or row[k] < 0 for k in
                       ("steps", "physics_us", "draw_compiles", "render_cpu", "draws", "shadows"))):
            raise ValueError("Misaligned shore data")
        row.update(ms=frames[i][0] / 1000, gpu=frames[i][1], tick=frames[i][-1])
        key = label + ("_wet" if row["contact"] else "_dry")
        groups.setdefault(key, []).append(row)
    valid = "bank_wet" in groups and "dry_dry" in groups and not rows[-1]["contact"]
    if env.get("dry_control"):
        valid = valid and len(rows) >= 24 and all(r["stage"] == "dry" and not r["contact"] for r in rows[-24:])
    if not valid and not retain_failed:
        raise ValueError("Missing contact or exit")
    result = {"exit_verified": valid}
    for key, part in groups.items():
        result[key] = {k: stats(r[k] for r in part if r[k] >= 0) for k in
                       ("ms", "gpu", "physics_us", "render_cpu", "steps", "draws", "shadows", "air_gpu", "air_cpu")}
        peak = max(part, key=lambda r: r["ms"])
        steps = sum(r["steps"] for r in part)
        physics_ms = sum(r["physics_us"] for r in part) / (1000 * steps) if steps else None
        result[key].update(peak=peak, physics_ms_per_step=physics_ms, compiles=sum(r["draw_compiles"] for r in part),
                           long=sum(r["ms"] > 25 for r in part), air=sum(r["air"] for r in part))
    result["transitions"] = [
        {k: row[k] for k in ("frame", "tick", "stage", "air", "air_width", "contact", "depth", "drops",
                              "sheltered", "mirror", "draw_compiles", "ms", "gpu", "shadows")}
        for i, row in enumerate(rows)
        if not i or row["draw_compiles"] or any(row[k] != rows[i - 1][k] for k in
            ("stage", "air", "air_width", "contact", "drops", "sheltered", "mirror"))]
    result["water"] = {k: stats(r[k] for _, _, r in gpu if k in r) for k in sorted(set().union(*(r for _, _, r in gpu)))}
    return result, rows, gpu


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--log", type=Path, help="Analyze a saved run without launching Godot")
    mode.add_argument("--fixed", action="store_true", help="Use 60 fixed steps for paired behavioral comparisons")
    parser.add_argument("--dry-control", action="store_true", help="Walk to dry ground beyond the ford, require 24 dry frames")
    args = parser.parse_args()
    if args.folder.exists():
        parser.error("Use a new output folder")
    if args.log:
        if args.dry_control:
            parser.error("The log determines the return target")
        log = args.log.read_text("utf8")
    else:
        g = route.godot_process
        timing = ["--fixed-fps", "60"] if args.fixed else []
        control = ["--dry-control"] if args.dry_control else []
        process = g.run([g.game_executable(), "--path", str(route.ROOT), "--resolution", "3840x2160", *timing,
                         "--script", route.SCRIPT, "--", "--real", "--shore", *control], route.ROOT, 600, hidden_desktop=True)
        log = process.stdout.decode("utf8", "replace")
        if process.returncode:
            parser.error(log[-1500:])
    result, rows, gpu = analyze(log, retain_failed=True)
    args.folder.mkdir(parents=True)
    with (args.folder / "shore.csv").open("w", encoding="utf8", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=rows[0].keys())
        writer.writeheader()
        writer.writerows(rows)
    clock = "external" if args.log else ("fixed_60" if args.fixed else "real_time")
    summary = dict(environment=route.parse(log, shore=True)[0], clock=clock,
                   columns=["count", "mean", "median", "p95", "max"],
                   phases=result, water_observations=gpu)
    (args.folder / "shore.json").write_text(json.dumps(summary, indent=2), "utf8")
    if not result["exit_verified"]:
        parser.error("Missing contact or exit. Diagnostic files retained, exclude this run from acceptance.")
    print(json.dumps(result))


if __name__ == "__main__":
    main()
