"""Regenerate the two Godot entry scenes from data/entries.json."""
import argparse
import json
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def generate(check=False):
    entries = json.loads((ROOT / "data/entries.json").read_text(encoding="utf-8"))
    if set(entries) != {"pcg_test", "play_test"}:
        raise ValueError("entries.json must define exactly pcg_test and play_test")
    outputs = {}
    for name, entry in entries.items():
        script = entry["script"]
        if not (ROOT / script).is_file():
            raise FileNotFoundError(script)
        content = (
            '[gd_scene load_steps=2 format=3]\n\n'
            f'[ext_resource type="Script" path="res://{script}" id="1"]\n\n'
            f'[node name="{entry["root"]}" type="Node3D"]\n'
            'script = ExtResource("1")\n'
        )
        outputs[ROOT / "scenes" / f"{name}.tscn"] = content
    if check:
        scenes = set()
        for folder, dirs, files in os.walk(ROOT):
            # Review captures can contain whole comparison projects outside the resource tree.
            if Path(folder) == ROOT / "screenshots" and ".gdignore" in files:
                dirs.clear()
                continue
            dirs[:] = [d for d in dirs if not d.startswith(".") and d != "docs"]
            scenes.update(Path(folder) / f for f in files if f.lower().endswith((".tscn", ".scn")))
        for path in scenes ^ outputs.keys():
            raise ValueError(f"unexpected or missing scene: {path}")
        for path, content in outputs.items():
            if path.read_text(encoding="utf-8") != content:
                raise ValueError(f"stale scene {path}, run python tools/generate_entries.py")
        print("SCENES 2/2 current")
    else:
        for path, content in outputs.items():
            path.write_bytes(content.encode())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="check without modifying scenes")
    try:
        generate(parser.parse_args().check)
    except (OSError, ValueError, KeyError) as exc:
        raise SystemExit(str(exc)) from exc
