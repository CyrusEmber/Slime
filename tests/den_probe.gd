extends "res://tests/test_phase_three.gd"


func _run() -> void:
	await _prepare_den()
	_case_done(0 if await _probe(current_scene) else 1)


func _prepare_den() -> void:
	_start_at_den()
	await _ticks(5)


func _probe(_entry: Node) -> bool:
	return false
