extends "res://tools/profile_sun_cascades.gd"
## Same native 4K protocol as profile_sun_cascades. Append one of
## --foliage, --rock, --structure or --surface after --real.
## Add --cards to --foliage for a comparison with the original mixed material.
const ENV := "res://assets/shaders/environment/"
var _card_batches := {}


func _traverse() -> bool:
	var args := OS.get_cmdline_user_args()
	var cases := ["foliage", "rock", "structure", "surface"].filter(func(key): return "--" + key in args)
	_check(cases.size() == 1, "select exactly one material family")
	_check(root.size == Vector2i(3840, 2160) and root.msaa_3d == Viewport.MSAA_4X
			and root.scaling_3d_scale == 1.0 and Engine.physics_ticks_per_second == 60, "native settings")
	if not passed:
		return false
	_mark("spawn")
	island.weather.set_review_hour(14.0)
	await _draw(48)
	var view := Camera3D.new()
	view.fov = island.camera.fov
	root.add_child(view)
	view.make_current()
	var family: String = cases.front()
	var focus := _forest_center
	var offset := Vector3(5, 1, 12)
	if family in ["rock", "surface"]:
		focus = _largest_crag()
		offset = Vector3(3, 5, 6) if family == "surface" else Vector3(3, 3, 5)
	elif family == "structure":
		focus = _dense_structure()
		offset = Vector3(6, 4, 10)
	view.look_at_from_position(focus + offset, focus, Vector3.UP)
	_mark(family)
	await _draw(75)
	_collect(family)
	_check(not _materials.is_empty(), "material has casters")
	if passed and family == "surface":
		await _surface_samples()
	elif passed:
		await _compare(false)
	view.free()
	island.camera.make_current()
	return passed


func _surface_samples() -> void:
	# Only change the terrain history. Verify the fixture actually shows
	# the effect before accepting a byte match between the two programs.
	var mask := root.canvas_cull_mask
	var scale := Engine.time_scale
	paused = true
	Engine.time_scale = 0
	root.canvas_cull_mask = 0
	var ground: ShaderMaterial = island._material_library.get_material("valley_ground")
	_check(_materials.has(ground), "visible terrain material")
	var previous = ground.get_shader_parameter("weather_history")
	var water = ground.get_shader_parameter("surface_water")
	var strength: float = ground.get_shader_parameter("film_strength")
	var dry: Image
	var damp: Image
	for state in ["dry", "damp", "film", "snow"]:
		var history := Vector3.ZERO
		if state == "snow":
			history = Vector3.UP
		elif state != "dry":
			history = Vector3(1, 0, 1)
		ground.set_shader_parameter("weather_history", history)
		ground.set_shader_parameter("surface_water", history.x)
		ground.set_shader_parameter("film_strength", 0.0 if state == "damp" else strength)
		await _images()
		var shot := root.get_texture().get_image()
		if state == "dry":
			dry = shot
		else:
			var control := damp if state == "film" else dry
			var delta: float = shot.compute_image_metrics(control, false).mean
			print("EXACT surface ", state, " mean change=", delta)
			_check(delta > 0.0, "visible " + state)
			if state == "damp":
				damp = shot
	ground.set_shader_parameter("weather_history", previous)
	ground.set_shader_parameter("surface_water", water)
	ground.set_shader_parameter("film_strength", strength)
	root.canvas_cull_mask = mask
	Engine.time_scale = scale
	paused = false


func _largest_crag() -> Vector3:
	var focus := Vector3.ZERO
	var biggest := 0.0
	for batch: MultiMeshInstance3D in root.find_children("Crag*", "MultiMeshInstance3D", true, false):
		var material := batch.material_override as ShaderMaterial
		if not material or material.shader.resource_path != ENV + "valley_cover.gdshader":
			continue
		var mm := batch.multimesh
		for i in mm.instance_count:
			var pose := batch.global_transform * mm.get_instance_transform(i)
			var size := pose.basis.get_scale().length()
			if size > biggest:
				biggest = size
				focus = pose * mm.mesh.get_aabb().get_center()
	_check(biggest > 0.0, "generated crag")
	return focus


func _dense_structure() -> Vector3:
	var focus := Vector3.ZERO
	var most := 0
	for batch: MultiMeshInstance3D in root.find_children("*", "MultiMeshInstance3D", true, false):
		if not batch.cast_shadow or not batch.is_visible_in_tree():
			continue
		var material := batch.material_override as ShaderMaterial
		if not material or not material.shader or material.shader.resource_path != ENV + "valley_structure.gdshader":
			continue
		var bounds := batch.global_transform * batch.get_aabb()
		if bounds.size.length() > 40.0 or bounds.size.y < 2.0:
			continue
		if batch.multimesh.instance_count > most:
			most = batch.multimesh.instance_count
			focus = bounds.get_center()
	_check(most > 0, "generated building")
	return focus


func _compare(include_route := true) -> void:
	await super(include_route)
	if not _card_batches.is_empty():
		_terrain(false)


func _terrain(enabled: bool) -> void:
	if _card_batches.is_empty():
		super(enabled)
		return
	var original: ShaderMaterial = island._material_library.get_material("beach_frond")
	for batch: MultiMeshInstance3D in _card_batches:
		batch.material_override = _card_batches[batch] if enabled else original


func _image_program(enabled: bool) -> void:
	if _card_batches.is_empty():
		super(enabled)
	else:
		_terrain(enabled)


func _pure_cards(mesh: Mesh) -> bool:
	if not mesh or mesh.get_surface_count() != 1:
		return false
	var arrays := mesh.surface_get_arrays(0)
	var data: Variant = arrays[Mesh.ARRAY_CUSTOM0]
	var uv: Variant = arrays[Mesh.ARRAY_TEX_UV2]
	if not data is PackedFloat32Array or not uv is PackedVector2Array or uv.is_empty() or data.size() != 4 * uv.size():
		return false
	for i in uv.size():
		if uv[i].x <= 3.5 or data[i * 4 + 3] <= 0.0:
			return false
	return true


func _collect_cards() -> void:
	var source: ShaderMaterial = island._material_library.get_material("beach_frond")
	var candidate := source.duplicate() as ShaderMaterial
	candidate.shader = preload("res://assets/shaders/environment/tree_cards.gdshader")
	for key in [&"pine_needles", &"willow_sprays", &"oak_sprays", &"weather_history", &"surface_water",
			&"shore_mirror_plane", &"rain_sheen", &"wind_response", &"snow_retention", &"pine_aspect"]:
		_check(candidate.get_shader_parameter(key) == source.get_shader_parameter(key), str(key))
	var meshes := {}
	for node: MultiMeshInstance3D in root.find_children("*", "MultiMeshInstance3D", true, false):
		if node.material_override != source or not node.multimesh or not node.cast_shadow:
			continue
		var mesh := node.multimesh.mesh
		if not meshes.has(mesh):
			meshes[mesh] = _pure_cards(mesh)
		if meshes[mesh]:
			_card_batches[node] = candidate
	print("SUN card batches ", _card_batches.size())
	if not _card_batches.is_empty():
		_materials[candidate] = [source.shader, candidate.shader, candidate.shader]


func _collect(family: String) -> void:
	if family == "foliage" and "--cards" in OS.get_cmdline_user_args():
		_collect_cards()
		return
	for node: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		var material := node.material_override as ShaderMaterial
		if not node.cast_shadow or not material or not material.shader or _materials.has(material):
			continue
		var code := material.shader.code
		if family in ["rock", "surface"]:
			var file := "valley_ground.gdshader" if family == "surface" else "valley_cover.gdshader"
			if material.shader.resource_path != ENV + file:
				continue
		else:
			var file := "beach_foliage" if family == "foliage" else "weather_solid"
			var path := ENV + file + ".gdshaderinc"
			var directive := '#include "' + path + '"'
			if directive not in code or (family == "structure" and "#define SHORE_STRUCTURE" not in code):
				continue
			code = code.replace(directive, FileAccess.get_file_as_string(path))
		var start := code.find("void fragment()")
		var guard := "if (!IN_SHADOW_PASS) {"
		if start < 0 or code.find(guard, start) < 0:
			continue
		# Keep all vertex logic and coverage decisions in both programs.
		var reference := Shader.new()
		reference.code = code.left(start) + code.substr(start).replace(guard, "if (true) {")
		_materials[material] = [reference, material.shader.duplicate(), material.shader]
