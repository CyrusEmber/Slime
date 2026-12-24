"""Validate the temporary camera selector and per-pixel diagnostic packing."""
from pathlib import Path
import unittest

import numpy as np

import build


class MovingReceiver(unittest.TestCase):
    def test_depth_order_and_channels(self):
        def packed(depth, gel, before, after):
            z = int(np.float16(depth).view(np.uint16))
            return ((~z & 0x7fff) << 17) | (int(gel) << 16) | (before << 8) | after

        sample = packed(2.785,True,50,80)
        self.assertGreater(sample, packed(3.123,False,255,255))
        self.assertGreater(packed(2.4,False,0,0), sample)
        self.assertEqual((sample >> 16) & 1, 1)
        self.assertEqual((sample >> 8) & 255, 50)
        self.assertEqual(sample & 255, 80)

    def test_motion_isolated(self):
        changes = build.overlays(Path("unused"), motion=True)
        ubo = changes[build.RD / "storage_rd/render_scene_data_rd.cpp"]
        self.assertIn("(camera_visible_layers & (1u << 27)) ? 2 : 1", ubo)
        shader = changes[build.GL / "scene_forward_clustered.glsl"]
        self.assertIn("#define TRIAL_HISTORY_CHECK", shader)
        self.assertLess(shader.index("motion_current = shadow;"), shader.index("atomicMax(motion_samples"))
        self.assertIn("variant >= 1 && variant <= 3", changes[build.SH / "scene_forward_lights_inc.glsl"])
        self.assertNotIn("motion_samples", "".join(build.overlays(Path("unused"),edges=True,history_check=True).values()))


if __name__ == "__main__":
    unittest.main()
