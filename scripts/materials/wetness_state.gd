extends Node

var _wetness := 0.0
var _error_count := 0


func set_wetness(value: float) -> void:
	if not is_finite(value):
		_error_count += 1
		return
	if value < 0.0 or value > 1.0:
		_error_count += 1
	var clamped := clampf(value, 0.0, 1.0)
	if clamped == _wetness:
		return
	_wetness = clamped
	RenderingServer.global_shader_parameter_set(&"world_wetness", _wetness)


func get_wetness() -> float:
	return _wetness


func get_error_count() -> int:
	return _error_count
