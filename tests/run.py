#!/usr/bin/env python3
"""
Headless test runner.

Usage:
    python tests/run.py              # all project checks
    python tests/run.py bounce movement
"""
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

TESTS = Path(__file__).parent
ROOT = TESTS.parent
TIMEOUT_S = 180


def godot_bin() -> str:
    exe = os.environ.get("GODOT", "").strip()
    if exe:
        return exe
    for name in ("godot", "godot4"):
        path = shutil.which(name)
        if path:
            return path
    sys.exit("godot not found: set the GODOT environment variable to the executable path")


def run_one(godot: str, name: str, args=()) -> tuple[bool, str, str]:
    stem = name if name.startswith("test_") else f"test_{name}"
    script = f"res://tests/{stem}.gd"
    try:
        proc = subprocess.run(
            [godot, "--headless", "--path", str(ROOT), "--script", script, *args],
            capture_output=True, text=True, timeout=TIMEOUT_S, errors="replace",
            creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0,
        )
    except subprocess.TimeoutExpired:
        return False, "", "timeout"
    except FileNotFoundError:
        sys.exit(f"cannot execute {godot}")

    text = proc.stdout + proc.stderr
    failed_checks = [
        line.strip() for line in text.splitlines()
        if re.match(r"\s*(?:\w+_)?PASS_\w+=false\b", line)
        or line.lstrip().startswith(("SCRIPT ERROR:", "SHADER ERROR:"))
    ]
    ok = proc.returncode == 0 and not failed_checks

    metric = ""
    for line in text.splitlines():
        stripped = line.strip()
        if stripped and stripped[0].isalnum() and "=" in stripped and " " not in stripped.split("=")[0]:
            metric = stripped
    detail = " ".join(failed_checks)
    if not ok and not detail:
        detail = proc.stderr.strip() or f"Godot exit {proc.returncode}"
    return ok, metric, detail


def main() -> int:
    names = sys.argv[1:]
    if not names or names == ["--quick"]:
        for args in (["tools/doc_drift.py"], ["tools/generate_entries.py", "--check"],
                     ["-m", "unittest", "discover", "-b", "-s", "tests", "-p", "test_*.py"]):
            if subprocess.run([sys.executable, "-B", *args], cwd=ROOT).returncode:
                return 1
        if names:
            return 0
        names = sorted(p.stem for p in TESTS.glob("test_*.gd"))
    if not names:
        sys.exit("no tests found")

    godot = godot_bin()
    passed = failed = 0

    for name in names:
        modes = ["idle", "jump", "crawl", "move_crawl"] if name.removeprefix("test_") == "playground_folding" else [None]
        for mode in modes:
            label = f"{name}/{mode}" if mode else name
            ok, metric, detail = run_one(godot, name, ("--", mode) if mode else ())
            if ok:
                passed += 1
                print(f"PASS {label}{'  ' + metric if metric else ''}")
            else:
                failed += 1
                print(f"FAIL {label}{'  ' + detail if detail else ''}")

    total = passed + failed
    print(f"\nSUMMARY {passed}/{total}")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
