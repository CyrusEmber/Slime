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
        (self.baseline / "render_metrics.json").write_text('{"hero":{"frame_ms":2,"draw_calls":40,"primitives":100}}')
        Image.new("RGB", (16, 9), (100, 70, 50)).save(self.baseline / "hero.png")
        self.reviews = self.tmp / "reviews"
        self.reviews.mkdir()
        self.index = self.reviews / "index.md"
        self.index.write_text("# Rounds\n")
        self.enterContext(patch.multiple(round_tool, SS_ROOT=self.captures, REVIEWS=self.reviews,
                                         INDEX=self.index, REFERENCE=self.tmp / "no-reference"))
        self.enterContext(patch.object(round_tool, "git", return_value="abc123"))
        self.enterContext(patch.dict("os.environ", {"GODOT": "mock-godot"}))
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
            self.assertEqual(Path(cmd[1]).name, "capture.py")
            shutil.copytree(self.baseline, self.captures / cmd[cmd.index("--") + 1], dirs_exist_ok=True)
        else:
            subprocess.run(cmd, check=True, capture_output=True)

    def test_reference_targets_and_required_metrics(self):
        row = {key: limits.get("min", 0) for key, limits in round_tool.load_targets()["all_shots"].items()}
        self.assertTrue(round_tool.check_targets({"hero": row}))
        with self.assertRaisesRegex(ValueError, "hero.delta_luma"):
            round_tool.check_targets({"hero": row}, reference=True)
        row.update({key: 0 for key in round_tool.load_targets()["reference"]})
        self.assertTrue(round_tool.check_targets({"hero": row}, reference=True))
        row["delta_luma"] = 1.0
        with contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertFalse(round_tool.check_targets({"hero": row}, reference=True))
        self.assertIn("FAIL  hero.delta_luma=", output.getvalue())
        self.assertFalse(round_tool.check_targets({"hero": row}))
        del row["primitives"]
        with self.assertRaisesRegex(ValueError, "hero.primitives"):
            round_tool.check_targets({"hero": row})

    def test_high_load_warning_and_ceiling(self):
        row = {k: v.get("min", 0) for k, v in round_tool.load_targets()["all_shots"].items()}
        for count, label in [(2000000, "PASS"), (2000001, "WARN"), (3000000, "WARN"), (3000001, "FAIL")]:
            with self.subTest(count=count), contextlib.redirect_stdout(io.StringIO()) as output:
                ok = round_tool.check_targets({"hero": {**row, "primitives": count}})
                self.assertEqual(ok, label != "FAIL")
                self.assertIn(f"{label}  hero.primitives={count} ", output.getvalue())

    def test_missing_hue_requires_explicit_zero_samples(self):
        row = {k: v.get("min", 0) for k, v in round_tool.load_targets()["all_shots"].items()}
        del row["shadow_hue_deg"]
        with self.assertRaisesRegex(ValueError, "hero.shadow_hue_deg"):
            round_tool.check_targets({"hero": row})
        for count in (1, -1, False, None):
            with self.subTest(count=count), self.assertRaisesRegex(ValueError, "hero.shadow"):
                round_tool.check_targets({"hero": {**row, "shadow_sample_count": count}})
        row["shadow_sample_count"] = 0
        self.assertTrue(round_tool.check_targets({"hero": row}))
        row["shadow_hue_deg"] = 220
        with self.assertRaisesRegex(ValueError, "hero.shadow_sample_count"):
            round_tool.check_targets({"hero": row})

    def test_reference_used_by_capture(self):
        ref = self.tmp / "ref.png"
        Image.new("RGB", (16, 9), "white").save(ref)
        with patch.object(round_tool, "REFERENCE", ref), contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertEqual(round_tool.main(["new", "base"]), 0)
        self.assertIn("FAIL  hero.delta_luma=", output.getvalue())
        self.assertFalse(round_tool.read_json(self.captures / "new/meta.json")["targets_ok"])
        self.assertIn("pending", self.index.read_text())

    def test_review_attachments_and_index_sections(self):
        self.index.write_text("| Date | Label | Commit | Change | Metrics | Verdict |\n"
                              "|---|---|---|---|---|---|\n\n## Characters\n| Date | Character | Review |\n")
        self.assertEqual(round_tool.main(["new", "base"]), 0)
        index = self.index.read_text()
        self.assertLess(index.index("| new |"), index.index("## Characters"))
        replay = self.captures / "new/jump.gif"
        replay.write_bytes(b"replay")
        self.assertEqual(round_tool.main(["new", "--attach", "../base/hero.png"]), 1)
        self.assertEqual(round_tool.main(["new", "--attach", "jump.gif"]), 0)
        replay.unlink()
        self.assertEqual(round_tool.main(["new", "--promote"]), 1)
        self.assertEqual(self.index.read_text(), index)
        replay.write_bytes(b"changed")
        self.assertEqual(round_tool.main(["new", "--promote"]), 1)
        self.assertFalse(list(self.reviews.glob("*-new")))
        replay.write_bytes(b"replay")
        for _ in range(2):
            self.assertEqual(round_tool.main(["new", "--promote"]), 0)
        dest, = self.reviews.glob("*-new")
        self.assertEqual((dest / "jump.gif").read_bytes(), b"replay")
        self.assertEqual(self.index.read_text().count("| new |"), 1)
        self.assertEqual(round_tool.main(["new", "--attach", "jump.gif"]), 1)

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

    def test_staged_evidence_is_verified_before_publish(self):
        self.assertEqual(round_tool.main(["new", "base"]), 0)
        (self.captures / "new/replay.mp4").write_bytes(b"reviewed")
        self.assertEqual(round_tool.main(["new", "--attach", "replay.mp4"]), 0)
        copy = shutil.copyfile

        def corrupt_copy(src, dest):
            copy(src, dest)
            if dest.name == "replay.mp4":
                dest.write_bytes(b"changed during publication")

        with patch.object(shutil, "copyfile", side_effect=corrupt_copy):
            self.assertEqual(round_tool.main(["new", "--promote"]), 1)
        self.assertIn("| pending |", self.index.read_text())
        self.assertFalse(list(self.reviews.glob("*-new")))
        self.assertEqual(round_tool.main(["new", "--promote"]), 0)
        dest, = self.reviews.glob("*-new")
        self.assertEqual((dest / "replay.mp4").read_bytes(), b"reviewed")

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
