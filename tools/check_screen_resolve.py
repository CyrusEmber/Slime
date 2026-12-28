"""Compare the native and direct Forward+ resolve with identical 4K input."""
import json
import os
from pathlib import Path
import sys

import godot_process

ROOT = Path(__file__).resolve().parents[1]


def samples(mode, scratch):
    command = [godot_process.game_executable(), "--path", str(ROOT), "--log-file", str(scratch / "screen.log"),
               "--resolution", "3840x2160", "--fixed-fps", "60", "--quit-after", "240",
               "--script", "res://tools/check_screen_resolve.gd"]
    os.environ["SLIME_OPAQUE_RESOLVE"] = mode
    run = godot_process.run(command, ROOT, 240, hidden_desktop=True)
    output = run.stdout.decode("utf-8", errors="replace")
    lines = output.splitlines()
    rows = [json.loads(line.removeprefix("MSAA_TEST ")) for line in lines if line.startswith("MSAA_TEST ")]
    if run.returncode or "ERROR:" in output or "PASS_screen_resolve=true" not in lines or len(rows) != 6:
        raise SystemExit(output[-2400:])
    if mode == "trace":
        for color in (0, 1):
            for depth in (0, 1):
                marker = f"DIRECT_MSAA color={color} depth={depth} needs_color={1-color} needs_depth={1-depth}"
                if marker not in output:
                    raise SystemExit(f"Missing renderer path {marker}")
    return rows


def main(scratch):
    reference = samples("0", scratch)
    fast = samples("trace", scratch)
    total = 0
    for before, after in zip(reference, fast, strict=True):
        if before != after:
            changed = [key for key, value in before[2].items() if after[2].get(key) != value]
            raise SystemExit(f"Different MSAA result {before[0]}, image {before[1]} / {after[1]}, buffers {changed}")
        total += len(before[2])
    print(f"PASS_screen_resolve={len(fast)} views, {total} exact buffers")


if __name__ == "__main__":
    main(Path(sys.argv[1]))
