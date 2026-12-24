"""Run against the pinned engine tree without modifying it or building a player."""
from math import radians, sqrt, tan
from pathlib import Path
import unittest

import build


class DirectionalRadius(unittest.TestCase):
    def test_player_overlay_round_trip(self):
        sources = {}
        build.apply_sun(build.SRC, sources, reverse=True)
        original = sources.copy()
        build.apply_sun(build.SRC, sources, reverse=False)
        installed = sources.copy()
        shader = installed[build.GL / "scene_forward_clustered.glsl"]
        self.assertEqual(shader.count(b"sample_sun_shadow(directional_shadow_atlas"), 4)
        self.assertEqual(shader.count(b"atomicMax(sun_next."), 1)
        self.assertNotIn(b"SLIME_SUN_TRIAL", b"".join(installed.values()))
        build.apply_sun(build.SRC, sources, reverse=False)
        self.assertTrue(sources == installed)
        build.apply_sun(build.SRC, sources, reverse=True)
        self.assertTrue(sources == original)

    def test_world_units(self):
        for diameter in (0.0, 0.5, 1.5):
            for separation in (0.0, 0.05, 4.0):
                for depth in (12.0, 54.0, 120.0, 256.0):
                    receiver = 0.3
                    blocker = receiver + separation / depth
                    gap = max(blocker - receiver, 0.0)
                    slope = tan(radians(diameter))
                    half = slope / (1.0 + sqrt(1.0 + slope * slope))
                    radius = gap * depth * half * 2.0
                    self.assertAlmostEqual(radius, separation * tan(radians(diameter / 2)) * 2.0)
                    self.assertAlmostEqual(gap * depth, depth * (1-receiver) * gap / (1-receiver))

    def test_forward_plus_overlay(self):
        changes = build.overlays(Path("unused"), world=True)
        frag = changes[build.GL / "scene_forward_clustered.glsl"]
        shader = changes[build.SH / "scene_forward_lights_inc.glsl"]
        self.assertNotIn("sun_next", frag)
        self.assertNotIn("sun_masks", "".join(changes.values()))
        for index, component in enumerate("xyzw", 1):
            self.assertEqual(frag.count(f".uv_scale{index}, directional_lights.data[i].shadow_z_range.{component},"), 1)
        for expression in ("gap * split_depth", "1.0 + sqrt(1.0 + slope * slope)",
                           "distance_world * slope * blur", "-atlas_per_unit * radius_world"):
            self.assertEqual(shader.count(expression), 2)
        classic = build.overlays(Path("unused"))
        self.assertIn("sun_next", classic[build.GL / "scene_forward_clustered.glsl"])
        self.assertNotIn("sun_world_dense", classic[build.SH / "scene_forward_lights_inc.glsl"])


if __name__ == "__main__":
    unittest.main()
