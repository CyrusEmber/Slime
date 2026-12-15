"""Run a Godot capture on a non-interactive Windows desktop."""
import os
from pathlib import Path
import shutil
import subprocess
import sys

if __package__:
    from . import godot_process
else:
    import godot_process

ROOT = Path(__file__).resolve().parents[1]


def render(command):
    try:
        result = godot_process.run(command, ROOT, 900, hidden_desktop=True)
    except subprocess.TimeoutExpired as error:
        sys.stdout.buffer.write(error.output or b"")
        print("Godot capture timed out", file=sys.stderr)
        return 1
    sys.stdout.buffer.write(result.stdout)
    return result.returncode


if __name__ == "__main__":
    godot = os.getenv("GODOT") or shutil.which("godot") or shutil.which("godot4")
    if not godot:
        sys.exit("Set GODOT to the Godot executable.")
    if "--script" not in sys.argv[1:]:
        sys.exit("Usage: python tools/capture.py --script res://tools/shoot.gd -- label hero")
    sys.exit(render([godot, "--path", str(ROOT), *sys.argv[1:]]))
