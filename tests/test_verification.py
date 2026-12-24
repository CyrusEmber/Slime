import contextlib
import io
import json
import subprocess
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

import run

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import doc_drift
import generate_entries


class VerificationTests(unittest.TestCase):
    def test_assertion_with_zero_exit_still_fails(self):
        result = subprocess.CompletedProcess([], 0, b"PASS_water=false\n")
        with patch.object(run.godot_process, "run", return_value=result):
            self.assertFalse(run.run_one("mock", "water")[0])

    @unittest.skipUnless(sys.platform == "win32", "Windows process tree")
    def test_output_limit_stops_noisy_process(self):
        with patch.object(run.godot_process, "OUTPUT_LIMIT", 8192):
            result = run.godot_process.run(
                [sys.executable, "-c", "print('x' * 65536)"], run.ROOT, 5)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b"output limit exceeded", result.stdout)
        self.assertLess(len(result.stdout), 8192)

    @unittest.skipUnless(sys.platform == "win32", "Windows process tree")
    def test_timeout_stops_descendant(self):
        import win32api
        import win32con
        import win32event

        launcher = (
            "import subprocess, sys; "
            "child = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(15)']); "
            "print(child.pid, flush=True); child.wait()"
        )
        with self.assertRaises(subprocess.TimeoutExpired) as caught:
            run.godot_process.run([sys.executable, "-c", launcher], run.ROOT, 2)
        pid = int(caught.exception.output.strip())
        try:
            process = win32api.OpenProcess(win32con.SYNCHRONIZE, False, pid)
        except win32api.error as error:
            self.assertEqual(error.winerror, 87)  # PID already gone.
        else:
            try:
                self.assertEqual(win32event.WaitForSingleObject(process, 2000), win32event.WAIT_OBJECT_0)
            finally:
                process.Close()

    def test_stale_scene_check_never_writes(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(generate_entries, "ROOT", Path(tmp)):
            root = Path(tmp)
            (root / "data").mkdir()
            (root / "scenes").mkdir()
            (root / "test.gd").touch()
            entry = {"script": "test.gd", "root": "Root"}
            (root / "data/entries.json").write_text(json.dumps({"pcg_test": entry, "play_test": entry}))
            generate_entries.generate()
            generate_entries.generate(check=True)
            entry["root"] = "Changed"
            (root / "data/entries.json").write_text(json.dumps({"pcg_test": entry, "play_test": entry}))
            with self.assertRaisesRegex(ValueError, "stale scene"):
                generate_entries.generate(check=True)
            self.assertNotIn("Changed", (root / "scenes/play_test.tscn").read_text())

    def test_unowned_runtime_script_fails_drift(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(doc_drift, "ROOT", Path(tmp)):
            root = Path(tmp)
            (root / "scripts").mkdir()
            (root / "docs/modules").mkdir(parents=True)
            (root / "scripts/a.gd").touch()
            (root / "docs/modules/a.md").write_text("---\nowner_files:\n  - scripts/a.gd\n---\n")
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(doc_drift.main(), 0)
                (root / "scripts/b.gd").touch()
                self.assertEqual(doc_drift.main(), 1)

    def test_folding_failure_propagates(self):
        calls = []

        def run_case(_exe, _name, args):
            calls.append(args[-1])
            return args[-1] != "crawl", "", "fixture"

        with patch.object(sys, "argv", ["run.py", "playground_folding"]), \
                patch.object(run, "godot_bin", return_value="mock"), \
                patch.object(run, "run_one", side_effect=run_case), contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(run.main(), 1)
        self.assertEqual(calls, ["idle", "jump", "crawl", "move_crawl"])

    def test_python_failure_stops_full_run(self):
        with patch.object(sys, "argv", ["run.py"]), patch.object(run.subprocess, "run") as command:
            command.side_effect = lambda args, **kwargs: subprocess.CompletedProcess(args, int("unittest" in args))
            self.assertEqual(run.main(), 1)
            self.assertIn("unittest", command.call_args.args[0])

    def test_localization_failure_stops_quick_and_full_runs(self):
        for args in (["run.py", "--quick"], ["run.py"]):
            with self.subTest(args=args), patch.object(sys, "argv", args), patch.object(run.subprocess, "run") as command:
                command.return_value = subprocess.CompletedProcess([], 1)
                self.assertEqual(run.main(), 1)
                command.assert_called_once()
                self.assertIn("tools/check_localization.py", command.call_args.args[0])


if __name__ == "__main__":
    unittest.main()
