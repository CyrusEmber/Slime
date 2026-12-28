extends SceneTree

## Compare both sampled buffers and the transparent result across processes.
## The fixture uses a stationary, time-independent material so depth edges and
## individual mip levels are deterministic. It never changes project settings.
const BASE := """
shader_type spatial;
render_mode unshaded, cull_disabled;
void fragment() {
	ALBEDO = vec3(UV, mix(0.05, 1.25, step(0.5, fract(UV.x * 43.0))));
}
"""
const READ := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D scene : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D z : hint_depth_texture, filter_nearest;
void fragment() {
	vec2 p = SCREEN_UV * 0.91 + vec2(0.05);
	ALBEDO = vec3(textureLod(scene, p, UV.x * 5.0).rg, textureLod(z, p, 0.0).r * 21.0);
	ALPHA = 0.78;
}
"""


class Probe extends CompositorEffect:
	const DATA := """#version 450
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0) uniform sampler2D source_image;
layout(set=0,binding=1,std430) writeonly buffer Contents { uvec2 stored[]; };
layout(push_constant,std430) uniform View { uvec4 depth; } params;
void main() {
	ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
	ivec2 size = textureSize(source_image, 0);
	if (any(greaterThanEqual(pixel, size))) { return; }
	vec4 c = texelFetch(source_image, pixel, 0);
	stored[pixel.y * size.x + pixel.x] = params.depth.x > 0u ? uvec2(floatBitsToUint(c.r), 0u)
			: uvec2(packHalf2x16(c.rg), packHalf2x16(c.ba));
}
"""
	var requested := false
	var result := {}

	func _init() -> void:
		effect_callback_type = EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT

	func _render_callback(_type: int, data: RenderData) -> void:
		if not requested:
			return
		requested = false
		var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
		var rd := RenderingServer.get_rendering_device()
		# The backbuffers have sampling usage but intentionally disallow
		# transfer reads. Read exact RGBA16F / R32F samples via a test SSBO.
		var code := RDShaderSource.new()
		code.source_compute = DATA
		var spirv := rd.shader_compile_spirv_from_source(code)
		if not spirv.compile_error_compute.is_empty():
			push_error(spirv.compile_error_compute)
			return
		var shader := rd.shader_create_from_spirv(spirv)
		var pipeline := rd.compute_pipeline_create(shader)
		var filter := rd.sampler_create(RDSamplerState.new())
		var storage := rd.storage_buffer_create(buffers.get_internal_size().x * buffers.get_internal_size().y * 8)
		var target := RDUniform.new()
		target.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		target.binding = 1
		target.add_id(storage)
		var digests := {}
		for layer: StringName in [&"blur_0", &"back_depth"]:
			if not buffers.has_texture(&"render_buffers", layer):
				continue
			var levels := buffers.get_texture_format(&"render_buffers", layer).mipmaps
			for i in levels:
				var texture := buffers.get_texture_slice(&"render_buffers", layer, 0, i, 1, 1)
				var size := buffers.get_texture_slice_size(&"render_buffers", layer, i)
				var source := RDUniform.new()
				source.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
				source.add_id(filter)
				source.add_id(texture)
				var bindings := rd.uniform_set_create([source, target], shader, 0)
				var list := rd.compute_list_begin()
				rd.compute_list_bind_compute_pipeline(list, pipeline)
				rd.compute_list_bind_uniform_set(list, bindings, 0)
				var params := PackedInt32Array([int(layer == &"back_depth"), 0, 0, 0])
				rd.compute_list_set_push_constant(list, params.to_byte_array(), 16)
				rd.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
				rd.compute_list_end()
				var raw := rd.buffer_get_data(storage, 0, 8 * size.x * size.y)
				rd.free_rid(bindings)
				if raw.size() == 8 * size.x * size.y:
					var check := HashingContext.new()
					check.start(HashingContext.HASH_SHA256)
					check.update(raw)
					digests[str(layer) + str(i)] = check.finish().hex_encode()
		for rid in [storage, filter, pipeline, shader]:
			rd.free_rid(rid)
		result = digests


func _initialize() -> void:
	_run.call_deferred()


func _surface(mesh: Mesh, source: String, at: Vector3) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = source
	piece.material_override = material
	piece.position = at
	root.add_child(piece)
	return piece


func _run() -> void:
	if root.size != Vector2i(3840, 2160) or not RenderingServer.get_rendering_device():
		push_error("Requires a 4K renderer")
		quit(1)
		return
	var camera := Camera3D.new()
	root.add_child(camera)
	var probe := Probe.new()
	var effects := Compositor.new()
	effects.compositor_effects = [probe]
	camera.compositor = effects
	var box := _surface(BoxMesh.new(), BASE, Vector3(0.124, -0.21, -2.75))
	box.rotation = Vector3(0.7, 0.55, 0.23)
	var glass := _surface(QuadMesh.new(), READ, Vector3(0.0, 0.0, -1.0))
	glass.scale = Vector3(2.0, 1.2, 1.0)
	var ok := true
	for pair in [[Viewport.MSAA_4X, 0], [Viewport.MSAA_4X, 1], [Viewport.MSAA_4X, 2],
			[Viewport.MSAA_4X, 3], [Viewport.MSAA_2X, 0], [Viewport.MSAA_DISABLED, 0]]:
		root.msaa_3d = pair[0]
		probe.access_resolved_color = bool(pair[1] & 1)
		probe.access_resolved_depth = bool(pair[1] & 2)
		for i in 8:
			await RenderingServer.frame_post_draw
		probe.result = {}
		probe.requested = true
		for i in 5:
			await RenderingServer.frame_post_draw
			if not probe.result.is_empty():
				break
		var sample := probe.result
		var image := root.get_texture().get_image()
		ok = ok and sample.has("back_depth0") and sample.has("blur_00") and sample.has("blur_08") \
				and sample.size() >= 12 and image.get_size() == root.size \
				and image.get_pixel(1920, 1080) != image.get_pixel(0, 0)
		print("MSAA_TEST ", JSON.stringify([pair, hash(image.get_data()), sample]))
	camera.compositor = null
	for i in 3:
		await RenderingServer.frame_post_draw
	print("PASS_screen_resolve=", ok)
	quit(0 if ok else 1)
