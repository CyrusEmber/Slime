"""Slime performance measurements and commit checks. See docs/performance/README.md."""
import argparse
from datetime import datetime
import hashlib
import json
import math
from pathlib import Path
import platform
import os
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
LIMITS = Path("docs/performance/limits")
WATER = ROOT / "docs/performance/water/runs"
CASES = ("game", "valley", "shore", "world", "water", "buoyancy", "ai", "gpu")
SCRIPTS = {"water": "profile_water_render", "buoyancy": "profile_buoyancy_points", "ai": "profile_ai_lod",
           "gpu": "profile_gpu_route"}
GPU_SITES = {"spawn": "出生点", "edge": "林缘", "dense": "密林"}
GPU_INPUTS = ("project.godot", "scenes/play_test.tscn", "tools/profile_gpu_route.gd",
              "scripts/render/lab_stone.gd", "scripts/environment/crest_simulation.gd",
              "scripts/materials/material_library.gd", "scripts/environment/weather_surfaces.gd",
              "scripts/pcg/forest_hlod.gd", "scripts/pcg/valley_cover.gd",
              "assets/shaders/environment/crest_fields.glsl", "assets/shaders/environment/ember_lab.gdshader",
              "assets/shaders/environment/valley_ground.gdshader", "assets/shaders/environment/meadow.gdshader",
              "assets/shaders/environment/beach_foliage.gdshaderinc")
GAME_PATHS = ("scripts", "scenes", "project.godot", "assets", "data")
CHECK_PATHS = (*GAME_PATHS, "addons", "engine", "localization", "production/runtime",
               "tools/performance.py", "tools/godot_process.py", "tools/performance_visit.gd",
               "tools/profile_valley.gd", "tools/measure_island_water.gd",
               *(f"tools/{script}.gd" for script in SCRIPTS.values()),
               "docs/performance/baselines")


def machine_key():
    # Keep the Windows installation ID and computer name out of shared reports.
    identity = platform.node()
    if sys.platform == "win32":
        import winreg
        with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, r"SOFTWARE\Microsoft\Cryptography") as key:
            identity = winreg.QueryValueEx(key, "MachineGuid")[0]
    if not identity:
        raise ValueError("Missing computer identity")
    return hashlib.sha256(("Slime/performance/v1/" + identity).encode()).hexdigest()[:20]


def git(*args):
    return subprocess.check_output(["git", "-c", f"safe.directory={ROOT.as_posix()}", *args],
                                   cwd=ROOT, encoding="utf8").strip()


def staged_tree():
    # Godot reads the working directory. Refuse to certify a different runtime.
    dirty = git("diff", "--name-only", "--", *CHECK_PATHS)
    extra = git("ls-files", "--others", "--exclude-standard", "--", *CHECK_PATHS)
    if dirty or extra:
        raise SystemExit("Performance inputs differ from the index. Stage or set aside these files:\n"
                         + "\n".join((dirty + "\n" + extra).strip().splitlines()[:12]))
    return git("write-tree")


def affected_cases(paths):
    selected = set()
    for path in paths:
        p = path.lower()
        if p.startswith("docs/performance/baselines/"):
            return CASES
        if p.startswith(("docs/", "openspec/", "tests/")) or p.endswith(".md"):
            continue
        if re.match(r"scripts/biomes/[^/]+/(actor|encounter)\.", p) or p.startswith((
                         "scripts/ai/", "scripts/activity/", "scripts/pcg/croft_guard",
                         "scripts/pcg/croft_resident", "scripts/pcg/resident_", "scripts/pcg/wildlife",
                         "scripts/pcg/valley_wildlife", "scripts/environment/quadruped_",
                         "scripts/environment/mainland_dragon", "scripts/environment/meadow_pose",
                         "engine/modules/slime_jolt/slime_activity_", "tools/profile_ai_lod")):
            selected.add("ai")
        elif p.startswith(("data/crest", "engine/modules/slime_jolt/slime_water_",
                           "tools/profile_water", "tools/profile_buoyancy")) or (
                p.startswith(("scripts/", "assets/")) and
                re.search(r"[/_](crest|water|buoyancy|floating)(?:[_.0-9/]|$)", p)):
            selected.update(("water", "buoyancy"))
        elif re.match(r"assets/models/biomes/[^/]+/(trees?|brush)\.", p) or p.startswith((
                           "scripts/render/", "scripts/materials/", "assets/shaders/", "scripts/gen/vegetation",
                           "scripts/pcg/forest", "scripts/pcg/valley_cover", "scripts/pcg/valley_flora",
                           "scripts/pcg/valley_shrub", "scripts/pcg/shrub_", "scripts/pcg/tree_",
                           "scripts/environment/vegetation", "scripts/environment/tree_",
                           "scripts/environment/meadow_", "tools/profile_gpu_route")):
            selected.update(("gpu", "valley"))
        elif p.startswith(("scripts/gen/", "scripts/pcg/", "data/entries.json", "data/presets/")):
            selected.update(("game", "world"))
        else:
            return CASES
    return tuple(c for c in CASES if c in selected)


def cache_key(tree):
    # Include the measured runtime, probes and references, ignoring unrelated documentation.
    entries = []
    for entry in git("ls-tree", "-r", "-z", tree).split("\0"):
        path = entry.partition("\t")[2]
        if path.startswith("docs/performance/baselines/") or (
                not path.startswith(("docs/", "tests/", "openspec/")) and not path.endswith(".md")):
            entries.append(entry)
    exe = Path(godot_process.game_executable()).resolve(strict=True)
    stat = exe.stat()
    config = [entries, machine_key(), cpu_name(), str(exe), stat.st_size, stat.st_mtime_ns,
              os.getenv("GODOT_RENDERING_DEVICE"), os.getenv("VK_DRIVER_FILES")]
    if sys.platform == "win32":
        import ctypes
        user = ctypes.windll.user32
        config.extend([user.GetSystemMetrics(0), user.GetSystemMetrics(1)])
        device = ctypes.create_string_buffer(840)  # DISPLAY_DEVICEW
        ctypes.c_uint32.from_buffer(device).value = len(device)
        if not user.EnumDisplayDevicesW(None, 0, device, 0):
            return None
        config.append(device.raw.hex())
    return hashlib.sha256(json.dumps(config).encode()).hexdigest()


def reusable(case, key, rows):
    if not key:
        return None
    local = [r for r in reversed(rows) if r["case"] == case and r.get("machine") == machine_key()]
    last = next((r for r in local if r.get("cache_key") == key), None)
    if not last or any(k in last for k in ("error", "check_failure", "proposed_limits")):
        return None
    ref = next((r for r in local if r["baseline"] and r.get("env") == last["env"]), None)
    if not ref or last.get("reference") != ref["id"]:
        return None
    _, limits = active_limits(ref)
    if limits != {**last["limits"], **last.get("tightened", {})}:
        return None
    return last["id"]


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
    if case == "gpu":
        cmd += ["--resolution", "3840x2160", "--gpu-profile", "--disable-vsync", "--quit-after", "1100"]
    cmd += ["--script", f"res://tools/{script}.gd", "--"]
    if case in ("water", "buoyancy"):
        WATER.mkdir(parents=True, exist_ok=True)
        cmd.append(name)
    elif case not in ("ai", "gpu"):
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


VRAM = {"peak_mib": "显存峰值 MiB", "texture_mib": "末帧纹理 MiB", "buffer_mib": "末帧缓冲区 MiB"}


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
        if case == "gpu":
            rows = [line for line in log.splitlines() if line.startswith("GPU_ROUTE ")]
            if (size != [3840, 2160] or "PASS_GPU_ROUTE=true" not in log.splitlines()
                    or [line.split()[1] for line in rows] != list(GPU_SITES)):
                raise ValueError("Incomplete 4K GPU route")
            for line, site in zip(rows, GPU_SITES.values()):
                row = fields(line)
                if row.get("frames") != 120:
                    raise ValueError(f"Incomplete GPU samples at {site}")
                for key, label in [("mean", "GPU 均值"), ("p95", "GPU P95"), ("water", "水体"),
                                   ("depth", "深度预通道"), ("opaque", "不透明")]:
                    metrics[f"{site} {label}"] = row.get(key, 0)
        elif case == "ai":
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
    usage = next((fields(line) for line in log.splitlines() if line.startswith("VRAM ")), None)
    if usage is not None:
        metrics.update({label: usage[key] for key, label in VRAM.items()})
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


def gpu_inputs():
    return {name: (ROOT / name).stat().st_mtime_ns for name in GPU_INPUTS}


def measure(case, folder, start, count, inputs=None):
    runs = []
    for i in range(start, start + count):
        runs.append(capture(case, folder, i))
        if inputs is not None:
            current = gpu_inputs()
            changed = [name for name in inputs if inputs[name] != current[name]]
            if changed:
                raise ValueError("GPU inputs changed during measurement: " + ", ".join(changed))
    env = runs[0][0]
    samples = [row for _, row in runs]
    if any(e != env or row.keys() != samples[0].keys() for e, row in runs):
        raise ValueError("Inconsistent environment or metrics")
    return env, samples, {k: median(row[k] for row in samples) for k in samples[0]}


def deltas(values, ref):
    return {k: (v - ref[k]) / ref[k] for k, v in values.items() if k in ref and k != "内存变化 MiB"}


def increase(values, ref):
    return max(deltas(values, ref).values())


def active_limits(ref):
    # One independent ratchet per explicit reference. Historical samples stay immutable.
    path = ROOT / LIMITS / ref["machine"] / (ref["id"] + "-" + ref["case"] + ".json")
    values = ref["values"]
    if path.exists():
        saved = json.loads(path.read_text("utf8"))
        if saved["env"] != ref["env"] or saved["values"].keys() != values.keys():
            raise ValueError("Incompatible local performance limits")
        if any(not math.isfinite(v) or v > values[k] or (v <= 0 and k != "内存变化 MiB")
               for k, v in saved["values"].items()):
            raise ValueError("Invalid local performance limits")
        values = saved["values"]
    return path, values


def tightened_limits(limits, first, second):
    updated = limits.copy()
    for key, old in limits.items():
        if key == "内存变化 MiB" or key not in first or key not in second:
            continue
        slower = max(first[key], second[key])
        if (old - slower) / old > 0.05:
            updated[key] = slower
    return updated


def changes_since(previous, current):
    if previous == current:
        return []
    if not all(re.fullmatch("[0-9a-f]{40}", sha) for sha in (previous, current)):
        return None
    try:
        return git("log", "--oneline", f"{previous}..{current}", "--", *GAME_PATHS).splitlines()
    except subprocess.CalledProcessError:
        return None


def save_limits(folder, result, target_limits):
    path = folder / (result["case"] + ".pending")
    target_limits.parent.mkdir(parents=True, exist_ok=True)
    result["tightened"] = result.pop("proposed_limits")
    values = {**result["limits"], **result["tightened"]}
    path.write_text(json.dumps(dict(env=result["env"], values=values, source=result["id"]),
                               ensure_ascii=False, indent=2), "utf8")
    path.replace(target_limits)
    path.write_text(json.dumps(result, ensure_ascii=False, indent=2), "utf8")
    path.replace(folder / (result["case"] + ".result.json"))
    print(result["case"], "Tightened", result["tightened"], flush=True)


def record(case, folder, meta, baseline, check=False, pending=None, *, full=False):
    result = dict(meta, case=case, baseline=baseline, id=folder.name, machine=machine_key())
    try:
        inputs = gpu_inputs() if case == "gpu" else None
        count = 3 if baseline or full else 1
        env, samples, values = measure(case, folder, 1, count, inputs)
        result.update(env=env, samples=samples, values=values)
        compatible = [r for r in reversed(history(ROOT)) if r["case"] == case and r.get("env") == env
                      and r.get("machine") == result["machine"]
                      and "error" not in r
                      and r["values"].keys() - VRAM.values() == values.keys() - VRAM.values()]
        ref = next((r for r in compatible if r["baseline"]), None)
        if check and not ref:
            result["check_failure"] = (f"No matching baseline on this computer. Review the setup, then run "
                                       f"python -B tools/performance.py {case} --baseline")
        if ref and not baseline:
            result["reference"] = ref["id"]
            target_limits, limits = active_limits(ref)
            result["limits"] = limits
            first = values
            changes = deltas(first, limits)
            regression = max(changes.values()) > 0.10
            if full and (regression or min(changes.values()) < -0.05):
                result["retest"] = "regression" if regression else "improvement"
                result["initial"] = samples
                again, samples, values = measure(case, folder, count + 1, count, inputs)
                if again != env or values.keys() != result["values"].keys():
                    raise ValueError("Retest environment or metrics changed")
                result.update(samples=samples, values=values)
                changes = deltas(values, limits)
            if check:
                failures = [f"{key} {limits[key]:.3f} -> {values[key]:.3f} ({delta:+.1%})"
                            for key, delta in changes.items() if delta > 0.10]
                if failures:
                    stage = "Retest" if "retest" in result else "Check"
                    result["check_failure"] = f"{stage} exceeded limits for {ref['id']}: " + ", ".join(failures)
                elif result.get("retest") == "improvement":
                    updated = tightened_limits(limits, first, values)
                    if updated != limits:
                        result["proposed_limits"] = {k: v for k, v in updated.items() if v < limits[k]}
            if increase(values, limits) >= 0.05:
                print(case, "Warning: >= 5% above active limits", flush=True)
                previous = next((r for r in compatible if not r.get("check_failure")
                                 and increase(r["values"], limits) < 0.05), None)
                if previous:
                    result["last_good"] = previous["id"]
                    result["commits"] = changes_since(previous["commit"], meta["commit"])
        if meta.get("tree") and staged_tree() != meta["tree"]:
            raise ValueError("Staged tree changed during the performance check")
        print(values, flush=True)
        if "check_failure" in result:
            print(case, result["check_failure"], flush=True)
    except (ValueError, KeyError, TypeError, IndexError, StopIteration, OSError, subprocess.SubprocessError) as exc:
        result["error"] = str(exc) or "Missing measurement"
        print(case, result["error"], flush=True)
    target = ROOT / BASELINES / folder.name if baseline and "error" not in result else folder
    target.mkdir(parents=True, exist_ok=True)
    path = folder / (case + ".pending")
    path.write_text(json.dumps(result, ensure_ascii=False, indent=2), "utf8")
    path.rename(target / (case + ".result.json"))
    if result.get("proposed_limits") and "error" not in result:
        if pending is None:
            save_limits(folder, result, target_limits)
        else:
            pending.append((result, target_limits))
    return "error" not in result and "check_failure" not in result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("case", choices=(*CASES, "all", "auto"))
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--baseline", action="store_true", help="Create a reference from three runs per case")
    mode.add_argument("--check", action="store_true",
                      help="Run once per case, fail without a matching baseline or if over 10%% slower")
    mode.add_argument("--commit-check", action="store_true",
                      help="Check staged runtime: auto runs once per selected case, all runs the full release suite")
    args = parser.parse_args()
    if args.case == "auto" and not args.commit_check:
        parser.error("auto requires --commit-check")
    if args.commit_check and args.case not in ("auto", "all"):
        parser.error("--commit-check requires auto or all")
    cases = CASES if args.case == "all" else (args.case,)
    if args.case == "auto":
        paths = git("diff", "--cached", "--name-only", "--no-renames", "-z").split("\0")
        cases = affected_cases(filter(None, paths))
        if not cases:
            print("No performance checks needed.")
            return 0
    now = datetime.now().astimezone()
    folder = ROOT / HISTORY / now.strftime("%Y%m%d-%H%M%S-%f")
    folder.mkdir(parents=True)
    meta = dict(time=now.isoformat(timespec="seconds"), commit=git("rev-parse", "HEAD"),
                dirty=bool(git("status", "--porcelain", "--", *GAME_PATHS)))
    if args.commit_check or (args.check and not git("diff", "--name-only", "--", *CHECK_PATHS)
                             and not git("ls-files", "--others", "--exclude-standard", "--", *CHECK_PATHS)):
        meta["tree"] = staged_tree()
        meta["cache_key"] = cache_key(meta["tree"])
    if args.case == "auto":
        rows = history(ROOT)
        todo = []
        for case in cases:
            hit = reusable(case, meta["cache_key"], rows)
            if hit:
                print("Reusing", case, hit, flush=True)
            else:
                todo.append(case)
        cases = todo
    pending = []
    full = args.commit_check and args.case == "all"
    failed = [case for case in cases if not record(case, folder, meta, args.baseline,
                                                   args.check or args.commit_check, pending, full=full)]
    if meta.get("tree") and staged_tree() != meta["tree"]:
        raise SystemExit("Staged tree changed during the performance check")
    if failed:
        print("Failed:", ", ".join(failed), "No limits tightened.", flush=True)
        return 1
    for result, path in pending:
        save_limits(folder, result, path)
    if cases:
        print("Passed:", ", ".join(cases), flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
