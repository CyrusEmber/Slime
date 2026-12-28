@tool
extends Node3D

const CORE_RANGES := {
	"radius_ratio": [0.50, 0.96], "roughness": [0.03, 1.0],
	"rim_strength": [0.0, 1.0], "rim_power": [0.5, 12.0], "scatter_strength": [0.0, 0.5],
	"cloud_scale": [1.0, 30.0], "cloud_strength": [0.0, 0.5],
	"sheen_strength": [0.0, 1.0], "sheen_sharpness": [2.0, 40.0],
}
const EYE_RANGES := {
	"center_x_ratio": [0.03, 0.50], "center_y_ratio": [-0.45, 0.55],
	"half_width_ratio": [0.015, 0.30], "half_height_ratio": [0.02, 0.36],
	"catchlight_x": [-0.8, 0.8], "catchlight_y": [-0.8, 0.8], "catchlight_ratio": [0.04, 0.40],
}
const BLINK_RANGES := {
	"interval_min_s": [0.05, 60.0], "interval_max_s": [0.05, 60.0],
	"close_s": [0.01, 1.0], "hold_s": [0.0, 1.0], "open_s": [0.01, 1.0],
	"closed_height_ratio": [0.04, 0.35],
}
const IMPACT_RANGES := {
	"threshold_mps": [0.05, 100.0], "full_speed_mps": [0.05, 100.0],
	"min_compression": [0.0, 0.3], "max_compression": [0.01, 0.3],
	"rebound_fraction": [0.0, 0.5], "compress_s": [0.01, 1.0],
	"release_s": [0.01, 2.0], "settle_s": [0.01, 2.0], "cooldown_s": [0.0, 3.0],
}
const CORE_ENVELOPE_RATIO := 0.96

var _material: ShaderMaterial
var _gel: MeshInstance3D
var _gel_radius: float
var _blink: Dictionary
var _impact: Dictionary
var _random := RandomNumberGenerator.new()
var _blink_timer_s: float
var _impact_axis := Vector3.UP
var _impact_elapsed_s := -1.0
var _impact_compression := 0.0
var _cooldown_remaining_s := 0.0


static func invalid_field(core: Dictionary, blink: Dictionary, impact: Dictionary) -> String:
	var shader: Variant = core.get("shader")
	if not (shader is String and ResourceLoader.exists(shader, "Shader")):
		return "core.shader"
	var bad := _invalid_numbers(core, CORE_RANGES)
	if not bad.is_empty():
		return "core." + bad
	for key in ["color", "rim_color"]:
		if not _valid_color(core.get(key)):
			return "core." + key
	if not core.get("eyes") is Dictionary:
		return "core.eyes"
	var eyes: Dictionary = core.eyes
	bad = _invalid_numbers(eyes, EYE_RANGES)
	if not bad.is_empty():
		return "core.eyes." + bad
	for key in ["color", "catchlight_color"]:
		if not _valid_color(eyes.get(key)):
			return "core.eyes." + key
	if float(eyes.half_width_ratio) >= float(eyes.center_x_ratio):
		return "core.eyes.half_width_ratio"
	var eye_corner := Vector2(float(eyes.center_x_ratio) + float(eyes.half_width_ratio),
			absf(eyes.center_y_ratio) + float(eyes.half_height_ratio))
	if eye_corner.length() >= float(core.radius_ratio):
		return "core.eyes"
	bad = _invalid_numbers(blink, BLINK_RANGES)
	if not bad.is_empty():
		return "blink." + bad
	if float(blink.interval_max_s) < float(blink.interval_min_s):
		return "blink.interval_max_s"
	bad = _invalid_numbers(impact, IMPACT_RANGES)
	if not bad.is_empty():
		return "impact." + bad
	if float(impact.full_speed_mps) <= float(impact.threshold_mps):
		return "impact.full_speed_mps"
	if float(impact.max_compression) < float(impact.min_compression):
		return "impact.max_compression"
	var max_extension := 1.0 + float(impact.max_compression) * float(impact.rebound_fraction)
	if float(core.radius_ratio) * max_extension > CORE_ENVELOPE_RATIO:
		return "impact.rebound_fraction"
	return ""


func setup(core: Dictionary, blink: Dictionary, impact: Dictionary, radius_m: float) -> void:
	_blink = blink
	_impact = impact
	_random.randomize()
	_blink_timer_s = _next_blink_interval()
	var radius_ratio: float = core.radius_ratio
	_gel_radius = radius_m * radius_ratio
	var eyes: Dictionary = core.eyes
	_material = ShaderMaterial.new()
	_material.shader = load(core.shader)
	_material.set_shader_parameter("gel_color", Color(core.color))
	_material.set_shader_parameter("rim_color", Color(core.rim_color))
	_material.set_shader_parameter("roughness", float(core.roughness))
	_material.set_shader_parameter("rim_strength", float(core.rim_strength))
	_material.set_shader_parameter("rim_power", float(core.rim_power))
	_material.set_shader_parameter("scatter_strength", float(core.scatter_strength))
	_material.set_shader_parameter("cloud_scale", float(core.cloud_scale))
	_material.set_shader_parameter("cloud_strength", float(core.cloud_strength))
	_material.set_shader_parameter("sheen_strength", float(core.sheen_strength))
	_material.set_shader_parameter("sheen_sharpness", float(core.sheen_sharpness))
	_material.set_shader_parameter("eye_color", Color(eyes.color))
	_material.set_shader_parameter("catchlight_color", Color(eyes.catchlight_color))
	_material.set_shader_parameter("eye_center", Vector2(eyes.center_x_ratio, eyes.center_y_ratio) / radius_ratio)
	_material.set_shader_parameter("eye_size", Vector2(eyes.half_width_ratio, eyes.half_height_ratio) / radius_ratio)
	_material.set_shader_parameter("catchlight_center", Vector2(eyes.catchlight_x, eyes.catchlight_y))
	_material.set_shader_parameter("catchlight_radius", float(eyes.catchlight_ratio))
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	_gel = MeshInstance3D.new()
	_gel.name = "Gel"
	_gel.mesh = mesh
	_gel.material_override = _material
	add_child(_gel)
	_apply_visual()


func rebound(local_axis: Vector3, speed_mps: float) -> void:
	if not is_finite(speed_mps) or speed_mps < float(_impact.threshold_mps) or _cooldown_remaining_s > 0.0:
		return
	if not local_axis.is_finite() or local_axis.is_zero_approx():
		return
	_impact_axis = local_axis.normalized()
	var strength := smoothstep(float(_impact.threshold_mps), float(_impact.full_speed_mps), speed_mps)
	_impact_compression = lerpf(_impact.min_compression, _impact.max_compression, strength)
	_impact_elapsed_s = 0.0
	_cooldown_remaining_s = float(_impact.cooldown_s)


func capture_state() -> Dictionary:
	return {
		"random_state": _random.state,
		"blink_timer_s": _blink_timer_s,
		"impact_axis": _impact_axis,
		"impact_elapsed_s": _impact_elapsed_s,
		"impact_compression": _impact_compression,
		"cooldown_remaining_s": _cooldown_remaining_s,
	}


func restore_state(state: Dictionary) -> void:
	_random.state = state.random_state
	_blink_timer_s = state.blink_timer_s
	_impact_axis = state.impact_axis
	_impact_elapsed_s = state.impact_elapsed_s
	_impact_compression = state.impact_compression
	_cooldown_remaining_s = state.cooldown_remaining_s
	_apply_visual()


func _process(delta: float) -> void:
	_blink_timer_s -= delta
	var blink_duration: float = _blink.close_s + _blink.hold_s + _blink.open_s
	if _blink_timer_s <= -blink_duration:
		_blink_timer_s = _next_blink_interval()
	_cooldown_remaining_s = maxf(_cooldown_remaining_s - delta, 0.0)
	if _impact_elapsed_s >= 0.0:
		_impact_elapsed_s += delta
		if _impact_elapsed_s >= float(_impact.compress_s + _impact.release_s + _impact.settle_s):
			_impact_elapsed_s = -1.0
	_apply_visual()


func _apply_visual() -> void:
	_material.set_shader_parameter("eye_open", _eye_height())
	var axial_change := -_compression()
	# Scale along the hit axis within the validated visual envelope.
	# The eye marks are painted in mesh space, so they follow the same deformation.
	var deformation := Basis(
			Vector3.RIGHT + _impact_axis * (_impact_axis.x * axial_change),
			Vector3.UP + _impact_axis * (_impact_axis.y * axial_change),
			Vector3.BACK + _impact_axis * (_impact_axis.z * axial_change))
	_gel.basis = deformation.scaled(Vector3.ONE * _gel_radius)


func _eye_height() -> float:
	var elapsed := -_blink_timer_s
	var closed: float = _blink.closed_height_ratio
	var close_end: float = _blink.close_s
	if elapsed <= close_end:
		return lerpf(1.0, closed, smoothstep(0.0, close_end, elapsed))
	var open_start: float = close_end + _blink.hold_s
	return lerpf(closed, 1.0, smoothstep(open_start, open_start + float(_blink.open_s), elapsed))


func _compression() -> float:
	if _impact_elapsed_s < 0.0:
		return 0.0
	var compress_end: float = _impact.compress_s
	if _impact_elapsed_s <= compress_end:
		return _impact_compression * smoothstep(0.0, compress_end, _impact_elapsed_s)
	var release_end: float = compress_end + _impact.release_s
	var recoil: float = -_impact_compression * _impact.rebound_fraction
	if _impact_elapsed_s <= release_end:
		return lerpf(_impact_compression, recoil, smoothstep(compress_end, release_end, _impact_elapsed_s))
	return lerpf(recoil, 0.0, smoothstep(release_end, release_end + float(_impact.settle_s), _impact_elapsed_s))


func _next_blink_interval() -> float:
	return _random.randf_range(_blink.interval_min_s, _blink.interval_max_s)


static func _valid_color(value: Variant) -> bool:
	return value is String and Color.html_is_valid(value)


static func _invalid_numbers(config: Dictionary, ranges: Dictionary) -> String:
	for field in ranges:
		var value: Variant = config.get(field)
		if not (value is float or value is int):
			return field
		var limits: Array = ranges[field]
		if not is_finite(value) or value < limits[0] or value > limits[1]:
			return field
	return ""
