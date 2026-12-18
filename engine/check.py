"""Run from tools/with-temp.ps1 with the supplied scratch directory."""
import json
import configparser
import math
from pathlib import Path
import shutil
import subprocess
import sys

base = Path(__file__).resolve().parent
exe = base / ".build/godot-4.7.2-stable/bin/godot.windows.editor.x86_64.mono.console.exe"
work = Path(sys.argv[1])
shutil.copyfile(base / "probe.gd", work / "probe.gd")
shutil.copyfile(base / "probe_skin.gd", work / "probe_skin.gd")
shutil.copyfile(base / "stress.gd", work / "stress.gd")
shutil.copyfile(base / "lifetime.gd", work / "lifetime.gd")
shutil.copyfile(base / "tet_probe.gd", work / "tet_probe.gd")
config = configparser.ConfigParser(interpolation=None)
config.read(base.parent / "assets/models/slime_soft.obj.import", encoding="utf8")
skin = base.parent / json.loads(config["remap"]["path"]).removeprefix("res://")
if not skin.is_file():
    sys.exit("Missing Godot import for assets/models/slime_soft.obj")
shutil.copyfile(skin, work / "skin.mesh")
controls = {}
errors = []
for count in (1, 4):
    (work / "project.godot").write_text(
        'config_version=5\n[physics]\n3d/physics_engine="Jolt Physics"\n'
        'jolt_physics_3d/simulation/soft_body_point_radius=0.029\n'
        'jolt_physics_3d/simulation/allow_sleep=false\n'
        f'[threading]\nworker_pool/max_threads={count}\n', encoding="utf8")
    for mode in ("dense", "isolated", "thin", "ride", "roof", "lifetime", "tet_probe"):
        script = mode if mode in ("lifetime", "tet_probe") else "stress"
        run = subprocess.run([str(exe), "--headless", "--path", str(work), "--fixed-fps", "60",
                              "--log-file", str(work / "stress.log"), "--script", f"res://{script}.gd",
                              "--", mode], capture_output=True, text=True, timeout=120)
        print(count, run.stdout.strip()[-340:])
        if run.returncode or "ERROR:" in run.stderr + run.stdout or "valid true" not in run.stdout:
            errors.append(mode)
            print(run.stderr[:500])
    if "--stress" in sys.argv:
        continue
    for case in ("head", "reverse", "masked", "shared", "separate", "glancing", "ellipsoid", "squashed", "stretch", "wall", "skin", "wake"):
        if case == "wake":
            cfg = work / "project.godot"
            cfg.write_text(cfg.read_text().replace("allow_sleep=false", "allow_sleep=true"))
        result = subprocess.run([str(exe), "--headless", "--path", str(work), "--fixed-fps", "60",
                                 "--log-file", str(work / "run.log"), "--script", "res://probe.gd",
                                 "--", case, "trace"], capture_output=True, text=True, timeout=120)
        log = result.stdout + result.stderr
        print(count, case, *(x for x in log.splitlines() if x.startswith(("BLOCK", "RESULT", "PROBE native"))))
        if result.returncode or "ERROR:" in log or "RESULT true" not in log or "native=true" not in log or f'"workers": {count}' not in log:
            errors.append(case)
            print(log.split("TRACE ")[0][-420:])
            continue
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
