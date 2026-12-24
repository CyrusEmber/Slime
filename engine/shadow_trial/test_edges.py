from pathlib import Path
from math import ceil, floor
import unittest

import build


class AdaptiveRadius(unittest.TestCase):
    def test_uniform_area_strata(self):
        for samples in (8, 12, 24):
            areas = []
            for i in range(samples):
                middle = (i + 0.5) / samples
                delta = 1.0 / (3.0 * (i + 0.5))
                areas.extend([middle * (1-delta), middle, middle * (1+delta)])
            for index, r2 in enumerate(areas):
                self.assertAlmostEqual(r2, (index + 0.5) / (3 * samples))

    def test_variants(self):
        result = build.overlays(Path("unused"), edges=True)
        shader = result[build.SH / "scene_forward_lights_inc.glsl"]
        self.assertIn("variant == 1 || variant == 2", shader)
        self.assertIn("variant == 2 || variant == 3", shader)
        self.assertIn("distance_world * slope * blur", shader)
        self.assertIn("adaptive && s > 0.001 && s < 7.999", shader)
        self.assertIn("return half(s / 24.0)", shader)
        cpp = result[build.FC / "render_forward_clustered.cpp"]
        self.assertIn("ray_uniform.binding = 39", cpp)
        self.assertIn("mode % 10 == 2 || mode % 10 == 3", cpp)
        self.assertNotIn("sun_rays", "".join(build.overlays(Path("unused")).values()))

    def test_history_progress(self):
        self.assertEqual(round(0.86 * 3), 3)
        for target in range(256):
            for old in range(256):
                blended = 0.86 * old + 0.14 * target
                encoded = floor(blended) if blended > target else ceil(blended)
                if old == target:
                    self.assertEqual(encoded, target)
                else:
                    self.assertLess(abs(encoded-target), abs(old-target))
        result = build.overlays(Path("unused"), edges=True, history_check=True)
        self.assertIn("variant >= 1 && variant <= 3", result[build.SH / "scene_forward_lights_inc.glsl"])
        shader = result[build.GL / "scene_forward_clustered.glsl"]
        self.assertIn("#define TRIAL_HISTORY_CHECK", shader)
        self.assertIn("encoded_s > target_s ? floor(encoded_s) : ceil(encoded_s)", shader)


if __name__ == "__main__":
    unittest.main()
