extends SoftBody3D

@export var target_speed: float = 2.2
@export var jump_impulse: float = 4.0
@export var accel: float = 30.0
## Fraction of the impact speed the slime is allowed to rebound with.
## 1.0 falls back to the solver's own rebound; lower values kill the
## repeated bouncing after a long drop.
@export_range(0.0, 1.0, 0.01) var landing_restitution: float = 0.15

const ABSORB_TIME := 0.3

var _prev_center := Vector3.ZERO
var _on_ground := false
var _was_on_ground := false
var _fall_speed := 0.0
var _absorb_left := 0.0
var _impact_speed := 0.0
var _initialized := false

@onready var _squish_sound: AudioStreamPlayer3D = $SquishSound
@onready var _jump_sound: AudioStreamPlayer3D = $JumpSound

func _ready() -> void:
	_prev_center = global_position

func _physics_process(delta: float) -> void:
	var c := _point_center()
	if not _initialized:
		_prev_center = c
		_initialized = true
		return
	var vel := (c - _prev_center) / delta
	_was_on_ground = _on_ground
	_check_ground(c)
	if not _on_ground:
		_fall_speed = -vel.y
	_handle_movement(vel)
	_handle_landing()
	_handle_jump()
	_absorb_rebound(vel, delta)
	_prev_center = c

func _handle_landing() -> void:
	if _was_on_ground or not _on_ground:
		return
	_impact_speed = _fall_speed
	_absorb_left = ABSORB_TIME
	if _fall_speed > 1.0:
		_squish_sound.volume_db = linear_to_db(clampf(_fall_speed / 6.0, 0.25, 1.0))
		_squish_sound.play()

func _absorb_rebound(vel: Vector3, delta: float) -> void:
	if _absorb_left <= 0.0:
		return
	_absorb_left -= delta
	var max_rise := _impact_speed * landing_restitution
	if vel.y > max_rise:
		apply_central_impulse(Vector3.DOWN * (vel.y - max_rise) * total_mass)

func _check_ground(c: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(
		c, c + Vector3.DOWN * 0.65, collision_mask
	)
	query.exclude = [get_physics_rid()]
	_on_ground = not space.intersect_ray(query).is_empty()

func _handle_movement(vel: Vector3) -> void:
	var dir := Vector3(
		Input.get_axis("move_left", "move_right"),
		0.0,
		Input.get_axis("move_forward", "move_back")
	)
	if dir.length_squared() < 0.01:
		return
	dir = dir.normalized()
	var target_vel := dir * target_speed
	var max_dv := accel * get_physics_process_delta_time()
	var dv_x := clampf(target_vel.x - vel.x, -max_dv, max_dv)
	var dv_z := clampf(target_vel.z - vel.z, -max_dv, max_dv)
	apply_central_impulse(Vector3(dv_x, 0.0, dv_z) * total_mass)

func _handle_jump() -> void:
	if Input.is_action_just_pressed("jump") and _on_ground:
		_absorb_left = 0.0
		apply_central_impulse(Vector3.UP * jump_impulse)
		_jump_sound.play()

func point_count() -> int:
	if mesh == null:
		return 0
	var arrays := mesh.surface_get_arrays(0)
	if arrays.is_empty():
		return 0
	return (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()

func _point_center() -> Vector3:
	var n := point_count()
	if n == 0:
		return global_position
	var sum := Vector3.ZERO
	for i in n:
		sum += get_point_transform(i)
	return sum / n

func body_center() -> Vector3:
	return _point_center()
