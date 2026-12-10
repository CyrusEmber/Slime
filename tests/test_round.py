"""Regression checks for round evidence, using a temporary review index and capture folders."""
import contextlib
import importlib.util
import io
import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("round_tool", ROOT / "tools/round.py")
round_tool = importlib.util.module_from_spec(spec)
spec.loader.exec_module(round_tool)


class ReviewRoundTest(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.captures = self.tmp / "captures"
        self.baseline = self.captures / "base"
        self.baseline.mkdir(parents=True)
        manifest = {"hero": {"resolution": [16, 9]}}
        (self.baseline / "shots.json").write_text(json.dumps(manifest))
        (self.baseline / "render_metrics.json").write_text('{"hero":{"frame_ms":2,"draw_calls":40}}')
        Image.new("RGB", (16, 9), (100, 70, 50)).save(self.baseline / "hero.png")
        self.reviews = self.tmp / "reviews"
        self.reviews.mkdir()
        self.index = self.reviews / "index.md"
        self.index.write_text("# Rounds\n")
        self.enterContext(patch.multiple(round_tool, SS_ROOT=self.captures, REVIEWS=self.reviews,
                                         INDEX=self.index, REFERENCE=self.tmp / "no-reference"))
        self.enterContext(patch.object(round_tool, "git", return_value="abc123"))
        self.enterContext(patch.dict("os.environ", {"GODOT": "mock-godot"}))
        self.run_stage = round_tool.run
        self.stages = []
        self.fail_at = ""
        self.enterContext(patch.object(round_tool, "run", self.dispatch))
        self.enterContext(contextlib.redirect_stdout(io.StringIO()))
        self.enterContext(contextlib.redirect_stderr(io.StringIO()))

    def dispatch(self, cmd, stage):
        self.stages.append(stage)
        if stage == self.fail_at:
            raise subprocess.CalledProcessError(1, cmd)
        if stage == "shoot":
            shutil.copytree(self.baseline, self.captures / cmd[6], dirs_exist_ok=True)
        else:
            self.run_stage(cmd, stage)

    def test_failed_stages_leave_label_retryable(self):
        for failed in ("shoot", "compare", "measure"):
            with self.subTest(failed=failed):
                self.fail_at = failed
                self.assertEqual(round_tool.main(["new", "base"]), 1)
                self.assertFalse((self.captures / "new").exists())
                self.assertEqual(self.index.read_text(), "# Rounds\n")
        self.fail_at = ""
        self.assertEqual(round_tool.main(["new", "base"]), 0)

    def test_promotion_uses_saved_bytes_and_one_row(self):
        self.assertEqual(round_tool.main(["new", "base", "hero"]), 0)
        self.assertEqual(round_tool.main(["base", "base"]), 1)
        self.assertEqual(round_tool.main(["new", "base"]), 1)
        self.assertEqual(round_tool.main(["new", "other", "--promote"]), 1)
        self.assertEqual(round_tool.main(["new", "--promote"]), 0)
        self.assertEqual(round_tool.main(["new", "base", "hero", "--promote"]), 0)
        self.assertEqual(self.stages, ["shoot", "compare", "measure"])
        self.assertEqual(self.index.read_text().count("| new |"), 1)
        self.assertIn("| keep |", self.index.read_text())
        dest, = self.reviews.glob("*-new")
        for src, name in round_tool.REVIEW_FILES.items():
            self.assertEqual((dest / name).read_bytes(), (self.captures / "new" / src).read_bytes())

    def test_damaged_evidence_is_not_published(self):
        self.assertEqual(round_tool.main(["new", "base", "hero"]), 0)
        metrics = self.captures / "new" / "metrics.json"
        metrics.write_bytes(metrics.read_bytes() + b" ")
        self.assertEqual(round_tool.main(["new", "--promote"]), 1)
        self.assertIn("| pending |", self.index.read_text())
        self.assertFalse(list(self.reviews.glob("*-new")))

    def test_compare_allows_weather_change_with_fixed_camera(self):
        clear = self.baseline
        rainy = self.captures / "rainy"
        shutil.copytree(clear, rainy)
        camera = {"resolution": [16, 9], "eye": [0, 3, 4]}
        (clear / "shots.json").write_text(json.dumps({"hero": {**camera, "weather": "sunset"}}))
        manifest = rainy / "shots.json"
        manifest.write_text(json.dumps({"hero": {**camera, "weather": "rainy"}}))
        command = [
            sys.executable, ROOT / "tools/compare_islet.py",
            clear, rainy, self.tmp / "compare.png",
        ]
        self.assertEqual(subprocess.run(command, capture_output=True).returncode, 0)
        camera["eye"] = [0, 3, 5]
        manifest.write_text(json.dumps({"hero": {**camera, "weather": "rainy"}}))
        result = subprocess.run(command, capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("same camera settings", result.stderr)

    def test_index_write_failure_rolls_back_new_review(self):
        self.assertEqual(round_tool.main(["new", "base"]), 0)
        with patch.object(Path, "replace", side_effect=PermissionError("index is busy")):
            self.assertEqual(round_tool.main(["new", "--promote"]), 1)
        self.assertFalse(list(self.reviews.glob("*-new")))
        self.assertIn("| pending |", self.index.read_text())
        self.assertEqual(round_tool.main(["new", "--promote"]), 0)


if __name__ == "__main__":
    unittest.main()
