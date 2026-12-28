extends "res://tools/profile_material_shadows.gd"
## Leave out one family at a time on the paused forest frame. No timing
## samples from a muted family are used for visual acceptance.
var _casters := {"leaves": {}, "bark": {}, "grass": {}}


func _compare(_include_route := true) -> void:
	paused = true
	var scale := Engine.time_scale
	Engine.time_scale = 0
	var sun: DirectionalLight3D = island._weather_rig._sun
	var mode := sun.directional_shadow_mode
	var reach := sun.directional_shadow_max_distance
	var split := sun.directional_shadow_split_1
	var seen := {}
	for node: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		var mat := node.material_override as ShaderMaterial
		if not mat or not mat.shader or not node.cast_shadow or not node.is_visible_in_tree():
			continue
		if not (node.global_transform * node.get_aabb()).grow(64).has_point(root.get_camera_3d().global_position):
			continue
		var family := ""
		if mat.shader.resource_path.ends_with("beach_bark.gdshader"):
			family = "bark"
		elif node.name == &"BladeShadows":
			family = "grass"
		elif _materials.has(mat):
			family = "leaves" if "TREE_FOLIAGE" in mat.shader.code else "grass"
			if not seen.has(mat):
				print("SUN family ", family, " ", mat.shader.resource_path)
				seen[mat] = true
		if not family.is_empty():
			_casters[family][node] = node.cast_shadow
	sun.directional_shadow_max_distance = 30.0
	for four in [false, true]:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if four else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_split_1 = 0.1 if four else 0.27
		await _draw(32)
		for family in ["leaves", "bark", "grass"]:
			_check(not _casters[family].is_empty(), family)
			for mute in [false, true, true, false]:
				for node: GeometryInstance3D in _casters[family]:
					node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mute else _casters[family][node]
				await _draw(8)
				_intervals.clear()
				for i in 24:
					await _draw(1)
					RenderingServer.call_on_render_thread(_read_sun)
				await _draw(2)
				_intervals.sort()
				_check(not _intervals.is_empty(), "require --gpu-profile")
				var shadow := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
				var draws := RenderingServer.viewport_get_render_info(_viewport, shadow, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
				var tris := RenderingServer.viewport_get_render_info(_viewport, shadow, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
				print("SAMPLE ", 4 if four else 2, " ", family, " ", int(mute), " ", draws, " ", tris, " ", _intervals[_intervals.size() >> 1] if not _intervals.is_empty() else -1)
	sun.directional_shadow_mode = mode
	sun.directional_shadow_max_distance = reach
	sun.directional_shadow_split_1 = split
	Engine.time_scale = scale
	paused = false
