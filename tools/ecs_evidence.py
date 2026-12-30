"""Run serially. Keep raw samples in the change, with no user paths or logs."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import time

import godot_process

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "openspec/changes/introduce-native-ecs/evidence"
GPU = ["--resolution", "3840x2160"]
CPU = ["--headless"]
ROUTE = ["--", "--real", "--seed=2485"]
CASES = {
    "sockets": (CPU, "test_floater_batch", ["--", "--profile"], "PASS_FLOATER_BATCH=true"),
    "batches": (GPU, "test_mainland_play", ["--", "--real", "--profile-spawn", "--batches"], "PASS_SPAWN_BATCHES=true"),
    "paired": (GPU, "test_mainland_play", ["--", "--real", "--profile-spawn", "--batches", "--paired"], "PASS_SPAWN_BATCHES=true"),
    "reverse": (GPU, "test_mainland_play", ["--", "--real", "--profile-spawn", "--batches", "--paired", "--reverse"], "PASS_SPAWN_BATCHES=true"),
    "meadow": (CPU, "measure_meadow_processors", [], "PASS_MEADOW_PROCESSORS=true"),
    "spawn": (GPU, "test_mainland_play", ["--", "--real", "--profile-spawn"], "SPAWN "),
    "world": (GPU, "measure_world_object", [], "SAMPLE "),
    "cpu": (CPU, "profile_activity_cpu", [], "PASS_ACTIVITY_CPU=true"),
    "route": (GPU, "profile_activity_route", ROUTE, "PASS_ACTIVITY_ROUTE=true"),
    "memory": (GPU, "profile_activity_route", ROUTE + ["--residency"], "PASS_ACTIVITY_RESIDENCY=true"),
    "micro": (CPU, "measure_ecs", [], "PASS_ECS_MEASURE=true"),
    "native": (CPU, "measure_native_ecs", [], "PASS_NATIVE_MEASURE=true"),
    "sparse": (CPU, "measure_native_ecs", ["--", "--sparse"], "PASS_SPARSE=true"),
}


def run(label, cases):
    exe = godot_process.game_executable()
    binary = Path(exe.replace(".console.exe", ".exe"))
    digest = hashlib.sha256(binary.read_bytes()).hexdigest()
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    DATA.mkdir(parents=True, exist_ok=True)
    for case in cases:
        path = DATA / f"{label}-{case}.json"
        if path.exists():
            raise SystemExit(f"Evidence already exists: {path.name}")
        flags, script, args, marker = CASES[case]
        folder = "tests" if script.startswith("test_") else "tools"
        tail = [*flags, "--script", f"res://{folder}/{script}.gd", *args]
        print("Starting", case, flush=True)
        start = time.monotonic()
        result = godot_process.run([exe, "--path", str(ROOT), *tail], ROOT, 900, hidden_desktop=flags == GPU)
        lines = result.stdout.decode(errors="replace").splitlines()
        errors = [s for s in lines if "ERROR:" in s or "SCRIPT ERROR" in s]
        if result.returncode or errors or not any(s.startswith(marker) for s in lines):
            print(*errors[:8], *[s[:300] for s in lines[-10:]], sep="\n")
            raise SystemExit(result.returncode or 1)
        records = []
        for line in lines:
            if line.startswith(("SPAWN ", "SAMPLE ", "ROUTE_", "MICRO ", "NATIVE ", "BATCH ")):
                key, data = line.split(" ", 1)
                records.append([key, json.loads(data)])
            elif line.startswith(("CPU ", "WORLD ", "Godot Engine", "Vulkan ", "PASS_")):
                records.append(line)
        info = dict(head=revision, engine_sha256=digest, args=tail,
                    wall_seconds=round(time.monotonic() - start, 3), records=records)
        with path.open("x", encoding="utf-8") as output:
            json.dump(info, output, ensure_ascii=False, separators=(",", ":"))
            output.write("\n")
        print(path.name, len(records), info["wall_seconds"], flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("label", choices=[
        "before", "after", "merged", "checked", "final", "serial", "processors", "scheduled",
        "pickup", "pickup2", "pickup3", "hulls", "hulls2", "hulls3"
    ])
    parser.add_argument("cases", nargs="+", choices=CASES)
    options = parser.parse_args()
    run(options.label, options.cases)
