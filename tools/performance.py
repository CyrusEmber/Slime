"""Manual Slime GPU measurements. See docs/performance/README.md."""
import argparse
from datetime import datetime
import json
import math
from pathlib import Path
import platform
import re
from statistics import median
import subprocess
import sys

if __package__:
    from . import godot_process
else:
    import godot_process

ROOT = Path(__file__).resolve().parents[1]
HISTORY = Path("docs/performance/history")
BASELINES = Path("docs/performance/baselines")
WATER = ROOT / "docs/performance/water/runs"
CASES = ("game", "valley", "shore", "world", "water", "buoyancy", "ai")
SCRIPTS = {"water": "profile_water_render", "buoyancy": "profile_buoyancy_points", "ai": "profile_ai_lod"}
GAME_PATHS = ("scripts", "scenes", "project.godot", "assets", "data")


def git(*args):
    return subprocess.check_output(["git", "-c", f"safe.directory={ROOT.as_posix()}", *args],
                                   cwd=ROOT, encoding="utf8").strip()


def cpu_name():
    if sys.platform == "win32":
        import winreg
        with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, r"HARDWARE\DESCRIPTION\System\CentralProcessor\0") as key:
            return winreg.QueryValueEx(key, "ProcessorNameString")[0].strip()
    return platform.processor() or platform.machine()


def capture(case, folder, index):
    name = f"{folder.name}-{case}-{index}"
    script = SCRIPTS.get(case, "performance_visit")
    cmd = [godot_process.game_executable(), "--path", str(ROOT)]
    if case in SCRIPTS:
        cmd += ["--fixed-fps", "60"]
    cmd += ["--script", f"res://tools/{script}.gd", "--"]
    if case in ("water", "buoyancy"):
        WATER.mkdir(parents=True, exist_ok=True)
        cmd.append(name)
    elif case != "ai":
        cmd.append("--" + case)
    print(name, flush=True)
    try:
        result = godot_process.run(cmd, ROOT, 300, hidden_desktop=True)
    except subprocess.TimeoutExpired as error:
        (folder / f"{case}-{index}.log").write_bytes(error.output or b"")
        raise
    log = result.stdout.decode("utf8", errors="replace")
    (folder / f"{case}-{index}.log").write_bytes(result.stdout)
    if result.returncode or re.search(r"^(?:SCRIPT )?ERROR:|Assertion failed", log, re.M):
        lines = [line for line in log.splitlines() if "ERROR:" in line or "Assertion failed" in line]
        raise ValueError(f"exit {result.returncode} " + ("\n".join(lines)[:500] or log[-500:]))
    return parse(case, log, name)


def fields(line):
    return {key: float(value) for key, value in re.findall(r"(\w+)=(-?[\d.]+)", line)}


def parse(case, log, name):
    engine = next(line.split(" - ")[0] for line in log.splitlines() if line.startswith("Godot Engine"))
    device = next(line for line in log.splitlines() if "Using Device #" in line)
    metrics = {}
    if case in ("water", "buoyancy"):
        report = json.loads((WATER / (name + ".json")).read_text("utf8"))
        size = report["resolution"]
        if case == "water":
            samples = sorted(report["samples"])
            if len(samples) != 120 or samples[0] <= 0:
                raise ValueError("Invalid water samples")
            metrics = {"GPU P50": report["p50"], "GPU P95": report["p95"], "GPU P99": samples[118]}
        else:
            for count in ("64", "16", "1"):
                row = report["results"][count]["one"]
                metrics[count + " 物体 CPU P50"] = row["forces_us"]["p50"] / 1000
                metrics[count + " 物体 GPU 均值"] = row["total_ms"]["mean"]
    else:
        match = re.search(r"^DEVICE .* \((\d+), (\d+)\)", log, re.M)
        if not match:
            raise ValueError("Missing viewport")
        size = list(map(int, match.groups()))
        if case == "ai":
            rows = [fields(x) for x in log.splitlines() if x.startswith("TIME ")]
            if len(rows) != 4:
                raise ValueError("Incomplete AI route")
            for key, label in [("owner_ms", "AI 所属节点均值"), ("step_ms", "物理步均值"), ("p95_ms", "物理步 P95")]:
                metrics[label] = median(row[key] for row in rows)
        elif "PASS_VISIT=true" not in log:
            raise ValueError("Incomplete route")
        elif case == "world":
            row = fields(next(x for x in log.splitlines() if x.startswith("WORLD ")))
            metrics = {"建岛": row["build_ms"], "首帧": row["first_ms"],
                       "静态内存 MiB": row["memory_mb"], "内存变化 MiB": row["growth_mb"]}
        else:
            rows = {line.split(" fps=")[0]: fields(line) for line in log.splitlines() if line.startswith("PERF ")}
            if len(rows) != {"game": 1, "shore": 3, "valley": 8}[case]:
                raise ValueError("Incomplete route")
            for key, label in [("median", "帧 P50"), ("p95", "帧 P95"), ("p99", "帧 P99"), ("gpu", "GPU 均值")]:
                metrics[label] = median(row[key] for row in rows.values())
            for point, row in rows.items():
                if len(rows) > 1:
                    metrics[point[5:] + " P95"] = row["p95"]
    if any(not math.isfinite(v) or (v <= 0 and k != "内存变化 MiB") for k, v in metrics.items()):
        raise ValueError(f"Invalid metrics {metrics}")
    return [engine, device, size, cpu_name()], metrics


def history(root):
    records = {}
    for location in (HISTORY, BASELINES):
        for path in (root / location).glob("*/*.result.json"):
            row = json.loads(path.read_text("utf8"))
            records[row["id"], row["case"]] = row
    return [records[key] for key in sorted(records)]


def measure(case, folder, start):
    runs = [capture(case, folder, i) for i in range(start, start + 3)]
    env = runs[0][0]
    samples = [row for _, row in runs]
    if any(e != env or row.keys() != samples[0].keys() for e, row in runs):
        raise ValueError("Inconsistent environment or metrics")
    return env, samples, {k: median(row[k] for row in samples) for k in samples[0]}


def increase(values, ref):
    return max((v - ref[k]) / ref[k] for k, v in values.items() if k != "内存变化 MiB")


def changes_since(previous, current):
    if previous == current:
        return []
    if not all(re.fullmatch("[0-9a-f]{40}", sha) for sha in (previous, current)):
        return None
    try:
        return git("log", "--oneline", f"{previous}..{current}", "--", *GAME_PATHS).splitlines()
    except subprocess.CalledProcessError:
        return None


def record(case, folder, meta, baseline):
    result = dict(meta, case=case, baseline=baseline, id=folder.name)
    try:
        env, samples, values = measure(case, folder, 1)
        result.update(env=env, samples=samples, values=values)
        compatible = [r for r in reversed(history(ROOT)) if r["case"] == case and r.get("env") == env
                      and "error" not in r and r["values"].keys() == values.keys()]
        ref = next((r for r in compatible if r["baseline"]), None)
        if ref and not baseline:
            result["reference"] = ref["id"]
            if increase(values, ref["values"]) > 0.10:
                result["initial"] = samples
                again, samples, values = measure(case, folder, 4)
                if again != env:
                    raise ValueError("Retest device changed")
                result.update(samples=samples, values=values)
            if increase(values, ref["values"]) >= 0.05:
                previous = next(r for r in compatible if increase(r["values"], ref["values"]) < 0.05)
                result["last_good"] = previous["id"]
                result["commits"] = changes_since(previous["commit"], meta["commit"])
        print(values, flush=True)
    except (ValueError, KeyError, TypeError, IndexError, StopIteration, OSError, subprocess.SubprocessError) as exc:
        result["error"] = str(exc) or "Missing measurement"
        print(case, result["error"], flush=True)
    target = ROOT / BASELINES / folder.name if baseline and "error" not in result else folder
    target.mkdir(parents=True, exist_ok=True)
    path = folder / (case + ".pending")
    path.write_text(json.dumps(result, ensure_ascii=False, indent=2), "utf8")
    path.rename(target / (case + ".result.json"))
    return "error" not in result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("case", choices=(*CASES, "all"))
    parser.add_argument("--baseline", action="store_true")
    args = parser.parse_args()
    now = datetime.now().astimezone()
    folder = ROOT / HISTORY / now.strftime("%Y%m%d-%H%M%S")
    folder.mkdir(parents=True)
    meta = dict(time=now.isoformat(timespec="seconds"), commit=git("rev-parse", "HEAD"),
                dirty=bool(git("status", "--porcelain", "--", *GAME_PATHS)))
    cases = CASES if args.case == "all" else (args.case,)
    return int(not all([record(case, folder, meta, args.baseline) for case in cases]))


if __name__ == "__main__":
    sys.exit(main())
