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
