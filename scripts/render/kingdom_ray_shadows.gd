extends RefCounted

## Per-city adapter. Keep original resources alive so disabling RT is lossless.
const Visibility := preload("res://scripts/render/lamp_visibility.gd")
const RECEIVER := 1 << 18
const PAVING := 1 << 16
const MAX_LAMPS := 32
const SHADER := preload("res://assets/shaders/render/kingdom_ray.gdshader")

var active := false
var failed := false
var _job := -1
var _worker := Visibility.new()
var _atlas: Texture2DArray
var _fixtures: Array[OmniLight3D] = []
var _positions := PackedVector4Array()
var _receivers: Array[MultiMeshInstance3D] = []
var _originals := {}
var _replacements := {}
var _masks := {}
var _last_radiance := PackedVector4Array()


func begin(ground: Node3D, motion: RefCounted) -> void:
	if _job >= 0 or _atlas or failed:
		return
	var animated := {}
	for joint in motion.joints:
		for piece in joint.pieces:
			if not animated.has(piece.group):
				animated[piece.group] = {}
			animated[piece.group][piece.index] = true
	var batches := []
	for child in ground.get_children():
		if child is OmniLight3D and child.is_in_group(&"kingdom_shadow_candidates"):
			_fixtures.append(child)
			var pos: Vector3 = child.global_position
			_positions.append(Vector4(pos.x, pos.y, pos.z, child.omni_range))
		if not child is MultiMeshInstance3D or not child.material_override is ShaderMaterial:
			continue
		var mesh: MultiMesh = child.multimesh
		var skip: Dictionary = animated.get(String(child.name), {})
		var poses: Array[Transform3D] = []
		for i in mesh.instance_count:
			if not skip.has(i):
				poses.append(child.global_transform * mesh.get_instance_transform(i))
		batches.append({"poses": poses, "faces": mesh.mesh.get_faces()})
		_receivers.append(child)
	if _fixtures.is_empty() or _fixtures.size() > MAX_LAMPS or _receivers.is_empty():
		failed = true
		return
	_job = WorkerThreadPool.add_task(_worker.build.bind(batches, _positions), false, "Kingdom lamp rays")


func update(enabled: bool) -> void:
	if _job >= 0 and WorkerThreadPool.is_task_completed(_job):
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
		var texture := Texture2DArray.new()
		if _worker.layers.size() != _fixtures.size() or texture.create_from_images(_worker.layers) != OK:
			failed = true
			push_warning("Lamp ray tracing unavailable. Keeping raster lights.")
			return
		_atlas = texture
		_worker.layers.clear()
		print("KINGDOM_RT lamps=", _fixtures.size(), " build_ms=", _worker.elapsed_ms)
	if not enabled or failed or not _atlas:
		disable()
		return
	if not active:
		_activate()
	var radiance := PackedVector4Array()
	radiance.resize(MAX_LAMPS)
	for i in _fixtures.size():
		var lamp := _fixtures[i]
		if lamp.is_visible_in_tree() and lamp.light_energy > 0.0:
			var c := lamp.light_color.srgb_to_linear() * lamp.light_energy
			radiance[i] = Vector4(c.r, c.g, c.b, 1.0)
	for original: ShaderMaterial in _replacements:
		var material: ShaderMaterial = _replacements[original]
		if radiance != _last_radiance:
			material.set_shader_parameter("lamp_radiance", radiance)
		for uniform_name in [&"weather_history", &"weather_shelter", &"weather_bounds"]:
			var value = original.get_shader_parameter(uniform_name)
			if material.get_shader_parameter(uniform_name) != value:
				material.set_shader_parameter(uniform_name, value)
	_last_radiance = radiance


func _activate() -> void:
	var positions := _positions.duplicate()
	positions.resize(MAX_LAMPS)
	for node in _receivers:
		var original := node.material_override as ShaderMaterial
		if not _replacements.has(original):
			var material := ShaderMaterial.new()
			material.shader = SHADER
			for param in original.shader.get_shader_uniform_list():
				var value = original.get_shader_parameter(param.name)
				if value != null:
					material.set_shader_parameter(param.name, value)
			material.set_shader_parameter("lamp_depth", _atlas)
			material.set_shader_parameter("lamp_position", positions)
			material.set_shader_parameter("lamp_count", _fixtures.size())
			_replacements[original] = material
		_originals[node] = [original, node.layers]
		node.material_override = _replacements[original]
		node.layers = RECEIVER | (node.layers & PAVING)
	for lamp in _fixtures:
		_masks[lamp] = lamp.light_cull_mask
		lamp.light_cull_mask &= ~(RECEIVER | PAVING)
	active = true


func disable() -> void:
	if not active:
		return
	for node in _receivers:
		node.material_override = _originals[node][0]
		node.layers = _originals[node][1]
	for lamp in _fixtures:
		lamp.light_cull_mask = _masks[lamp]
	_masks.clear()
	_originals.clear()
	_replacements.clear()
	_last_radiance.clear()
	active = false


func finish() -> void:
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
