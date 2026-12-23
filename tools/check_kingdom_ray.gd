extends SceneTree

## Exercise the real F3 control in an isolated settings file on a Vulkan GPU.
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	failed = failed or not ok


func _choose(button: OptionButton, index: int) -> void:
	button.select(index)
	button.item_selected.emit(index)


func _run() -> void:
	var temp := DirAccess.create_temp("kingdom-ray-settings")
	if not temp:
		quit(1)
		return
	root.size = Vector2i(1280, 720)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.weather_preset = "sunset"
	island.weather_seed_override = 421
	root.add_child(entry)
	island.weather.set_physics_process(false)
	island.set_weather("sunset")
	island.weather.set_review_hour(0.0)
	var city: Node3D = island.course.colony.kingdom
	var rt: RefCounted = city.ray_shadows
	var button := entry.find_child("RayShadows", true, false) as OptionButton
	if not button or not rt or button.disabled:
		push_error("Missing option or no Vulkan RT support")
		quit(1)
		return
	var row := button.get_parent()
	row.profile_path = temp.get_current_dir().path_join("graphics.cfg")
	_choose(button, 0)
	for i in 4:
		await RenderingServer.frame_post_draw
	var originals := {}
	for node in city.get_node("Surface").get_children():
		if node is MultiMeshInstance3D and node.material_override is ShaderMaterial:
			originals[node] = [node.material_override, node.layers]
		elif node is OmniLight3D:
			originals[node] = node.light_cull_mask
	_choose(button, 1)
	for frame in 360:
		await RenderingServer.frame_post_draw
		if rt.failed or rt.active:
			break
	if not rt.active:
		push_error("Ray shadows did not activate")
		quit(1)
		return
	var config := ConfigFile.new()
	_check("rt_saved", config.load(row.profile_path) == OK and config.get_value("graphics", "RayShadows") == 1)
	var atlas: Texture2DArray = rt._atlas
	_check("rt_layers", atlas.get_layers() == rt._fixtures.size() and atlas.get_layers() > 0)
	var blocked := 0
	var open := 0
	for i in atlas.get_layers():
		var reach: float = rt._fixtures[i].omni_range
		var depth := atlas.get_layer_data(i).get_data().to_float32_array()
		for j in range(0, depth.size(), 31):
			if depth[j] < reach - 0.05:
				blocked += 1
			elif is_equal_approx(depth[j], reach):
				open += 1
	_check("rt_visibility", blocked > 0 and open > 0)
	for lamp in rt._fixtures:
		if lamp.light_cull_mask & rt.RECEIVER:
			failed = true
	var receiver: MultiMeshInstance3D = rt._receivers.front()
	_check("rt_binding", receiver.layers == rt.RECEIVER
			and receiver.material_override.get_shader_parameter("lamp_depth") == atlas)
	_check("rt_paving_probe_layer", city.paving_batch.layers == (rt.RECEIVER | rt.PAVING))
	for lamp in rt._fixtures:
		_check("rt_no_duplicate_paving_lamp", (lamp.light_cull_mask & rt.PAVING) == 0)
	var night: PackedVector4Array = rt._last_radiance
	island.weather.set_review_hour(12.0)
	for i in 3:
		await RenderingServer.frame_post_draw
	_check("rt_noon", rt._last_radiance != night and rt._atlas == atlas)
	_choose(button, 0)
	for i in 3:
		await RenderingServer.frame_post_draw
	var restored: bool = not rt.active
	for node in originals:
		if node is OmniLight3D:
			restored = restored and node.light_cull_mask == originals[node]
		else:
			restored = restored and node.material_override == originals[node][0] and node.layers == originals[node][1]
	_check("rt_restore", restored)
	_choose(button, 1)
	for i in 3:
		await RenderingServer.frame_post_draw
	_check("rt_reuse", rt.active and rt._atlas == atlas)
	var camera: Camera3D = island.camera
	camera.set_process(false)
	camera.set_physics_process(false)
	camera.fov = 65.0
	camera.look_at_from_position(city.to_global(Vector3(0.16, 0.82, 8.16)),
			city.to_global(Vector3(-0.36, 0.4, -2.12)))
	var original_compositor := camera.compositor
	var rig: Node = island.get_node("WeatherRig")
	island.weather.set_review_hour(0.0)
	island.weather.inspect("wetness", 1.0)
	_choose(button, 3)
	for i in 16:
		await RenderingServer.frame_post_draw
	if not rig._reflections:
		push_error("No reflection pass on the gameplay camera")
		quit(1)
		return
	var effect: CompositorEffect = rig._reflections.effect
	_check("rt_both", rt.active and effect.dispatches > 0 and camera.compositor != original_compositor)
	var sea := island.get_node("Water/Sea")
	var effects := camera.compositor.compositor_effects
	_check("rt_single_passes", effects.count(rig._wet_player) == 1 and effects.count(sea._visibility) <= 1)
	# Read back only in this test. A valid dispatch alone cannot detect bad hit payloads.
	RenderingServer.call_on_render_thread(_sample_reflection.bind(effect))
	_choose(button, 2)
	for i in 6:
		await RenderingServer.frame_post_draw
	_check("rt_only_reflection", not rt.active and rig._reflections.effect == effect)
	_check("rt_reflection_saved", config.load(row.profile_path) == OK
			and config.get_value("graphics", "RayShadows") == 2)
	_choose(button, 0)
	for i in 5:
		await RenderingServer.frame_post_draw
	_check("rt_camera_restore", camera.compositor == original_compositor and rig._reflections == null)
	_check("rt_detached", not camera.compositor.compositor_effects.has(effect))
	_check("rt_radiance", _reflection_valid)
	quit(int(failed))


var _reflection_valid := false


func _sample_reflection(effect: CompositorEffect) -> void:
	var values: PackedFloat32Array = effect._rd.buffer_get_data(effect._output).to_float32_array()
	var energy := 0.0
	for i in range(0, values.size(), 4):
		energy += values[i] + values[i+1] + values[i+2]
	_reflection_valid = is_finite(energy) and energy > 0.0
