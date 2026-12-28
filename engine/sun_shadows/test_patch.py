"""Check the production overlay in memory against the pinned Godot sources."""
from pathlib import Path
import unittest

from patch import apply_sun
from shelter import apply_shelter

ROOT = Path(__file__).resolve().parents[1] / ".build/godot-4.7.2-stable"
FRAG = ROOT / "servers/rendering/renderer_rd/shaders/forward_clustered/scene_forward_clustered.glsl"


class SunOverlay(unittest.TestCase):
    def test_sheltered_view_round_trip(self):
        sources = {}
        apply_shelter(ROOT, sources, reverse=True)
        stock = sources.copy()
        apply_shelter(ROOT, sources, reverse=False)
        self.assertEqual(len(sources), 2)
        for data in sources.values():
            self.assertEqual(data.count(b"visible_layers & 0xfff00000u) == 0x100000u"), 1)
        installed = sources.copy()
        apply_shelter(ROOT, sources, reverse=False)
        self.assertEqual(installed, sources)
        apply_shelter(ROOT, sources, reverse=True)
        self.assertEqual(stock, sources)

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
        self.assertIn("if (sc_use_sun_history() && sun_phase != 0u)", shader)
        calls = [line for line in shader.splitlines() if "sample_sun_shadow(directional_shadow_atlas" in line]
        self.assertEqual(len(calls), 4)
        for call, axis in zip(calls, "xyzw"):
            self.assertIn(f"shadow_z_range.{axis},", call)
            self.assertTrue(call.endswith(", sun_phase);"))
        self.assertEqual(shader.count("atomicMax(sun_next."), 1)

    def test_history_specialization_follows_the_current_view(self):
        apply_sun(ROOT, self.sources, reverse=False)
        rd = ROOT / "servers/rendering/renderer_rd"
        fc = rd / "forward_clustered"
        fields = self.sources[fc / "scene_shader_forward_clustered.h"].decode().split("uint32_t packed_1;", 1)[1]
        before, _ = fields.split("uint32_t use_sun_history : 1;", 1)
        self.assertEqual(before.count(": 1;"), 6)
        glsl = self.sources[FRAG.with_name("scene_forward_clustered_inc.glsl")].decode()
        self.assertIn("bool sc_use_sun_history() {\n\treturn ((sc_packed_1() >> 6) & 1U) != 0;", glsl)
        cpp = self.sources[fc / "render_forward_clustered.cpp"].decode()
        availability = "base_specialization.use_sun_history = rb_data->sun_frame == RSG::rasterizer->get_frame_number();"
        self.assertLess(cpp.index("rb_data->prepare_sun_masks(generation,"), cpp.index(availability))
        self.assertLess(cpp.index(availability), cpp.index("uint32_t opaque_pass_uniform_buffer_index ="))

    def test_early_depth_excludes_coverage_changes(self):
        apply_sun(ROOT, self.sources, reverse=False)
        compiler = ROOT / "servers/rendering/renderer_rd/forward_clustered/scene_shader_forward_clustered.cpp"
        code = self.sources[compiler].decode()
        self.assertIn('actions.usage_flag_pointers["DEPTH"] = &uses_fragment_depth;', code)
        guard = code.split('gen_code.defines.push_back("#define SLIME_EARLY_SUN_TESTS', 1)[0].rsplit("if (", 1)[1]
        for term in ("!uses_fragment_depth", "!uses_discard", "!uses_alpha_clip", "!uses_alpha_antialiasing",
                     "alpha_antialiasing_mode == ALPHA_ANTIALIASING_OFF", "!stencil_enabled"):
            self.assertIn(term, guard)
        shader = self.sources[FRAG].decode()
        self.assertEqual(shader.count("layout(early_fragment_tests) in;"), 1)
        passes = shader.split("layout(early_fragment_tests) in;", 1)[0].rsplit("#if ", 1)[1]
        self.assertIn("defined(SLIME_EARLY_SUN_TESTS)", passes)
        for flag in ("UBERSHADER", "MODE_RENDER_DEPTH", "MODE_DUAL_PARABOLOID", "ENABLE_CLIP_ALPHA",
                     "MODE_RENDER_SDF", "USE_MULTIVIEW", "MODE_RENDER_MATERIAL"):
            self.assertIn(f"!defined({flag})", passes)

    def test_validate_history_size_before_shading(self):
        apply_sun(ROOT, self.sources, reverse=False)
        cpp = ROOT / "servers/rendering/renderer_rd/forward_clustered/render_forward_clustered.cpp"
        self.assertIn(b"sun->sun_size == p_screen_size", self.sources[cpp])
        self.assertNotIn(b"sun_next.values.length()", self.sources[FRAG])


if __name__ == "__main__":
    unittest.main()
