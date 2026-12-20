"""Exercise ROI measurement on a known capture fixture."""

import json
from pathlib import Path
import sys
import tempfile
import unittest

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from measure_islet import image_stats, measure


class MeasureIsletTests(unittest.TestCase):
    def test_reef_transects_are_camera_specific(self):
        with tempfile.TemporaryDirectory() as directory:
            capture = Path(directory)
            (capture / "render_metrics.json").write_text('{"reef": {}}')
            shot = dict(target_xz=[2.6, -1.48], fov_deg=28, resolution=[1280, 720])

            def sample(eye):
                (capture / "shots.json").write_text(json.dumps({"reef": dict(shot, eye=eye)}))
                return measure(capture)["reef"]

            image = Image.new("RGB", (1280, 720))
            # Bright features in separate depth and surf bands, away from either edge.
            image.paste((255, 255, 255), (140, 60, 189, 62))
            image.paste((128, 128, 128), (134, 382, 154, 384))
            # Exclude the neighbouring rock, exposed sand and offshore bright band.
            image.paste((255, 255, 255), (156, 372, 189, 374))
            image.paste((255, 255, 255), (134, 396, 154, 398))
            image.paste((255, 255, 255), (134, 282, 189, 284))
            image.paste((64, 64, 64), (140, 330, 189, 332))
            image.save(capture / "reef.png")
            for eye, foam in [([2.6, 6.5398, 2.6004], 64), ([8.4, 6.5398, -1.6796], 128)]:
                with self.subTest(eye=eye):
                    result = sample(eye)
                    self.assertAlmostEqual(result["water_depth_span"], 1.0)
                    self.assertAlmostEqual(result["foam_contrast"], foam / 255)
            with self.assertRaisesRegex(ValueError, "Recalibrate"):
                sample([8.4, 6.5398, -1.6])
            for key, value in [("fov_deg", 29), ("resolution", [640, 360]), ("target_xz", [2.6, -1.5])]:
                with self.subTest(key=key):
                    original = shot[key]
                    shot[key] = value
                    with self.assertRaisesRegex(ValueError, "Recalibrate"):
                        sample([8.4, 6.5398, -1.6796])
                    shot[key] = original

    def test_shadow_sample_count(self):
        image = Image.new("RGB", (4, 3), "black")
        stats = image_stats(image)[0]
        self.assertEqual(stats["shadow_sample_count"], 0)
        self.assertNotIn("shadow_hue_deg", stats)
        image.putpixel((0, 0), (0, 0, 100))
        stats = image_stats(image)[0]
        self.assertEqual(stats["shadow_sample_count"], 1)
        self.assertAlmostEqual(stats["shadow_hue_deg"], 240, places=3)

    def test_roi(self):
        with tempfile.TemporaryDirectory() as directory:
            capture = Path(directory)
            image = Image.new("RGB", (4, 3))
            image.putpixel((1, 1), (255, 255, 255))
            image.save(capture / "beach.png")
            (capture / "shots.json").write_text(json.dumps({"beach": {}}))
            (capture / "render_metrics.json").write_text(json.dumps({"beach": {"draw_calls": 3}}))

            baseline = measure(capture)
            self.assertNotIn("roi_luma_mean", baseline["beach"])
            self.assertEqual(baseline["beach"]["draw_calls"], 3)
            self.assertEqual(baseline["beach"]["luma_p50"], 0.0)
            sampled = measure(capture, roi=("beach", 1, 1, 3, 2))
            self.assertAlmostEqual(sampled["beach"].pop("roi_luma_mean"), 0.5)
            self.assertEqual(sampled, baseline)

            for rect in [(1, 1, 1, 2), (-1, 1, 3, 2), (1, 1, 5, 2), (1, 2, 3, 1)]:
                with self.subTest(rect=rect), self.assertRaisesRegex(ValueError, "non-empty rectangle"):
                    measure(capture, roi=("beach", *rect))
            with self.assertRaisesRegex(ValueError, "Unknown ROI shot"):
                measure(capture, roi=("reef", 1, 1, 3, 2))


if __name__ == "__main__":
    unittest.main()
