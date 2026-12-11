"""Checks that splash comparisons keep the camera and timeline matched."""

import copy
import json
import sys
import tempfile
import unittest
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import review_splash


def capture_metadata():
    drop = {
        "launch_x_mps": 0.0,
        "impact_xz_m": [3.7, -2.7],
        "impact_velocity_mps": [0.0, -3.4, 0.0],
        "frames": {str(t): {} for t in (17, 50, 100, 167, 267, 400, 600)},
    }
    return {
        "frame_px": [32, 18], "camera_position_m": [4.2, 2.2, 0.9],
        "camera_fov_deg": 34.0, "water_grid_spacing_m": 0.2,
        "vertical": copy.deepcopy(drop), "oblique": copy.deepcopy(drop),
    }


class SplashReviewTest(unittest.TestCase):
    def test_rejects_different_camera_contact_or_times(self):
        before = capture_metadata()
        for key, value in (
                ("camera_fov_deg", 35.0),
                ("impact_velocity_mps", [0.0, -2.2, 0.0]),
                ("frames", {"17": {}, "100": {}, "167": {}, "267": {}}),
        ):
            with self.subTest(key=key):
                after = copy.deepcopy(before)
                target = after if key.startswith("camera_") else after["vertical"]
                target[key] = value
                with self.assertRaises(ValueError):
                    review_splash.matched_times(before, after)

    def test_requires_every_replay_step_on_both_builds(self):
        metadata = capture_metadata()
        metadata.update(capture_mode="impact-replay", camera_direction=[0.0, 0.0, -1.0], water_phase=1.75)
        for name in review_splash.VIEWS:
            metadata[name]["frames"] = {str(round(tick * 1000 / 60)): {} for tick in range(1, 37)}
        mode, times = review_splash.matched_times(metadata, metadata)
        self.assertEqual("impact-replay", mode)
        self.assertEqual(36, len(times["vertical"]))
        del metadata["vertical"]["frames"]["133"]
        with self.assertRaisesRegex(ValueError, "every 60 Hz step"):
            review_splash.matched_times(metadata, metadata)

    def test_builds_sheet_replay_and_audit_without_replacing_a_review(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            before, after, result = (root / name for name in ("before", "after", "review"))
            metadata = capture_metadata()
            for directory, color in ((before, "blue"), (after, "green")):
                directory.mkdir()
                (directory / "metrics.json").write_text(json.dumps(metadata), encoding="utf-8")
                for view in review_splash.VIEWS:
                    for time in metadata[view]["frames"]:
                        Image.new("RGB", (32, 18), color).save(directory / f"{view}_{int(time):04d}ms.png")
            reference = root / "ref.png"
            Image.new("RGB", (96, 32), "grey").save(reference)
            review_splash.review(before, after, result, reference)
            with Image.open(result / "compare_vertical.png") as sheet:
                self.assertEqual("PNG", sheet.format)
                self.assertGreater(sheet.width, 1400)
            with Image.open(result / "replay_oblique.gif") as replay:
                self.assertEqual(7, replay.n_frames)
            self.assertTrue((result / "self_review.md").exists())
            manifest_path = result / "review.json"
            self.assertEqual("before", json.loads(manifest_path.read_text())["baseline"])
            with self.assertRaises(FileExistsError):
                review_splash.review(before, after, result, reference)


if __name__ == "__main__":
    unittest.main()
