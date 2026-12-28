extends Node

## Transient view translation. The orbit, follow spring and collision ray
## always operate on the unshaken camera transform.
const MAX_OFFSET := 0.085
const Settings := preload("res://scripts/camera/slime_camera.gd")

var _settings: Settings
var _camera: Camera3D
var _kick := Vector2.ZERO
var _age := 0.0


func _init(settings: Settings) -> void:
	_settings = settings


func _ready() -> void:
	_camera = get_parent() as Camera3D
	set_process(false)


func on_hit(kind: StringName, _source: Node3D, _target: Node3D, _point: Vector3,
		direction: Vector3, magnitude: float) -> void:
	var strength: float
	match kind:
		&"pounce":
			# Damage is proportional to collision energy.
			strength = _settings.pounce_shake_percent * 0.01 * sqrt(maxf(magnitude, 0.0) / 3.5)
		&"counter":
			strength = magnitude
		&"arrow_counter":
			# Keep the returning arrow easy to track during its uninterrupted flight.
			strength = 0.5 * magnitude
		&"whip", &"marble":
			strength = 0.14 * magnitude
		_:
			return
	shake(direction, strength)


func shake(direction: Vector3, strength: float) -> void:
	if not _camera.current or not _camera.is_physics_processing() or strength <= 0.0 or direction.is_zero_approx():
		return
	var local := _camera.global_basis.inverse() * direction.normalized()
	# Depth contributes vertical motion so even frontal impacts read.
	var vertical := local.y
	if absf(vertical) < absf(local.z) * 0.55:
		vertical = -local.z * 0.55
	var axis := Vector2(local.x, vertical)
	var current := Vector2(_camera.h_offset, _camera.v_offset)
	# Offset the lens opposite the intended image motion.
	_kick = (current - axis * MAX_OFFSET * minf(strength, 1.0)).limit_length(MAX_OFFSET)
	_age = 0.0
	_apply(_kick)
	set_process(true)


func _process(delta: float) -> void:
	if _age >= _settings.shake_duration or not _camera.current or not _camera.is_physics_processing():
		clear()
		return
	var remaining := 1.0 - _age / _settings.shake_duration
	_apply(_kick * cos(TAU * _settings.shake_frequency * _age) * remaining * remaining)
	_age += delta


func clear() -> void:
	if is_processing():
		_apply(Vector2.ZERO)
		set_process(false)


func _apply(value: Vector2) -> void:
	_camera.h_offset = value.x
	_camera.v_offset = value.y
