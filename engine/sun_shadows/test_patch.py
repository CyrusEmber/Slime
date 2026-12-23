"""Check the production overlay in memory against the pinned Godot sources."""
from pathlib import Path
import unittest

from patch import apply_sun

ROOT = Path(__file__).resolve().parents[1] / ".build/godot-4.7.2-stable"
FRAG = ROOT / "servers/rendering/renderer_rd/shaders/forward_clustered/scene_forward_clustered.glsl"


class SunOverlay(unittest.TestCase):
    def setUp(self):
        self.sources = {}
        apply_sun(ROOT, self.sources, reverse=True)

    def test_repeat_and_remove(self):
        original = self.sources.copy()
        apply_sun(ROOT, self.sources, reverse=False)
        installed = self.sources.copy()
        apply_sun(ROOT, self.sources, reverse=False)
        self.assertEqual(self.sources, installed)
        apply_sun(ROOT, self.sources, reverse=True)
        self.assertEqual(self.sources, original)

    def test_reject_damaged_overlay(self):
        apply_sun(ROOT, self.sources, reverse=False)
        self.sources[FRAG] = self.sources[FRAG].replace(b"// SLIME_SUN_END", b"", 1)
        with self.assertRaisesRegex(ValueError, "Incomplete sun overlay"):
            apply_sun(ROOT, self.sources, reverse=False)

    def test_only_primary_light_rotates_with_shadow_history(self):
        apply_sun(ROOT, self.sources, reverse=False)
        shader = self.sources[FRAG].decode()
        self.assertIn("sun_phase = i == 0u ? implementation_data.sun_shadow_phase : 0u;", shader)
        self.assertIn("if (sun_phase != 0u)", shader)
        calls = [line for line in shader.splitlines() if "sample_sun_shadow(directional_shadow_atlas" in line]
        self.assertEqual(len(calls), 4)
        for call, axis in zip(calls, "xyzw"):
            self.assertIn(f"shadow_z_range.{axis},", call)
            self.assertTrue(call.endswith(", sun_phase);"))
        self.assertEqual(shader.count("atomicMax(sun_next."), 1)

    def test_validate_history_size_before_shading(self):
        apply_sun(ROOT, self.sources, reverse=False)
        cpp = ROOT / "servers/rendering/renderer_rd/forward_clustered/render_forward_clustered.cpp"
        self.assertIn(b"sun->sun_size == p_screen_size", self.sources[cpp])
        self.assertNotIn(b"sun_next.values.length()", self.sources[FRAG])


if __name__ == "__main__":
    unittest.main()
