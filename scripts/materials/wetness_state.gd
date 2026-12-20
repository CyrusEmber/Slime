extends Node

signal inspected(value: float)

var _wetness := 0.0
var _error_count := 0


func apply_initial(weather: Variant) -> void:
	if not weather is Dictionary or not weather.has("wetness"):
		return
	var initial: Variant = weather.wetness
	if typeof(initial) in [TYPE_FLOAT, TYPE_INT]:
		set_wetness(float(initial))
	else:
		push_error("environment.weather.wetness: expected a number")


func set_wetness(value: float) -> void:
	if not is_finite(value):
		_error_count += 1
		return
	if value < 0.0 or value > 1.0:
		_error_count += 1
	var clamped := clampf(value, 0.0, 1.0)
	if clamped != _wetness:
		_wetness = clamped
		RenderingServer.global_shader_parameter_set(&"world_wetness", _wetness)
	# An explicit zero also clears responses that dry more slowly than the reference.
	inspected.emit(_wetness)


func get_wetness() -> float:
	return _wetness


func get_error_count() -> int:
	return _error_count
