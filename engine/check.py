"""Run from tools/with-temp.ps1 with the supplied scratch directory."""
import base64
import json
import math
import os
from pathlib import Path
import subprocess
import sys

from probe_setup import PATCHED, configure, prepare, run

work = Path(sys.argv[1]).resolve()
player = "--player" in sys.argv
binary = PATCHED.with_name("godot.windows.editor.x86_64.player.mono.console.exe") if player else PATCHED
worker_counts = (1, 4, 8) if player else (1, 4)
prepare(work)
controls = {}
reactions = {}
errors = []


def run_probe(script, mode, workers, *options):
    trace = script in ("schedule", "plane_query") or "trace" in options
    os.environ["SLIME_PROBE_TIMING"] = "1" if trace else "0"
    try:
        return run(work, binary, script, mode, *options)
    except (RuntimeError, subprocess.TimeoutExpired) as error:
        print(error)
        errors.append((mode, workers))
        return ""


def compare_surface(log, case):
    samples = json.loads(log.split("SURFACE ")[1].splitlines()[0])
    stride = 2 * 18 * 3
    if len(samples) != 120 * stride or not all(map(math.isfinite, samples)):
        errors.append(case + " surface samples")
        return
    key = "reverse surface" if case == "reverse" else "head surface"
    ref = controls.setdefault(key, samples)
    delta = [x - y for x, y in zip(samples, ref)]
    pos = max(map(abs, delta))
    speed = max(abs(x - y) * 60 for x, y in zip(delta, delta[stride:]))
    print("surface delta", pos, speed)
    if pos > 0.005 or speed > 0.02:
        errors.append(case + " surface trajectory")


fixtures = {
    "stress": ("dense", "isolated", "thin", "ride", "roof"),
    "lifetime": ("lifetime",),
    "tet_probe": ("tet_probe", "inversion"),
    "schedule": ("schedule",),
    "plane_query": ("plane_query",),
    "script_exit": ("script_exit",),
    "cycles": ("cycles", "spin"),
    "withdraw": ("withdraw",),
}
# Give each self-referencing subclass its own base in this disposable project.
for index in range(8):
    (work / f"exit_base_{index}.gd").write_text("extends RefCounted\n", encoding="utf8")
cases = ("head", "reverse", "masked", "shared", "coupled", "separate", "offcenter", "glancing",
         "ellipsoid", "squashed", "stretch", "wall", "skin", "wake")
if "--stress" in sys.argv:
    cases = ()
for count in worker_counts:
    for script, mode in ((name, m) for name, modes in fixtures.items() for m in modes):
        configure(work, count, mode in ("cycles", "spin"))
        log = run_probe(script, mode, count)
        print(count, mode, *(x for x in log.splitlines() if x.startswith(
            ("STRESS", "ROOF", "THIN", "RIDE", "TOPOLOGY", "LIFETIME", "INVERSION", "SCHEDULE",
             "PLANE_QUERY", "SCRIPT_EXIT", "CYCLES", "SPIN", "WITHDRAW"))))
        if log and "valid true" not in log:
            errors.append((mode, count))
        if script == "script_exit" and "leaked at exit" in log:
            errors.append((mode, count, "incomplete script cleanup"))
        if log and script == "plane_query":
            raw = base64.b64decode(log.split("PLANE_TRACE ")[1].splitlines()[0], validate=True)
            # 117 frames of boundary positions and three int64 counters per body.
            size = 117 * ((98 + 114 + 98 + 56) * 12 + 4 * 3 * 8)
            if (f"workers {count} " not in log or len(raw) != size
                    or controls.setdefault(script, raw) != raw):
                errors.append((mode, count, "vertex or contact mismatch"))
    for case in cases:
        configure(work, count, case == "wake")
        log = run_probe("probe", case, count, "trace")
        if not log:
            continue
        if case == "head":
            print(next(x for x in log.splitlines() if x.startswith("PROBE versions")))
        print(count, case, *(x for x in log.splitlines() if x.startswith(
            ("BLOCK", "RESULT", "PROBE native", "WAKE", "REACTION", "SEPARATION"))))
        if "RESULT true" not in log or "native=true" not in log or f'"workers": {count}' not in log:
            errors.append(case)
            print(log.split("TRACE ")[0][-420:])
            continue
        if case in ("head", "reverse", "skin"):
            compare_surface(log, case)
        if case in ("shared", "coupled", "separate", "offcenter", "wall"):
            events = json.loads(log.split("IMPULSES ")[1].splitlines()[0])
            baseline = reactions.setdefault(case, events)
            if not events or len(events) != len(baseline) or any(
                    a[:3] != b[:3] or len(a) != 9 or not all(map(math.isfinite, a)) or
                    math.dist(a[3:6], b[3:6]) > 0.0001 or math.dist(a[6:], b[6:]) > 0.0001
                    for a, b in zip(events, baseline)):
                errors.append(case + " impulse trace")
        trace = json.loads(log.split("TRACE ")[1].splitlines()[0])
        if len(trace) != 1440 or not all(map(math.isfinite, trace)):
            errors.append(case)
            continue
        ref = controls.setdefault("head" if case == "skin" else case, trace)
        delta = [a - b for a, b in zip(ref, trace)]
        pos = max(abs(d) for i, d in enumerate(delta) if i % 12 < 9)
        speed = max(abs(d - delta[i-12]) * 60 for i, d in enumerate(delta) if i >= 12 and i % 12 < 9)
        spin = max(abs(d) for i, d in enumerate(delta) if i % 12 >= 9)
        print("delta", pos, speed, spin)
        if pos > 0.005 or speed > 0.02 or spin > 0.02:
            errors.append(case)
if errors:
    sys.exit(f"Failed {errors}")
print("PASS cases per worker", sum(map(len, fixtures.values())) + len(cases), "workers", *worker_counts)
