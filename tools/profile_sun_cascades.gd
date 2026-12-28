extends "res://tools/profile_activity_route.gd"
## Compare only the terrain shadow branch. Use --gpu-profile --fixed-fps 60
## at native 3840x2160 with -- --real. Readbacks are outside timing windows.
var _intervals := PackedFloat64Array()
var _last_stamp := -1
var _materials := {}


func _traverse() -> bool:
	for tile in root.find_children("Ground_*", "MeshInstance3D", true, false):
		var material := tile.material_override as ShaderMaterial
		if not material or _materials.has(material):
			continue
		var code := material.shader.code
		var guard := "if (!IN_SHADOW_PASS) {"
		if code.count(guard) != 1 or not code.strip_edges().ends_with("}"):
			continue
		var reference := Shader.new()
		reference.code = code.replace(guard, "").strip_edges().trim_suffix("}")
		_materials[material] = [reference, material.shader.duplicate(), material.shader]
	_check(not _materials.is_empty(), "terrain shader loaded")
	_check(root.size == Vector2i(3840, 2160) and root.msaa_3d == Viewport.MSAA_4X
			and root.scaling_3d_scale == 1.0 and Engine.physics_ticks_per_second == 60, "native shore settings")
	if not passed:
		return false
	_mark("spawn")
	await _draw(48)
	_mark("bank")
	if not await _walk(Vector2(-3.8, 4)):
		return false
	await _draw(90)
	await _compare()
	_mark("dry")
	if not await _walk(Vector2(0, 5)):
		return false
	await _draw(24)
	await _compare()
	return passed


func _terrain(enabled: bool) -> void:
	for material: ShaderMaterial in _materials:
		material.shader = _materials[material][int(enabled)]


func _compare(include_route := true) -> void:
	paused = true
	var scale := Engine.time_scale
	var mask := root.canvas_cull_mask
	Engine.time_scale = 0
	root.canvas_cull_mask = 0
	var rig: Node = island._weather_rig
	var sun: DirectionalLight3D = rig._sun
	var mode := sun.directional_shadow_mode
	var split := sun.directional_shadow_split_1
	var reach := sun.directional_shadow_max_distance
	for preset in ["route", "balanced", "four"]:
		if preset == "route" and not include_route:
			continue
		if preset == "balanced":
			sun.directional_shadow_max_distance = 30.0
			sun.directional_shadow_split_1 = 8.1 / 30.0
		elif preset == "four":
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_split_1 = 0.1
		_terrain(false)
		await _draw(36)
		_terrain(true)
		await _draw(36)
		print("SUN ", _segment, " mode=", sun.directional_shadow_mode, " split=", sun.directional_shadow_split_1,
				" reach=", sun.directional_shadow_max_distance)
		var original_calls := -1
		var original_tris := -1
		for enabled in [false, true, true, false]:
			_terrain(enabled)
			await _draw(10)
			_intervals.clear()
			var gpu := PackedFloat64Array()
			for i in 32:
				await _draw(1)
				RenderingServer.call_on_render_thread(_read_sun)
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(_viewport))
			await _draw(2)
			_intervals.sort()
			gpu.sort()
			var shadow := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
			var calls := RenderingServer.viewport_get_render_info(_viewport, shadow, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			var tris := RenderingServer.viewport_get_render_info(_viewport, shadow, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
			if original_calls < 0:
				original_calls = calls
				original_tris = tris
			_check(calls == original_calls and tris == original_tris, "unchanged caster workload")
			if _segment != "dry":
				_check(not _intervals.is_empty(), "missing shadow timestamps, use --gpu-profile")
			var cost := _intervals[_intervals.size() >> 1] if not _intervals.is_empty() else -1.0
			print("SAMPLE ", int(enabled), " ", calls, " ", tris, " ", gpu[16], " ", gpu[30],
					" shadows=", cost, " n=", _intervals.size())
		await _images()
	sun.directional_shadow_mode = mode
	sun.directional_shadow_max_distance = reach
	sun.directional_shadow_split_1 = split
	for material: ShaderMaterial in _materials:
		material.shader = _materials[material][2]
	_check(sun.directional_shadow_mode == mode and is_equal_approx(sun.directional_shadow_split_1, split), "restore shadows")
	root.canvas_cull_mask = mask
	Engine.time_scale = scale
	paused = false


func _image_program(enabled: bool) -> void:
	# Changing the shader RID can reorder coplanar fragments even for
	# identical source. Compare both programs on the production RID.
	for material: ShaderMaterial in _materials:
		var shaders: Array = _materials[material]
		var original: Shader = shaders[2]
		original.code = shaders[int(enabled)].code
		material.shader = original


func _images() -> void:
	# The paused renderer can alternate between several original frames.
	await process_frame
	var baseline := []
	var candidate := []
	for enabled in [false, true, false]:
		_image_program(enabled)
		# Let pipeline compilation and temporal history settle after changing code.
		for step in 24:
			RenderingServer.force_draw(false, 0.0)
		for i in 6:
			RenderingServer.force_draw(false, 0.0)
			var pixels := root.get_texture().get_image().get_data()
			if enabled:
				candidate.append(pixels)
			elif not baseline.has(pixels):
				baseline.append(pixels)
	var exact := 0
	for pixels in candidate:
		if baseline.has(pixels):
			exact += 1
	print("EXACT ", exact, "/", candidate.size(), " baseline variants=", baseline.size())
	if exact != candidate.size():
		var ref := root.get_texture().get_image()
		var other := ref.duplicate() as Image
		for pixels in candidate:
			if not baseline.has(pixels):
				other.set_data(ref.get_width(), ref.get_height(), false, ref.get_format(), pixels)
				break
		print("EXACT metrics ", ref.compute_image_metrics(other, false))
	_check(exact == candidate.size(), "unchanged 4K shore pixels")
	_image_program(true)


func _read_sun() -> void:
	var rd := RenderingServer.get_rendering_device()
	var stamp := rd.get_captured_timestamps_frame()
	if stamp == _last_stamp:
		return
	_last_stamp = stamp
	var inside := false
	for i in rd.get_captured_timestamps_count() - 1:
		var key := rd.get_captured_timestamp_name(i)
		if key.begins_with("vp_"):
			inside = key == "vp_begin_" + str(_viewport.get_id())
		if inside and key == "Render Directional/SpotLight Shadows":
			var elapsed := rd.get_captured_timestamp_gpu_time(i + 1) - rd.get_captured_timestamp_gpu_time(i)
			_intervals.append.call_deferred(elapsed / 1e6)
			return
