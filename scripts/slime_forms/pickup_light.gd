extends RefCounted

## Nearby loose items add the glint to their opaque pass. Keep shared meshes untouched.
const RANGE := 6.0
const PERIOD := 2.35
const Harvest := preload("res://assets/shaders/environment/harvest.gdshader")
const Simple := preload("res://assets/shaders/pickup_light.gdshader")
static var mobile_harvest := Shader.new()
var water_level := -INF
var _overlay := ShaderMaterial.new()
var _harvest := Shader.new()
var _materials := {}
var _lit := {}
var _clock := 0.0


static func _static_init() -> void:
	mobile_harvest.code = "#define MOBILE_HARVEST\n" + Harvest.code


func _init() -> void:
	_overlay.shader = Shader.new()
	_overlay.shader.code = "#define PICKUP_OVER_WATER\n" + Simple.code
	_harvest.code = "#define PICKUP_LIGHT\n" + Harvest.code


func _material(base: Material) -> ShaderMaterial:
	if _materials.has(base):
		return _materials[base]
	var lit: ShaderMaterial
	if base is ShaderMaterial and base.shader in [Harvest, mobile_harvest]:
		lit = base.duplicate()
		lit.shader = _harvest
	elif base is ShaderMaterial and base.shader == Simple:
		lit = base.duplicate()
		lit.set_shader_parameter("glint_enabled", true)
	elif base is StandardMaterial3D:
		# CargoView's fallback spheres and rings use the default opaque finish.
		lit = ShaderMaterial.new()
		lit.shader = Simple
		lit.set_shader_parameter("pigment", base.albedo_color)
		lit.set_shader_parameter("use_vertex_tint", base.vertex_color_use_as_albedo)
	else:
		return null
	_materials[base] = lit
	return lit


func step(delta: float, center: Vector3, candidates: Array, selected: Node3D,
		distances := PackedFloat64Array()) -> void:
	_clock += delta
	var pulse := 0.92 + 0.08 * sin(_clock * 3.0)
	for i in candidates.size():
		var item: Node3D = candidates[i]
		if item.is_queued_for_deletion() or not item.visible:
			continue
		var squared := distances[i] if not distances.is_empty() else center.distance_squared_to(item.global_position)
		if squared >= RANGE * RANGE:
			continue
		var mesh := item.get_child(1) as MeshInstance3D
		if not mesh.visible:
			continue
		if not _lit.has(mesh):
			if mesh.material_overlay or mesh.material_override:
				continue
			var material := _material(mesh.get_active_material(0))
			if not material:
				continue
			var bounds := mesh.get_aabb()
			var origin := bounds.get_center()
			mesh.set_instance_shader_parameter(&"pickup_bounds", Vector4(
					origin.x, origin.y, origin.z, bounds.size[bounds.size.max_axis_index()] * 0.5))
			# Fix the phase on entry so a rolling pickup never strobes.
			_lit[mesh] = {phase = fposmod(item.position.dot(Vector3(1.31, 0.59, 0.73)), PERIOD),
					focus = 0.0, tick = _clock, material = material}
		var light: Dictionary = _lit[mesh]
		light.tick = _clock
		light.focus = move_toward(light.focus, 1.0 if item == selected else 0.0, delta * 7.0)
		var distance := sqrt(squared)
		var near := 1.0 - smoothstep(1.25, 3.3, distance)
		var phase := fposmod(_clock + light.phase, PERIOD)
		var flash := 1.0 - smoothstep(0.0, 0.32, minf(phase, PERIOD - phase))
		flash *= (1.0 - smoothstep(4.5, RANGE, distance)) * (1.0 - light.focus)
		var intensity := Vector3(near, light.focus * pulse, flash)
		# A glint below the surface must follow refraction, otherwise the water
		# samples it a second time. Reuse the existing bounds without wave queries.
		var water: bool = mesh.global_position.y - item.radius <= water_level
		# Include the water variant on the loading draw, even between glints.
		var visible_light := delta == 0.0 or intensity != Vector3.ZERO
		var merged: Material = null if water else light.material
		var overlay: Material = _overlay if visible_light and water else null
		if mesh.material_override != merged:
			mesh.material_override = merged
		if mesh.material_overlay != overlay:
			mesh.material_overlay = overlay
		if not water or visible_light:
			mesh.set_instance_shader_parameter(&"pickup_light", intensity)
	for mesh in _lit.keys():
		if not is_instance_valid(mesh) or _lit[mesh].tick != _clock:
			clear(mesh)


func clear(mesh: Variant) -> void:
	if not _lit.has(mesh):
		return
	if is_instance_valid(mesh):
		if mesh.material_override == _lit[mesh].material:
			mesh.material_override = null
		if mesh.material_overlay == _overlay:
			mesh.material_overlay = null
	_lit.erase(mesh)
