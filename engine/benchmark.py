"""Matched controls, opt-in Jolt stage samples and hidden Forward+ costs."""
import json
import math
import os
from pathlib import Path
import shutil
import statistics
import sys

from probe_setup import BASE, CONTROL, PATCHED, configure, prepare, run


def costs(data):
    if not data or not all(math.isfinite(x) and x >= 0 for x in data):
        raise ValueError("Invalid timing sample")
    return f"{statistics.median(data):.2f}/{sorted(data)[math.ceil(len(data) * .95) - 1]:.2f}"


def compare(trace, reference, stride):
    if len(trace) != 180 * stride or len(trace) != len(reference) or not all(map(math.isfinite, trace)):
        raise ValueError("Incomplete trajectory")
    delta = [a - b for a, b in zip(trace, reference)]
    if max(map(abs, delta)) > .005 or max(abs(a - b) * 60 for a, b in zip(delta, delta[stride:])) > .02:
        raise ValueError("Trajectory differs from the one-worker control")


def physics(exe, body, mode, workers):
    log = run(work, exe, "benchmark", body, mode)
    row = json.loads(log.split("BENCH ")[1].splitlines()[0])
    if not row["valid"] or row["patched"] != (exe == PATCHED) or row["workers"] != workers or len(row["us"]) != 180:
        raise ValueError("Incorrect build, workers or samples")
    expected = {"single": 1, "active": 1, "coupled": 2}.get(mode, 8)
    if row["vertices"] != (729 if body == "player" else 18) or row["count"] != expected:
        raise ValueError("Unexpected source mesh or body count")
    key = (body, mode)
    compare(row["trace"], controls.setdefault(key, row["trace"]), 3 * row["count"])
    if body == "cage" and (len(row["ns"]) != 180 or any(s["update"] <= 0 for s in row["ns"])):
        raise ValueError("Incomplete stage timings")
    row["corrected"] = sum(s["corrected"] for s in row["ns"])
    events = (row["contacts"], row["writes"], row["grouped"], row["peak_groups"], row["corrected"])
    if row["contacts"] % 2 or events != counts.setdefault(key, events):
        raise ValueError("Inconsistent fixture contact counts")
    return row


def report(exe, body, mode, workers, trials):
    row = trials[0]
    totals = [costs([x for trial in trials for x in trial["us"]])]
    if body == "cage":
        samples = [s for trial in trials for s in trial["ns"]]
        totals += [costs([s[k] / 1000 for s in samples]) for k in stages]
        if row["contacts"]:
            totals.append("contact_only=" + costs([s["contact"] / 1000 for s in samples if s["corrected"]]))
        if row["writes"]:
            totals.append("writes_only=" + costs([s["writeback"] / 1000 for s in samples if s["writes"]]))
        if mode == "active":
            totals.append("changed_only=" + costs([s["targets"] / 1000 for s in samples if s["targets"]]))
    print(workers, "patched" if exe == PATCHED else "stock", body, mode, row["contacts"] // 2,
          row["writes"], row["grouped"], row["peak_groups"], row["corrected"], *totals,
          "runs=" + ",".join(costs(t["us"]) for t in trials), flush=True)


def skins(workers):
    for options in (["cpu_skin"], []):
        log = run(work, PATCHED, "probe", "skin", *options, gpu=True)
        if ("RESULT true" not in log or "Forward+" not in log or f'"workers": {workers}' not in log
                or (not options and log.count("GPU skin bytes per update 288") != 2)):
            raise ValueError(log[:800])
        print(workers, "CPU" if options else "GPU", *(line for line in log.splitlines()
              if line.startswith(("SKIN CPU", "FRAME us"))), flush=True)


work = Path(sys.argv[1]).resolve()
prepare(work)
for name in ("slime_controller.gd", "slime_anchor_crawl.gd", "environment/crest_floating.gd"):
    dest = work / "scripts" / name
    dest.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(BASE.parent / "scripts" / name, dest)
controls = {}
counts = {}
stages = ("update", "targets", "pairs", "query", "internal", "contact", "response", "wait", "writeback")
print("workers build body mode contacts writes grouped_ticks peak_groups corrected_ticks total_us", *stages, flush=True)
for count in (1, 4):
    configure(work, count)
    baseline = run(work, CONTROL, "probe", "head")
    if "RESULT true" not in baseline or "PROBE native=false minimum_gap=-" not in baseline:
        raise ValueError("Expected the clean native soft bodies to cross")
    print(count, "control", next(line for line in baseline.splitlines() if line.startswith("PROBE native=")))
    os.environ["SLIME_PROBE_TIMING"] = "1"
    for kind in ("native", "player", "cage"):
        modes = ("single", "isolated", "pairs", "dense", "coupled") + (("active",) if kind == "cage" else ())
        for fixture in modes:
            binaries = (PATCHED,) if kind == "cage" else (CONTROL, PATCHED)
            results = {binary: [] for binary in binaries}
            for trial in range(3):
                for binary in (binaries if trial % 2 == 0 else binaries[::-1]):
                    results[binary].append(physics(binary, kind, fixture, count))
            for binary in binaries:
                report(binary, kind, fixture, count, results[binary])
    del os.environ["SLIME_PROBE_TIMING"]
    skins(count)
