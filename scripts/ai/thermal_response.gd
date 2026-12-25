extends RefCounted

## Sensory decisions only. Owners supply actual exposure and execute movement.
const Selector := preload("res://scripts/ai/utility_selector.gd")

var ai := Selector.new()
var fire_margin := 0.0
var cold_limit := -INF
var retreat := Vector3.ZERO
var _away := Vector3.ZERO
var _burning := false
var _cold := false
var _clearance_time := 0.0


func _init() -> void:
	ai.register(&"flee_fire", func(): return 100.0, _flee, _threat)
	ai.register(&"seek_warmth", func(): return 60.0, _settle, _is_cold)
	ai.register(&"normal", func(): return 10.0, _settle)


func _is_cold() -> bool:
	return _cold


func sense(offset: Vector3) -> void:
	_away = Vector3.ZERO
	if offset.is_finite():
		_away = Vector3(-offset.x, 0.0, -offset.z).normalized()
		if _away.is_zero_approx():
			_away = Vector3.LEFT


func step(temperature: float, burning: bool, delta: float) -> void:
	_burning = burning
	_cold = temperature <= cold_limit
	ai.step(delta)


func _threat() -> bool:
	return _burning or not _away.is_zero_approx() or _clearance_time > 0.0


func _flee(delta: float) -> void:
	if not _away.is_zero_approx():
		retreat = _away
		_clearance_time = 0.18
	else:
		_clearance_time = maxf(0.0, _clearance_time - delta)
		if _clearance_time <= 0.0:
			retreat = Vector3.ZERO


func _settle(_delta: float) -> void:
	retreat = Vector3.ZERO
