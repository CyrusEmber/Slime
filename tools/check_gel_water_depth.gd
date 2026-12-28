extends SceneTree

const GelSkin := preload("res://scripts/slime_forms/gel_skin.gd")
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	failed = failed or not ok


func _run() -> void:
	if not RenderingServer.get_rendering_device():
		quit(1)
		return
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	root.size = Vector2i(1280, 720)
	var island := entry.get_node("Islet")
	var state: Node = island.course.player_state
	var camera: Camera3D = island.course.camera
	for layer in entry.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	for i in 55:
		await RenderingServer.frame_post_draw
	camera.set_process(false)
	camera.set_physics_process(false)
	# Sample the depth published to Crest, including an off-centre ray
	# to catch flipped or incorrectly scaled update rectangles.
	var probe := MeshInstance3D.new()
	probe.mesh = QuadMesh.new()
	probe.extra_cull_margin = 10.0
	var material := ShaderMaterial.new()
	material.render_priority = 127
	material.shader = Shader.new()
	material.shader.code = """
shader_type spatial;
render_mode unshaded, fog_disabled, depth_test_disabled, cull_disabled;
uniform sampler2D depths : hint_depth_texture, filter_nearest;
uniform vec2 sample_uv;
void vertex() { POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0); }
void fragment() {
	vec4 p = INV_PROJECTION_MATRIX * vec4(sample_uv * 2.0 - 1.0, texture(depths, sample_uv).r, 1.0);
	float distance_to_skin = -p.z / p.w;
	ALBEDO = vec3(float(distance_to_skin > 1.0 && distance_to_skin < 2.3));
	ALPHA = 1.0;
}
"""
	probe.material_override = material
	camera.add_child(probe)
	probe.position.z = -1.0
	state.water_learned = true
	for mode in ["off", "on", "offset"]:
		var enabled: bool = mode != "off"
		island.set_slime_ssr(enabled)
		state.spawn("water", Vector3(22, -2.8, -24))
		for i in 10:
			var center: Vector3 = state.body.body_center()
			var aim := center + Vector3(1.2, 0.8, 0.0) if mode == "offset" else center
			camera.look_at_from_position(center + Vector3.BACK * 2.3, aim)
			material.set_shader_parameter("sample_uv", camera.unproject_position(center) / root.get_visible_rect().size)
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var surface: ShaderMaterial = state.body.body_surface_material()
		_check("submerged_shader_" + mode, surface.shader == (GelSkin.REFLECTIVE if enabled else GelSkin.BODY)
				and surface.get_shader_parameter("slime_ssr_enabled") == float(enabled))
		_check("depth_ssr_" + mode, image.get_pixelv(image.get_size() / 2).r > 0.5)
		state.body.get_node("GelSkin").hide()
		await RenderingServer.frame_post_draw
		image = root.get_texture().get_image()
		_check("clear_ray_" + mode, image.get_pixelv(image.get_size() / 2).r < 0.5)
	state.spawn("water", Vector3(22, 3, -24))
	var skin: ShaderMaterial = state.body.body_surface_material()
	for height in [-1.5, 3.0]:
		camera.global_position.y = height
		for i in 4:
			await RenderingServer.frame_post_draw
		_check("camera_%s" % height, skin.shader == GelSkin.REFLECTIVE)
	island.set_slime_ssr(false)
	probe.queue_free()
	for i in 4:
		await RenderingServer.frame_post_draw
	quit(int(failed))
