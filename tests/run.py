#!/usr/bin/env python3
"""
Headless test runner.

Usage:
    python tests/run.py              # all project checks
    python tests/run.py bounce movement
"""
import re
import subprocess
import sys
import tempfile
import time
from contextlib import nullcontext
from itertools import groupby
from pathlib import Path

TESTS = Path(__file__).parent
ROOT = TESTS.parent
TIMEOUT_S = 180
BATCH_SIZE = 12
DEN_PROBES = {"background_simulation", "wildlife", "world_surface_play"}
HUNT_ROUTE = ("action_motion", "outpost", "guard_contact", "mill_foraging", "mill_neighbors", "mill_croft")
SETTLEMENT_ROUTE = ("settlement_life", "valley_crafts", "homestead")
SCENE_ROUTES = (
    HUNT_ROUTE, SETTLEMENT_ROUTE,
    ("space_slime", "bridge_camera", "tunnel_camera", "tunnel_side", "primitive_guard"),
    ("fire_damage", "fire_form", "oil_digestion"),
    ("water_evolution", "water_combat"),
    ("ground_motion", "chia_gel"),
    ("meadow_animals", "nursery_ride", "nursery_wake", "nursery_mat"),
    ("wildlife_encounters", "space_bag"),
    ("phase_three_loop", "slime_interactions"),
    ("pounce", "nursery"),
    ("form_station", "home_berry_care"),
    ("survival_transactions", "vegetation_contact", "foraging"),
    ("meadow_hunt", "build_menu"),
    ("valley_play", "companion_outing"),
    ("driftwood", "mainland_dragon", "phase_three"),
    ("valley_travel", "campfire_dinner", "region_jobs"),
)
ROUTE_ORDER = tuple(name for route in SCENE_ROUTES for name in route)
SCENE_LINKS = {("action_motion", "guard_contact")}
for route in SCENE_ROUTES:
    SCENE_LINKS.update(zip(route, route[1:]))
GAMEPLAY_CASES = DEN_PROBES.union(ROUTE_ORDER)
# These checks explicitly construct another default world to verify a restore or a new hunt.
REBUILD_CASES = {"form_station", "meadow_hunt", "companion_outing"}
PLAY_SETUP = re.compile(rb"^PLAY_SETUP (\d+) ms=(\d+) reused_cells=(\d+)\r*$", re.M)
PLAY_CACHE = re.compile(rb"^PLAY_CACHE (.+?)\r*$", re.M)
PLAY_TIME = re.compile(rb"^PLAY_TIME ticks=(\d+) active_us=(\d+) free_us=(\d+)\r*$", re.M)
# These fixtures advance in physics ticks and do not read wall time.
PHYSICS_CASES = {
    "bounce", "box_interaction", "camera", "camera_shake", "hit_feedback",
    "kingdom_stairs", "landing", "movement", "phase_one_stone_visual", "phase_one_water", "phase_two_kiln", "push",
    "resident_life", "slime_forces", "volume_jump", "volume_motion", "water_entry", "world_surface",
}
# These scenes need their own process but can advance one physics tick per frame.
FIXED_STANDALONE = {
    "chamber_tentacle", "chamber_paddles",
    "activity_journey", "actor_lod", "buoyancy", "chapel",
    "colony_control", "colony_crowd", "depths_encounters", "floater_sleep",
    "head_contact", "head_play", "island_cycle", "islet",
    "kingdom_ember_block", "kingdom_ember_capture",
    "phase_one_camera", "phase_one_lake", "phase_one_mobility", "phase_one_resources", "phase_one_rock",
    "phase_one_route", "phase_one_slot", "phase_one_stone", "phase_two_inventory",
    "settlement_routes",
    "slime_cargo", "slot_crease", "spawn_surface",
    "water_folds", "weather_wind",
}
CASE_END = re.compile(rb"^SLIME_CASE (test_\w+) (-?\d+) (\d+)\r*$", re.M)
sys.path.insert(0, str(ROOT / "tools"))
import godot_process


def godot_bin() -> str:
    exe = godot_process.game_executable()
    if exe:
        return exe
    sys.exit("godot not found: set the GODOT environment variable to the executable path")


def timing_args(stem):
    fixed = stem.removeprefix("test_") in PHYSICS_CASES | GAMEPLAY_CASES | FIXED_STANDALONE
    return ["--fixed-fps", "60"] if fixed else []


def run_one(godot: str, name: str, args=()) -> tuple[bool, str, str]:
    result, _ = run_one_output(godot, name, args)
    return result


def run_one_output(godot: str, name: str, args=()) -> tuple[tuple[bool, str, str], bytes]:
    """Run one isolated driver and retain its output for evidence-producing callers."""
    stem = name if name.startswith("test_") else f"test_{name}"
    if stem == "test_language" and not args:
        with tempfile.TemporaryDirectory(dir=ROOT / "temp") as folder:
            return run_one_output(godot, name, ("--", "language-settings", folder))
    if stem in ("test_world_load", "test_pcg_generation", "test_activity_journey") and not args:
        # Never read a player's slot or cached world during save / reload tests.
        with tempfile.TemporaryDirectory(dir=ROOT / "temp") as folder:
            return run_one_output(godot, name, ("--", "cache", folder))
    script = f"res://tests/{stem}.gd"
    try:
        proc = godot_process.run(
            [godot, "--headless", *timing_args(stem), "--path", str(ROOT), "--script", script, *args],
            ROOT, TIMEOUT_S)
    except subprocess.TimeoutExpired as error:
        output = error.output or b""
        return (False, "", "timeout " + output.decode(errors="replace")), output
    except FileNotFoundError:
        sys.exit(f"cannot execute {godot}")

    return assess(proc.stdout, proc.returncode), proc.stdout


def assess(output, code):
    text = output.decode(errors="replace")
    failed_checks = [
        line.strip() for line in text.splitlines()
        if re.match(r"\s*(?:\w+_)?PASS_\w+=false\b", line)
        or re.match(r"\s*ERROR: (?:Initializing already initialized RID|Attempting to (?:initialize the wrong|use an uninitialized) RID)", line)
        or "RendererDummy::DummyMesh" in line
        or line.lstrip().startswith(("SCRIPT ERROR:", "SHADER ERROR:", "ERROR: Cannot set a buffer on a Multimesh"))
    ]
    ok = code == 0 and not failed_checks

    metric = ""
    for line in text.splitlines():
        stripped = line.strip()
        if stripped and stripped[0].isalnum() and "=" in stripped and " " not in stripped.split("=")[0]:
            metric = stripped
    detail = " ".join(failed_checks)
    if not ok and failed_checks:
        context = [line.strip() for line in text.splitlines() if line.lstrip().startswith("ERROR:")
                   and line.strip() not in failed_checks]
        if context:
            detail += " " + " ".join(context)[-2048:]
    if not ok and not detail:
        detail = text.strip()[-4096:] or f"Godot exit {code}"
    return ok, metric, detail


def batch_kind(name):
    # The Windows pipe reader renews the deadline on each completed case.
    if sys.platform != "win32" or not re.fullmatch(r"\w+", name):
        return "standalone"
    if name.removeprefix("test_") in FIXED_STANDALONE:
        return "standalone"
    if name.removeprefix("test_") in GAMEPLAY_CASES:
        return "gameplay"
    if name.removeprefix("test_") in PHYSICS_CASES:
        return "physics"
    path = TESTS / f"test_{name.removeprefix('test_')}.gd"
    if not path.is_file():
        return "standalone"
    with path.open(encoding="utf-8-sig") as script:
        if script.readline().strip() == 'extends "res://tests/batch_case.gd"':
            return "default"
    return "standalone"


def groups(names, full):
    selected = [(batch_kind(name), name) for name in names]
    if full:
        priority = dict.fromkeys(DEN_PROBES, -1)
        priority.update({name: i for i, name in enumerate(ROUTE_ORDER)})
        selected.sort(key=lambda pair: (pair[0], priority.get(pair[1].removeprefix("test_"), len(ROUTE_ORDER))))
    for kind, items in groupby(selected, key=lambda pair: pair[0]):
        cases = [name for _, name in items]
        size = 1 if kind == "standalone" else BATCH_SIZE
        start = 0
        while start < len(cases):
            end = min(start + size, len(cases))
            # Keep a route together when it would straddle the launch limit.
            if kind == "gameplay" and end < len(cases):
                while end > start + 1 and tuple(n.removeprefix("test_") for n in cases[end-1:end+1]) in SCENE_LINKS:
                    end -= 1
            yield cases[start:end]
            start = end


def run_batch(godot, names):
    stems = ["test_" + name.removeprefix("test_") for name in names]
    command = [godot, "--headless", *timing_args(stems[0]), "--path", str(ROOT), "--script",
               "res://tests/batch_runner.gd", "--"]
    # Avoid writing a cold cache if there is no second scene to consume it.
    cases = [stem.removeprefix("test_") for stem in stems]
    single_entry = (REBUILD_CASES.isdisjoint(cases) and all(link in SCENE_LINKS for link in zip(cases, cases[1:]))
                    or (set(cases) <= DEN_PROBES and len(set(cases)) == len(cases)))
    cache = (tempfile.TemporaryDirectory(dir=ROOT / "temp")
             if cases[0] in GAMEPLAY_CASES and not single_entry else nullcontext())
    try:
        with cache as folder:
            if folder:
                command.append("--play-cache=" + folder)
            proc = godot_process.run([*command, *stems], ROOT, TIMEOUT_S, progress=CASE_END.search)
        output = proc.stdout
        error = f"Godot exit {proc.returncode}" if proc.returncode else ""
    except subprocess.TimeoutExpired as exc:
        output = exc.output or b""
        error = "timeout"

    setups = PLAY_SETUP.findall(output)
    if setups:
        seconds = sum(int(ms) for _, ms, _ in setups) / 1000
        reused = sum(int(cells) for _, _, cells in setups)
        print(f"Gameplay: {len(setups)} scene builds in {seconds:.2f}s, {reused} vegetation cells reused")
        if len(setups) > 1:
            first = int(setups[0][1]) / 1000
            average = (seconds - first) / (len(setups) - 1)
            print(f"Scene setup: first {first:.2f}s, subsequent average {average:.2f}s")
        times = PLAY_TIME.findall(output)
        if times:
            ticks, active, freed = (sum(map(int, column)) for column in zip(*times))
            print(f"Scenarios: {ticks} physics ticks in {active / 1e6:.2f}s, teardown {freed / 1e6:.2f}s")
        records = [dict(field.split(b"=", 1) for field in line.split() if b"=" in field)
                   for line in PLAY_CACHE.findall(output)]
        if records:
            hits = {key: sum(row.get(key) == b"true" for row in records)
                    for key in (b"relief", b"bed", b"island", b"city", b"planting", b"solids", b"batches",
                                b"survey", b"forest", b"actors", b"rings", b"beach", b"hinterland")}
            counts = {key: sum(int(row[key]) for row in records if row.get(key, b"").isdigit())
                      for key in (b"villages", b"houses", b"instances", b"housing")}
            print("Cache hits:", *(f"{key.decode()}={count}" for key, count in hits.items()),
                  *(f"{key.decode()}={count}" for key, count in counts.items()))

    results = []
    start = 0
    for marker in CASE_END.finditer(output):
        index = len(results)
        if index >= len(stems) or marker[1].decode() != stems[index]:
            error = "unexpected batch result"
            break
        results.append((assess(output[start:marker.start()], int(marker[2])), int(marker[3]) / 1000))
        start = marker.end()
    tail = output[start:]
    if len(results) < len(names):
        detail = error or "missing batch result"
        results.append(((False, "", detail + " " + tail.decode(errors="replace")[-4096:]), 0))
    else:
        ok, _, detail = assess(tail, 0)
        if error or not ok:
            (_, _, previous), elapsed = results[-1]
            results[-1] = ((False, "", " ".join((previous, error, detail))), elapsed)
    return results


def main() -> int:
    names = sys.argv[1:]
    full = not names
    if not names or names == ["--quick"]:
        for args in (["tools/check_localization.py"], ["tools/check_resources.py"],
                     ["tools/doc_drift.py"], ["tools/generate_entries.py", "--check"],
                     ["-m", "unittest", "discover", "-b", "-s", "tests", "-p", "test_*.py"]):
            if subprocess.run([sys.executable, "-B", *args], cwd=ROOT).returncode:
                return 1
        if names:
            return 0
        names = sorted(p.stem for p in TESTS.glob("test_*.gd"))
    if not names:
        sys.exit("no tests found")

    godot = godot_bin()
    passed = failed = launches = 0
    started = time.monotonic()
    timings = []

    def report(label, result, elapsed):
        nonlocal passed, failed
        ok, metric, detail = result
        timings.append((elapsed, label))
        if ok:
            passed += 1
            print(f"PASS {label}{'  ' + metric if metric else ''}")
        else:
            failed += 1
            print(f"FAIL {label}{'  ' + detail if detail else ''}")

    for batch in groups(names, full):
        while len(batch) > 1:
            launches += 1
            results = run_batch(godot, batch)
            for label, (result, elapsed) in zip(batch, results):
                report(label, result, elapsed)
            batch = batch[len(results):]
        if batch:
            name = batch[0]
            modes = ["idle", "jump", "crawl", "move_crawl"] if name.removeprefix("test_") == "playground_folding" else [None]
            for mode in modes:
                launches += 1
                before = time.monotonic()
                result = run_one(godot, name, ("--", mode) if mode else ())
                report(f"{name}/{mode}" if mode else name, result, time.monotonic() - before)

    total = passed + failed
    print(f"Godot: {launches} launches in {time.monotonic() - started:.2f}s")
    print("Slowest:", ", ".join(f"{name} {t:.2f}s" for t, name in sorted(timings, reverse=True)[:5]))
    print(f"\nSUMMARY {passed}/{total}")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
