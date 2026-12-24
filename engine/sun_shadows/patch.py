"""Install or remove the pinned Forward+ sun shader and per-view history."""
import os
from pathlib import Path
import re
import textwrap

HERE = Path(__file__).resolve().parent
BLOCK = re.compile(r"^// SLIME_SUN_BEGIN\n.*?^// SLIME_SUN_END\n", re.M | re.S)


def apply_sun(root, sources, reverse):
    rd = root / "servers/rendering/renderer_rd"
    fc = rd / "forward_clustered"
    gl = rd / "shaders/forward_clustered"
    header = fc / "render_forward_clustered.h"
    cpp = fc / "render_forward_clustered.cpp"
    pipeline = fc / "scene_shader_forward_clustered.h"
    compiler = fc / "scene_shader_forward_clustered.cpp"
    inc = gl / "scene_forward_clustered_inc.glsl"
    frag = gl / "scene_forward_clustered.glsl"
    files = {}
    for path in (header, cpp, pipeline, compiler, inc, frag):
        text = sources[path].decode() if path in sources else path.read_text(encoding="utf8")
        clean, removed = BLOCK.subn("", text)
        if removed != text.count("// SLIME_SUN_BEGIN") or removed != text.count("// SLIME_SUN_END"):
            raise ValueError(f"Incomplete sun overlay in {path.name}")
        files[path] = clean

    def swap(path, old, new):
        src = files[path]
        if src.count(old) + src.count(new) != 1:
            raise ValueError(f"Check pinned {path.name}: {old}")
        files[path] = src.replace(new, old) if reverse else src.replace(old, new)

    def insert(path, anchor, code, after=False):
        lines = files[path].splitlines(keepends=True)
        matches = [i for i, line in enumerate(lines) if anchor in line]
        if len(matches) != 1:
            raise ValueError(f"Check pinned {path.name}: {anchor}")
        if not reverse:
            lines.insert(matches[0] + int(after), "// SLIME_SUN_BEGIN\n" + code.rstrip() + "\n// SLIME_SUN_END\n")
            files[path] = "".join(lines)

    def snippet(filename, tabs=0):
        return textwrap.indent((HERE / filename).read_text(encoding="utf8"), "\t" * tabs)

    swap(header, "uint32_t pad1;", "uint32_t sun_shadow_phase;")
    swap(inc, "uint pad1;", "uint sun_shadow_phase;")
    # A uniform branch around an atomic write can inhibit early depth rejection
    # even with history off. Specialize the existing pipeline key for this view.
    insert(pipeline, "uint32_t cluster_has_area_light : 1;",
           "\t" * 4 + "uint32_t use_sun_history : 1;", after=True)
    insert(inc, "bool sc_use_directional_soft_shadows() {", """bool sc_use_sun_history() {
	return ((sc_packed_1() >> 6) & 1U) != 0;
}""")
    # With history enabled, reject occluded fragments before running PCSS or
    # updating history. Do not move a depth/stencil write ahead of a discard,
    # a coverage change, a shader depth export or fallback face culling.
    insert(compiler, 'actions.usage_flag_pointers["DISCARD"] = &uses_discard;', """
	bool uses_fragment_depth = false;
	actions.usage_flag_pointers["DEPTH"] = &uses_fragment_depth;""", after=True)
    insert(compiler, "stencil_reference = stencil_referencei;", r"""
	if (!unshaded && !uses_fragment_depth && !uses_discard && !uses_alpha_clip && !uses_alpha_antialiasing &&
			alpha_antialiasing_mode == ALPHA_ANTIALIASING_OFF && !stencil_enabled) {
		gen_code.defines.push_back("#define SLIME_EARLY_SUN_TESTS\n");
	}""", after=True)
    insert(frag, "layout(location = 0) in vec3 vertex_interp;", r"""
#if defined(SLIME_EARLY_SUN_TESTS) && !defined(UBERSHADER) && !defined(ENABLE_CLIP_ALPHA) && \
		!defined(MODE_RENDER_DEPTH) && !defined(MODE_DUAL_PARABOLOID) && !defined(MODE_RENDER_SDF) && \
		!defined(MODE_RENDER_MATERIAL) && !defined(USE_MULTIVIEW)
layout(early_fragment_tests) in;
#endif""")
    insert(header, "ClusterBuilderRD *cluster_builder = nullptr;", """
		RID sun_masks[2];
		Size2i sun_size;
		uint64_t sun_frame = UINT64_MAX;
		uint64_t sun_generation = 0;
		void prepare_sun_masks(uint64_t p_generation, Size2i p_size);
		void free_sun_masks();""", after=True)
    module = HERE.parent / "modules/slime_jolt/slime_sun_shadows.h"
    insert(cpp, '#include "servers/rendering/renderer_rd/storage_rd/texture_storage.h"',
           '#include "' + Path(os.path.relpath(module, fc)).as_posix() + '"')
    free = "void RenderForwardClustered::RenderBufferDataForwardClustered::free_data() {"
    insert(cpp, free, snippet("buffers.cpp.inc"))
    insert(cpp, free, "\tfree_sun_masks();", after=True)
    insert(cpp, "uint32_t opaque_pass_uniform_buffer_index = _setup_environment(", """
	if (rb_data.is_valid()) {
		const bool eligible = !is_reflection_probe && rb->get_view_count() == 1 &&
				p_render_data->directional_light_count > 0 && p_render_data->directional_light_soft_shadows;
		const uint64_t generation = eligible ? SlimeSunShadows::get_generation(rb->get_render_target()) : 0;
		rb_data->prepare_sun_masks(generation, rb->get_internal_size());
		base_specialization.use_sun_history = rb_data->sun_frame == RSG::rasterizer->get_frame_number();
	}""")
    update = "p_render_data->scene_data->update_ubo("
    insert(cpp, update, """
	scene_state.ubo.sun_shadow_phase = 0;
	if (rd.is_valid() && rd->has_custom_data(RB_SCOPE_FORWARD_CLUSTERED)) {
		Ref<RenderBufferDataForwardClustered> sun = rd->get_custom_data(RB_SCOPE_FORWARD_CLUSTERED);
		if (sun.is_valid() && sun->sun_size == p_screen_size && sun->sun_frame == RSG::rasterizer->get_frame_number()) {
			scene_state.ubo.sun_shadow_phase = 1 + (sun->sun_frame % 256);
		}
	}
	// Upload previous camera matrices without scheduling a motion-vector pass.
	const bool previous_motion = p_render_data->scene_data->calculate_motion_vectors;
	p_render_data->scene_data->calculate_motion_vectors |= scene_state.ubo.sun_shadow_phase != 0;""")
    insert(cpp, update, "\tp_render_data->scene_data->calculate_motion_vectors = previous_motion;", after=True)
    insert(cpp, "return UniformSetCacheRD::get_singleton()->get_cache_vec(scene_shader.default_shader_rd, RENDER_PASS_UNIFORM_SET, uniforms);", """
	const uint64_t frame_sun = RSG::rasterizer->get_frame_number();
	const bool active_sun = rb_data.is_valid() && rb_data->sun_frame == frame_sun;
	for (int idx = 0; idx < 2; idx++) {
		RD::Uniform mask;
		mask.uniform_type = RD::UNIFORM_TYPE_STORAGE_BUFFER;
		mask.binding = 37 + idx;
		mask.append_id(active_sun ? rb_data->sun_masks[(frame_sun & 1) ^ (1 - idx)] : scene_shader.default_vec4_xform_buffer);
		uniforms.push_back(mask);
	}""")
    insert(inc, "vec4 normal_roughness_compatibility(vec4 p_normal_roughness) {", """#ifndef MODE_RENDER_SDF
layout(set=1, binding=37, std430) readonly buffer SunPrior { uint values[]; } sun_prior;
layout(set=1, binding=38, std430) buffer SunNext { uint values[]; } sun_next;
#endif""")
    insert(frag, '#include "../scene_forward_lights_inc.glsl"', snippet("pcss.glsl.inc"), after=True)
    # Only the primary light has a history buffer to resolve a rotating kernel.
    insert(frag, "if (sc_use_directional_soft_shadows() && directional_lights.data[i].softshadow_angle > 0)",
           "\t" * 6 + "uint sun_phase = i == 0u ? implementation_data.sun_shadow_phase : 0u;", after=True)
    insert(frag, "} else { //no soft shadows", snippet("visibility.glsl.inc", 6))
    light = "directional_lights.data[i]."
    for index, component in enumerate("xyzw", 1):
        uv = f"{light}uv_scale{index}"
        lhs = "shadow" if index == 1 else "float s"
        prefix = f"vec2 tex_scale = {uv} * test_radius;\n" + "\t" * 7 + lhs + " = "
        args = f"directional_shadow_atlas, pssm_coord.xyz, tex_scale * {light}soft_shadow_scale"
        swap(frag, prefix + f"sample_directional_soft_shadow({args}, scene_data.taa_frame_count);",
             prefix + f"sample_sun_shadow({args}, {uv}, {light}shadow_z_range.{component}, "
             f"{light}softshadow_angle, {light}soft_shadow_scale, sun_phase);")
    sources.update({path: text.encode() for path, text in files.items()})
