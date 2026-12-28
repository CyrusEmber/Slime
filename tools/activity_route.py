"""Run a live camera route and emit a direction-aware CSV heatmap and replay index."""
import argparse
import csv
import json
import math
from pathlib import Path
import statistics
import subprocess

if __package__:
    from . import godot_process
else:
    import godot_process

ROOT = Path(__file__).resolve().parents[1]
LABELS = ("spawn", "climb", "return", "bank", "dry", "gate", "town", "grove", "weather", "revive")
MEMORY_STAGES = LABELS + ("checkpoint", "gate_1", "checkpoint_1", "gate_2", "checkpoint_2",
                          "gate_3", "checkpoint_3", "unloaded")
MEMORY_COUNTERS = ("cpu", "gpu", "reserved_cpu", "reserved_gpu", "resources", "peak_cpu", "peak_gpu",
                   "renderer_bytes", "static_bytes", "peak_static_bytes", "resources_loaded", "tick")
STRIDE = 8
DIRECTIONS = ("N", "NE", "E", "SE", "S", "SW", "W", "NW")
SCRIPT = "res://tools/profile_activity_route.gd"


EVENTS = {
    "spawn": "laboratory arrival", "climb": "stairs and cave exit", "return": "re-enter laboratory",
    "bank": "enter canal", "dry": "return to dry floor", "gate": "teleport to gate",
    "town": "new city camera", "grove": "forest sweep", "weather": "rain at 22:00",
    "revive": "checkpoint respawn",
}


def parse(log, *, shore=False):
    """A truncated print stream must never qualify as a reference."""
    if "ROUTE_RESIDENCY " in log:
        raise ValueError("Memory counters cannot be used for timings")
    frames, markers, meta = [], [], {}
    for line in log.splitlines():
        prefix, _, data = line.partition(" ")
        if prefix == "ROUTE_META":
            if meta:
                raise ValueError("Multiple route recordings")
            meta = json.loads(data)
        elif prefix == "ROUTE_MARKERS":
            if markers:
                raise ValueError("Multiple checkpoint streams")
            markers = json.loads(data)
        elif prefix == "ROUTE_FRAMES":
            frames.extend(json.loads(data))
    if (log.splitlines().count("PASS_ACTIVITY_ROUTE=true") != 1 or "PASS_ACTIVITY_ROUTE=false" in log
            or "ERROR:" in log or not isinstance(meta, dict) or not meta
            or not isinstance(markers, list)
            or any(not isinstance(r, list) or len(r) != 2 or type(r[0]) is not int for r in markers)
            or tuple(row[1] for row in markers) != LABELS):
        raise ValueError("Missing checkpoint or failed route")
    if (meta.get("diagnostics") == "shore") != shore or (not shore and "SHORE_ROWS " in log):
        raise ValueError("Keep shore diagnostics separate from timing references")
    starts = [row[0] for row in markers] + [len(frames)]
    if meta.get("frames") != len(frames):
        raise ValueError("Incomplete frame stream")
    if starts[0] or any(a >= b for a, b in zip(starts, starts[1:])):
        raise ValueError("Empty or out-of-order checkpoint")
    if any(not isinstance(f, list) or len(f) != 11 or not all(type(v) in (float, int) and math.isfinite(v) for v in f)
           or f[0] <= 0 or f[1] < 0 or type(f[-1]) is not int or f[-1] < 0 for f in frames):
        raise ValueError("Invalid sample")
    if any(a[-1] > b[-1] for a, b in zip(frames, frames[1:])):
        raise ValueError("Out-of-order physics tick")
    if not any(f[1] > 0 for f in frames):
        raise ValueError("No GPU timing")
    return meta, markers, frames


def cell(frame):
    _, _, x, y, z, dx, dz, *_ = frame
    octant = math.floor(math.atan2(dx, -dz) * 4 / math.pi + 0.5) % 8
    return (math.floor(x / STRIDE), math.floor(y / STRIDE), math.floor(z / STRIDE), DIRECTIONS[octant])


def distribution(frames, indices):
    times = sorted(frames[i][0] / 1000 for i in indices)
    return dict(samples=len(indices), fps=round(len(indices) * 1000 / sum(times), 2),
                p50_ms=round(statistics.median(times), 3), p95_ms=times[int(.95 * len(times))],
                gpu_ms=round(statistics.mean(frames[i][1] for i in indices), 3))


def report(meta, markers, frames, expected=()):
    rows = {}
    stages = {}
    for (start, label), (stop, _) in zip(markers, markers[1:] + [[len(frames), None]]):
        indices = range(start, stop)
        stages[label] = dict(distribution(frames, indices), first=start, last=stop - 1)
        for i in indices:
            key = (label, *cell(frames[i]))
            rows.setdefault(key, []).append(i)
    cells = []
    for key in sorted(set(rows).union(expected)):
        label, x, y, z, direction = key
        indices = rows.get(key, [])
        data = dict(segment=label, event=EVENTS[label], x=x, y=y, z=z, direction=direction, samples=len(indices))
        if indices:
            data.update(distribution(frames, indices))
            worst = max(indices, key=lambda i: frames[i][0])
            # Keep the worst contiguous visit. A return may pass through the same cell.
            left = right = indices.index(worst)
            while left and indices[left - 1] == indices[left] - 1:
                left -= 1
            while right + 1 < len(indices) and indices[right + 1] == indices[right] + 1:
                right += 1
            start = stages[label]["first"]
            data.update(first=indices[left], last=indices[right], peak=worst, event_frame=worst - start,
                        event_tick=frames[worst][-1] - frames[start][-1], tick=frames[worst][-1],
                        peak_ms=frames[worst][0] / 1000)
        data["coverage"] = "missing" if not indices else "sparse" if len(indices) < 5 else "sampled"
        cells.append(data)
    return dict(environment=meta, cell_metres=STRIDE, stages=stages, heatmap=cells)


def parse_residency(log):
    lines = log.splitlines()
    output = [line.removeprefix("ROUTE_RESIDENCY ") for line in lines if line.startswith("ROUTE_RESIDENCY ")]
    if (len(output) != 1 or lines.count("PASS_ACTIVITY_RESIDENCY=true") != 1 or "ERROR:" in log
            or "PASS_ACTIVITY_RESIDENCY=false" in log or "ROUTE_FRAMES " in log):
        raise ValueError("Incomplete or mixed memory run")
    data = json.loads(output[0])
    rows = data.get("samples") if isinstance(data, dict) else None
    if (not isinstance(rows, list) or not isinstance(data.get("environment"), dict)
            or not all(isinstance(row, dict) for row in rows)
            or tuple(row.get("stage") for row in rows) != MEMORY_STAGES):
        raise ValueError("Missing memory checkpoint")
    for row in rows:
        if (any(type(row.get(k)) is not int or row[k] < 0 for k in MEMORY_COUNTERS)
                or any(row[f"peak_{k}"] < row[k] + row[f"reserved_{k}"] for k in ("cpu", "gpu"))
                or row["peak_static_bytes"] < row["static_bytes"]):
            raise ValueError("Invalid memory counters")
    if not any(row["renderer_bytes"] > 0 for row in rows) or any(
            a["tick"] > b["tick"] for a, b in zip(rows, rows[1:])):
        raise ValueError("Unavailable renderer or out-of-order memory readings")
    if rows[-1]["reserved_cpu"] or rows[-1]["reserved_gpu"]:
        raise ValueError("Pending reads after world exit")
    return data


def capture(seed=2485, terrain=None, *, residency=False):
    command = [godot_process.game_executable(), "--path", str(ROOT), "--resolution", "3840x2160",
               "--script", SCRIPT, "--", "--real", f"--seed={seed}"]
    if terrain is not None:
        command.append(f"--terrain-seed={terrain}")
    if residency:
        command.append("--residency")
    result = godot_process.run(command, ROOT, 600, hidden_desktop=True)
    log = result.stdout.decode("utf8", "replace")
    if result.returncode:
        raise RuntimeError(log[-1800:])
    return parse_residency(log) if residency else parse(log)


def select(folder, index):
    summary = json.loads((folder / "report.json").read_text("utf8"))
    frames = json.loads((folder / "frames.json").read_text("utf8"))
    if not 0 <= index < len(summary["heatmap"]):
        raise ValueError("Unknown heatmap cell")
    selected = summary["heatmap"][index]
    env = summary["environment"]
    if env.get("capture") or len(frames) != env.get("frames"):
        raise ValueError("Incomplete or untimed report")
    if "peak" not in selected:
        return env, selected, None
    pos = selected["peak"]
    stage = summary["stages"][selected["segment"]]
    if not 0 <= stage["first"] <= selected["first"] <= pos <= selected["last"] <= stage["last"] < len(frames):
        raise ValueError("Corrupt replay interval")
    frame = frames[pos]
    if (cell(frame) != tuple(selected[k] for k in ("x", "y", "z", "direction"))
            or frame[-1] != selected["tick"] or frame[0] / 1000 != selected["peak_ms"]):
        raise ValueError("Report references a different frame stream")
    return env, selected, frame


def replay(env, selected, runner=capture):
    """Re-run the inputs from world creation. Match the visit by event, pose, then relative simulation time."""
    if env.get("protocol") != 2 or env.get("capture") or not selected.get("samples"):
        raise ValueError("Replay needs a measured cell and versioned configuration")
    meta, markers, frames = runner(env["seed"], env["terrain_seed"])
    if {k: v for k, v in meta.items() if k != "frames"} != {k: v for k, v in env.items() if k != "frames"}:
        raise ValueError("Replay settings changed")
    summary = report(meta, markers, frames)
    match = next((row for row in summary["heatmap"] if all(
        selected[k] == row[k] for k in ("segment", "x", "y", "z", "direction"))), None)
    if not match:
        raise ValueError("Repeat visit missed the selected cell or direction")
    stage = summary["stages"][selected["segment"]]
    start = stage["first"]
    target = frames[start][-1] + selected["event_tick"]
    visits = (i for i in range(start, stage["last"] + 1)
              if cell(frames[i]) == tuple(match[k] for k in ("x", "y", "z", "direction")))
    closest = min(visits, key=lambda i: (abs(frames[i][-1] - target),
                                         abs(i - start - selected["event_frame"])))
    # A sweep can return to the same cell with the same direction. The
    # overall worst frame can belong to another visit. Keep both explicit.
    left = right = closest
    key = cell(frames[closest])
    while left > start and cell(frames[left - 1]) == key:
        left -= 1
    while right < stage["last"] and cell(frames[right + 1]) == key:
        right += 1
    visit = range(left, right + 1)
    peak = max(visit, key=lambda i: frames[i][0])
    observed = dict(match, first=left, last=right, peak=peak, event_frame=peak - start,
                    event_tick=frames[peak][-1] - frames[start][-1], tick=frames[peak][-1],
                    peak_ms=frames[peak][0] / 1000, coverage="sparse" if len(visit) < 5 else "sampled")
    observed.update(distribution(frames, visit))
    return dict(observed=observed, cell_peak=match["peak"], frame=closest, delta_ticks=frames[closest][-1] - target,
                sample=frames[closest], peak=frames[peak])


def matrix(cells):
    """Index rows link to --inspect. Missing and sparse never receive a fast rating."""
    sampled = [row["p95_ms"] for row in cells if row["coverage"] == "sampled"]
    bands = statistics.quantiles(sampled, n=4) if len(sampled) > 1 else sampled
    text = ["# Camera heatmap", "", "P95 quartiles low to high · ░ ▒ ▓ █ · ? sparse · – missing", "",
            "Use --inspect N to read a peak. Use --replay N to repeat its route and match the same visit.", "",
            "| Replay | Route | Cell X/Y/Z | Facing | n | P95 ms | Cost |",
            "|---:|---|---|---|---:|---:|---|"]
    for index, row in enumerate(cells):
        mark = "–" if not row["samples"] else "?"
        if row["coverage"] == "sampled":
            mark = "░▒▓█"[sum(row["p95_ms"] > x for x in bands)]
        text.append(f"| {index} | {row['segment']} | {row['x']}/{row['y']}/{row['z']} | "
                    f"{row['direction']} | {row['samples']} | {row.get('p95_ms', '')} | {mark} |")
    return "\n".join(text) + "\n"


def write_report(folder, parsed, expected=()):
    meta, markers, frames = parsed
    summary = report(meta, markers, frames, expected)
    if meta.get("capture"):
        raise ValueError("Capture time is not a performance measurement")
    folder.mkdir(parents=True, exist_ok=False)
    (folder / "heatmap.md").write_text(matrix(summary["heatmap"]), "utf8")
    (folder / "frames.json").write_text(json.dumps(frames), "utf8")
    (folder / "report.json").write_text(json.dumps(summary, indent=2), "utf8")
    with (folder / "heatmap.csv").open("w", encoding="utf8", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=list(dict.fromkeys(k for row in summary["heatmap"] for k in row)))
        writer.writeheader()
        writer.writerows(summary["heatmap"])
    return summary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="New output folder, never a baseline")
    parser.add_argument("--compare", type=Path, help="Prior report.json for missing coverage")
    parser.add_argument("--seed", type=int, default=2485, help="Game RNG and weather seed")
    parser.add_argument("--terrain-seed", type=int, help="Separate terrain stress run")
    actions = parser.add_mutually_exclusive_group()
    actions.add_argument("--inspect", type=int, help="Print the selected interval and peak without launching the game")
    actions.add_argument("--replay", type=int, help="Re-run the complete route and match this visit without writing")
    actions.add_argument("--residency", action="store_true", help="Measure memory on a separate untimed run")
    args = parser.parse_args()
    if args.residency:
        if args.compare or args.folder.exists():
            parser.error("Use a new folder without a timing reference")
        try:
            data = capture(args.seed, args.terrain_seed, residency=True)
            args.folder.mkdir(parents=True, exist_ok=False)
            (args.folder / "residency.json").write_text(json.dumps(data, indent=2), "utf8")
        except (OSError, RuntimeError, ValueError, subprocess.TimeoutExpired) as exc:
            parser.error(str(exc))
        for row in data["samples"]:
            print(row["stage"], row["static_bytes"], row["renderer_bytes"], row["cpu"], row["gpu"])
        return
    if args.inspect is not None or args.replay is not None:
        try:
            env, selected, frame = select(args.folder, args.inspect if args.inspect is not None else args.replay)
            print(json.dumps(dict(environment=env, cell=selected, sample=frame)))
            if args.replay is not None:
                print(json.dumps(replay(env, selected)))
        except (OSError, ValueError, KeyError, RuntimeError, subprocess.TimeoutExpired) as exc:
            parser.error(str(exc))
        return
    expected = set()
    if args.compare:
        reference = json.loads(args.compare.read_text("utf8"))
        expected = {(r["segment"], r["x"], r["y"], r["z"], r["direction"]) for r in reference["heatmap"]}
    if args.folder.exists():
        parser.error("Choose a new folder")
    try:
        summary = write_report(args.folder, capture(args.seed, args.terrain_seed), expected)
    except (RuntimeError, ValueError, subprocess.TimeoutExpired) as exc:
        parser.error(str(exc))
    for label, stats in summary["stages"].items():
        print(label, stats)


if __name__ == "__main__":
    main()
