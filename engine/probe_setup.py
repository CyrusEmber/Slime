"""Isolated fixed-step projects for logic and timing probes."""
import configparser
import json
from pathlib import Path
import shutil
import sys

BASE = Path(__file__).resolve().parent
BINARY = Path("godot-4.7.2-stable/bin/godot.windows.editor.x86_64.mono.console.exe")
PATCHED = BASE / ".build" / BINARY
CONTROL = BASE / ".build/control" / BINARY

sys.path.insert(0, str(BASE.parent / "tools"))
import godot_process


def run(work, exe, script, *args, gpu=False):
    display = ["--rendering-driver", "vulkan", "--resolution", "1280x720", "--disable-vsync"] if gpu else ["--headless"]
    cmd = [str(exe), "--path", str(work), "--fixed-fps", "60", "--log-file", str(work / "run.log"),
           *display, "--script", f"res://{script}.gd", "--", *args]
    result = godot_process.run(cmd, work, 120, hidden_desktop=gpu)
    log = result.stdout.decode("utf8", errors="replace")
    if result.returncode or not log.strip() or "ERROR:" in log or "FAIL" in log:
        summary = "\n".join(x for x in log.splitlines() if not x.startswith(("TRACE ", "SURFACE ", "BENCH ")))
        raise RuntimeError(f"{script} {args} failed ({result.returncode})\n{summary[-1600:]}")
    return log


def prepare(work):
    for script in BASE.glob("*.gd"):
        shutil.copyfile(script, work / script.name)
    shutil.copyfile(BASE / "skin.gdshader", work / "skin.gdshader")
    config = configparser.ConfigParser(interpolation=None)
    config.read(BASE.parent / "assets/models/slime_soft.obj.import", encoding="utf8")
    skin = BASE.parent / json.loads(config["remap"]["path"]).removeprefix("res://")
    if not skin.is_file():
        raise SystemExit("Missing Godot import for assets/models/slime_soft.obj")
    shutil.copyfile(skin, work / "skin.mesh")


def configure(work, count, sleep=False):
    (work / "project.godot").write_text(
        'config_version=5\n[physics]\n3d/physics_engine="Jolt Physics"\n'
        'jolt_physics_3d/simulation/soft_body_point_radius=0.029\n'
        f'jolt_physics_3d/simulation/allow_sleep={str(sleep).lower()}\n'
        f'[threading]\nworker_pool/max_threads={count}\n', encoding="utf8")
