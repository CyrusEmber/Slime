import contextlib
import io
import json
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
            command.side_effect = [run.subprocess.CompletedProcess([], code) for code in (0, 0, 1)]
            self.assertEqual(run.main(), 1)
            self.assertIn("unittest", command.call_args.args[0])


if __name__ == "__main__":
    unittest.main()
