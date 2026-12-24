"""Build a disposable Godot 4.7.2 Forward+ sun trial from a prepared player tree."""
from pathlib import Path
import os
import subprocess
import sys
import textwrap

HERE = Path(__file__).resolve().parent
ENGINE = HERE.parent
sys.path.insert(0, str(ENGINE))
from sun_shadows.patch import apply_sun
WORK = Path(sys.argv[1]).resolve() / "engine" if __name__ == "__main__" else ENGINE
SRC = WORK / ".build/godot-4.7.2-stable"
RD = SRC / "servers/rendering/renderer_rd"
FC = RD / "forward_clustered"
SH = RD / "shaders"
GL = SH / "forward_clustered"
EXE = "godot.windows.editor.x86_64.player.mono.console.exe"


def once(s, key, new):
    if s.count(key) != 1:
        raise ValueError(f"Expected a single pinned anchor: {key}")
    return s.replace(key, new)


def snippet(name, tabs=0):
    return textwrap.indent((HERE / name).read_text(encoding="utf8"), "\t" * tabs)


def world_radius(edit, edges=False, history_check=False):
    lights = SH / "scene_forward_lights_inc.glsl"
    frag = GL / "scene_forward_clustered.glsl"
    source = lights.read_text(encoding="utf8")
    start = source.index("half sample_directional_soft_shadow(")
    original = source[start:source.index("\n}", start) + 2]
    params = "vec2 atlas_per_unit, float split_depth, float tan_diameter, float blur"
    func = once(original, "float taa_frame_count) {", "float taa_frame_count, " + params + """) {
	float mode = scene_data_block.data.directional_penumbra_shadow_kernel[0].z;""")
    begin = func.index("\t\tfloat penumbra =")
    end = func.index("\n", func.index("tex_scale *= penumbra;"))
    func = func[:begin] + snippet("world_radius.glsl.inc", 2) + func[end:]
    dense = func.replace("sample_directional_soft_shadow(", "sun_world_dense(")
    dense = dense.replace("sc_directional_penumbra_shadow_samples()", "128u")
    dense = dense.replace("scene_data_block.data.directional_penumbra_shadow_kernel[i].xy",
                          "(vec2(cos(float(i)*2.4),sin(float(i)*2.4))*sqrt((float(i)+0.5)/128.0))")
    dense = dense.replace("SPEC_CONSTANT_LOOP_ANNOTATION", "")
    func = once(func, "//find blocker", """if (mode < 0.0) {
		return sun_world_dense(shadow, pssm_coord, tex_scale, taa_frame_count,
				atlas_per_unit, split_depth, tan_diameter, blur);
	}""")
    if edges:
        func = once(func, "float mode = scene_data_block.data.directional_penumbra_shadow_kernel[0].z;", """float mode = 1.0;
	int variant = int(scene_data_block.data.directional_penumbra_shadow_kernel[0].z) % 10;
	bool adaptive = (variant == 1 || variant == 2) && sc_directional_penumbra_shadow_samples() == 8u;
	if (variant == 2 || variant == 3) {
		taa_frame_count = scene_data_block.data.directional_penumbra_shadow_kernel[0].w;
	}""")
        if history_check:
            func = once(func, "variant == 1 || variant == 2", "variant >= 1 && variant <= 3")
        a = func.index("\tSPEC_CONSTANT_LOOP_ANNOTATION")
        b = func.index("\n\tif (blocker_count", a)
        func = (func[:a] + snippet("edge_search.glsl.inc", 1).rstrip() + " else {\n"
                + textwrap.indent(func[a:b], "\t") + "\t}\n" + func[b:])
        key = "return half(s / float(sc_directional_penumbra_shadow_samples()));"
        func = once(func, key, snippet("edge_filter.glsl.inc", 2).lstrip() + "\n\t\t" + key)
    edit(lights, original, dense + "\n\n" + func)
    for index, component in enumerate("xyzw", 1):
        light = "directional_lights.data[i]."
        uv = light + "uv_scale" + str(index)
        key = f"vec2 tex_scale = {uv} * test_radius;"
        line = next(line for line in frag.read_text(encoding="utf8").splitlines()
                    if key in line)
        prefix = line[:line.index("vec2")]
        call = ("sample_directional_soft_shadow(directional_shadow_atlas, pssm_coord.xyz, "
                "tex_scale * directional_lights.data[i].soft_shadow_scale, scene_data.taa_frame_count")
        assignment = "shadow" if index == 1 else "float s"
        anchor = f"{key}\n{prefix}{assignment} = {call}"
        edit(frag, anchor, anchor + f", {uv}, {light}shadow_z_range.{component}, "
             f"{light}softshadow_angle, {light}soft_shadow_scale")


def ray_reference(edit, edges=False, motion=False):
    header = FC / "render_forward_clustered.h"
    cpp = FC / "render_forward_clustered.cpp"
    key = "ClusterBuilderRD *cluster_builder = nullptr;"
    state = "int motion_index = -1;" if motion else "bool ray_saved = false;"
    edit(header, key, key + "\n\t\tRID ray_data;\n\t\t" + state)
    key = '#include "servers/rendering/renderer_rd/storage_rd/texture_storage.h"'
    edit(cpp, key, key + ('\n#include "core/io/file_access.h"' if edges else '\n#include "core/os/os.h"\n#include "core/io/file_access.h"'))
    key = "void RenderForwardClustered::RenderBufferDataForwardClustered::free_data() {"
    edit(cpp, key, key + """
	if (ray_data.is_valid()) {
		RD::get_singleton()->free_rid(ray_data);
		ray_data = RID();
	}
	""" + ("motion_index = -1;" if motion else "ray_saved = false;"))
    key = "return UniformSetCacheRD::get_singleton()->get_cache_vec(scene_shader.default_shader_rd, RENDER_PASS_UNIFORM_SET, uniforms);"
    if motion:
        edit(cpp, key, snippet("motion_pass.inc", 1) + "\n\t" + key)
        key = "vec4 normal_roughness_compatibility(vec4 p_normal_roughness) {"
        edit(GL / "scene_forward_clustered_inc.glsl", key, """#ifndef MODE_RENDER_SDF
layout(set=1, binding=39, std430) buffer TrialMotion { uint values[]; } motion_samples;
#endif
""" + key)
        return
    binding = snippet("ray_pass.inc", 1)
    if edges:
        binding = once(binding, "ray_uniform.binding = 37;", "ray_uniform.binding = 39;")
    edit(cpp, key, binding + "\n\t" + key)
    key = "vec4 normal_roughness_compatibility(vec4 p_normal_roughness) {"
    ray_shader = snippet("ray.glsl.inc")
    if edges:
        ray_shader = ray_shader.split("// Transform")[0].replace("binding=37", "binding=39") + "#endif\n"
    edit(GL / "scene_forward_clustered_inc.glsl", key, ray_shader + "\n" + key)
    key = "#undef BIAS_FUNC"
    edit(GL / "scene_forward_clustered.glsl", key, snippet("edge_record.glsl.inc" if edges else "ray_apply.glsl.inc", 5) + "\n" + key)


def overlays(folder, world=False, rays=False, edges=False, history_check=False, motion=False):
    if motion:
        edges = history_check = True
    # Start from upstream even when the prepared player already ships adaptive B.
    original = {}
    apply_sun(SRC, original, reverse=True)
    changes = {path: code.decode() for path, code in original.items()}

    def edit(path, key, replacement):
        source = changes.get(path) or path.read_text(encoding="utf8")
        changes[path] = once(source, key, replacement)

    sc = SRC / "platform/windows/SCsub"
    source = sc.read_text(encoding="utf8")
    key = 'add_program("#bin/godot"'
    if source.count(key) != 2:
        raise ValueError("Unexpected Windows linker targets")
    changes[sc] = source.replace(key, f'add_program("{folder.as_posix()}/godot"')

    ubo = RD / "storage_rd/render_scene_data_rd.cpp"
    include = '#include "servers/rendering/renderer_rd/storage_rd/texture_storage.h"'
    extra = include + '\n#include "core/os/os.h"\n#include "servers/rendering/renderer_compositor.h"'
    edit(ubo, include, extra)
    key = "ubo.camera_visible_layers = camera_visible_layers;"
    edit(ubo, key, key + """
	const int trial = OS::get_singleton()->get_environment("SLIME_SUN_TRIAL").to_int();
	// Unused zw of the first disk sample; xy remain the pinned kernel.
	ubo.directional_penumbra_shadow_kernel[2] = float(trial);
	ubo.directional_penumbra_shadow_kernel[3] = float(RSG::rasterizer->get_frame_number() % 256);
	static int last_trial = -1;
	if (last_trial != trial) {
		print_line("SUN_MODE ", trial, " taps ", render_scene_render->directional_penumbra_shadow_samples_get());
		last_trial = trial;
	}""")
    if motion:
        key = 'const int trial = OS::get_singleton()->get_environment("SLIME_SUN_TRIAL").to_int();'
        edit(ubo, key, 'const int trial = (camera_visible_layers & (1u << 27)) ? 2 : 1;')
        edit(ubo, "if (last_trial != trial) {", "if ((camera_visible_layers & (1u << 26)) && last_trial != trial) {")
    if world or rays:
        world_radius(edit)
        if rays:
            ray_reference(edit)
        return changes

    header = FC / "render_forward_clustered.h"
    key = "ClusterBuilderRD *cluster_builder = nullptr;"
    edit(header, key, key + """
		RID sun_masks[2];
		uint64_t sun_frame = UINT64_MAX;
		int sun_mode = -1;""")
    cpp = FC / "render_forward_clustered.cpp"
    edit(cpp, include, extra)
    key = "void RenderForwardClustered::RenderBufferDataForwardClustered::free_data() {"
    edit(cpp, key, key + """
	for (RID &mask : sun_masks) {
		if (mask.is_valid()) {
			RD::get_singleton()->free_rid(mask);
			mask = RID();
		}
	}
	sun_mode = -1;""")
    key = "return UniformSetCacheRD::get_singleton()->get_cache_vec(scene_shader.default_shader_rd, RENDER_PASS_UNIFORM_SET, uniforms);"
    history = snippet("history_bindings.inc", 1)
    if edges:
        history = once(history, "if (mode >= 2 &&", "if ((mode % 10 == 2 || mode % 10 == 3) &&")
    edit(cpp, key, history + "\n\t" + key)
    condition = "(trial % 10 == 2 || trial % 10 == 3)" if edges else "trial >= 2"
    edit(ubo, "if (calculate_motion_vectors) {", "if (calculate_motion_vectors || " + condition + ") {")

    inc = GL / "scene_forward_clustered_inc.glsl"
    key = "vec4 normal_roughness_compatibility(vec4 p_normal_roughness) {"
    edit(inc, key, """#ifndef MODE_RENDER_SDF
layout(set=1, binding=37, std430) readonly buffer SunPrior { uint values[]; } sun_prior;
layout(set=1, binding=38, std430) buffer SunNext { uint values[]; } sun_next;
#endif

""" + key)
    frag = GL / "scene_forward_clustered.glsl"
    key = "} else { //no soft shadows"
    visibility = snippet("visibility.glsl.inc", 6)
    if edges:
        visibility = once(visibility, "scene_data_block.data.directional_penumbra_shadow_kernel[0].z >= 2.0",
                          "mod(scene_data_block.data.directional_penumbra_shadow_kernel[0].z,10.0) >= 2.0")
    if history_check:
        visibility = "#define TRIAL_HISTORY_CHECK\n" + visibility + "\n#undef TRIAL_HISTORY_CHECK"
    if motion:
        visibility = once(visibility, "float current_s = shadow;", "float current_s = shadow;\n\t\t motion_current = shadow;")
        visibility = "float motion_current = shadow;\n" + visibility + "\n" + snippet("motion_record.glsl.inc", 6)
    edit(frag, key, "\n" + visibility + "\n\t\t\t\t\t" + key)
    if edges:
        world_radius(edit, edges=True, history_check=history_check)
        ray_reference(edit, edges=True, motion=motion)
        return changes
    lights = SH / "scene_forward_lights_inc.glsl"
    s = lights.read_text(encoding="utf8")
    start = s.index("half sample_directional_soft_shadow(")
    end = s.index("\n}", start)
    func = s[start:end]
    func = once(func, "//find blocker", """vec2 trial = scene_data_block.data.directional_penumbra_shadow_kernel[0].zw;
	bool improved = trial.x == 1.0 || trial.x == 3.0;
	if (trial.x >= 2.0) {
		taa_frame_count = trial.y;
	}""")
    a = func.index("vec2 suv")
    b = func.index("\n\t}", a)
    func = func[:a] + "\n" + snippet("search.glsl.inc", 2) + func[b:]
    key = "tex_scale *= penumbra;"
    func = once(func, key, """if (improved) {
			penumbra = clamp((blocker_average - pssm_coord.z) / max(1.0 - pssm_coord.z, 0.00001),0.0,1.0);
		}
		tex_scale *= penumbra;""")
    # Diagnostic only. Match Godot's golden angle and preserve the original
    # search radius, bias and filter equation. No quality setting changes.
    dense = s[start:end].replace("sample_directional_soft_shadow(", "sun_dense_reference(")
    dense = dense.replace("sc_directional_penumbra_shadow_samples()", "128u")
    dense = dense.replace("scene_data_block.data.directional_penumbra_shadow_kernel[i].xy",
                          "(vec2(cos(float(i)*2.4),sin(float(i)*2.4))*sqrt((float(i)+0.5)/128.0))")
    dense = dense.replace("SPEC_CONSTANT_LOOP_ANNOTATION", "")
    func = once(func, "bool improved =", """if (trial.x < 0.0) {
		return sun_dense_reference(shadow, pssm_coord, tex_scale, taa_frame_count);
	}
	bool improved =""")
    changes[lights] = s[:start] + dense + "\n}\n\n" + func + s[end:]
    return changes


def build(folder):
    if folder.parent != ENGINE.parent / "temp" or not folder.is_dir() or SRC.is_relative_to(ENGINE):
        raise ValueError("Use tools/with-temp.ps1")
    changes = overlays(folder, "--world" in sys.argv, "--rays" in sys.argv, "--edges" in sys.argv,
                       "--history-check" in sys.argv, "--motion" in sys.argv)
    args = [sys.executable, "-B", "-m", "SCons", "platform=windows", "target=editor",
            "module_mono_enabled=yes", f"custom_modules={WORK / 'modules'}",
            "optimize=speed_trace", "extra_suffix=player", "d3d12=no", "accesskit=no",
            "angle=no", "debug_symbols=no", "dev_build=no", "disable_3d=no", "-j12"]
    env = dict(os.environ, PYTHONPATH=str(ENGINE / ".build/scons410"))

    def run(*targets):
        subprocess.run(args + list(targets), cwd=SRC, env=env, check=True)

    for path, code in changes.items():
        path.write_bytes(code.encode())
    run((folder / EXE).as_posix())


if __name__ == "__main__":
    build(Path(sys.argv[1]).resolve())
