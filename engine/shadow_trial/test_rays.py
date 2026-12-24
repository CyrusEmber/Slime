import unittest
from pathlib import Path

import numpy as np

import build
from check_rays import cone_bound


class RayBounds(unittest.TestCase):
    def test_partial_and_total_eclipse(self):
        # Unit cube centered five metres away. A cone that is wider than
        # the front face still intersects at the center but fails the bound.
        boxes = np.array([[[1,0,0,0], [0,1,0,0], [0,0,1,-5]]], float)
        points = np.array([[0,0,0],[0.45,0,0],[1,0,0]],float)
        aim = np.array([0,0,1],float)
        distances, _ = cone_bound(points,aim,boxes,0.02)
        self.assertAlmostEqual(distances[0], 4.5001)
        self.assertTrue(np.isinf(distances[1:]).all())
        self.assertTrue(np.isinf(cone_bound(points,aim,boxes,0.12)[0]).all())
        self.assertTrue(np.isinf(cone_bound(points,-aim,boxes,0.0)[0]).all())

    def test_isolated_shader(self):
        shaders = build.overlays(Path("unused"), rays=True)
        self.assertIn("solar_visibility(point", shaders[build.GL / "scene_forward_clustered.glsl"])
        self.assertNotIn("sun_rays", "".join(build.overlays(Path("unused"), world=True).values()))


if __name__ == "__main__":
    unittest.main()
