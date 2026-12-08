extends SoftBody3D

@export var move_force: float = 8.0
@export var jump_force: float = 12.0
@export var max_speed: float = 5.0

var _on_ground: bool = false

func _physics_process(delta: float) -> void:
	_check_ground()
	_handle_movement(delta)
	_handle_jump()

func _check_ground() -> void:
	var center := _get_center()
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(
		center, center + Vector3.DOWN * 0.65, collision_mask
	)
	query.exclude = [self]
	var result := space.intersect_ray(query)
	_on_ground = result.size() > 0

func _handle_movement(delta: float) -> void:
	var dir := Vector3.ZERO
	if Input.is_action_pressed("ui_up"):
		dir += Vector3.FORWARD
	if Input.is_action_pressed("ui_down"):
		dir += Vector3.BACK
	if Input.is_action_pressed("ui_left"):
		dir += Vector3.LEFT
	if Input.is_action_pressed("ui_right"):
		dir += Vector3.RIGHT

	if dir.length_squared() > 0.0:
		dir = dir.normalized()
		_apply_center_force(dir * move_force)

func _handle_jump() -> void:
	if Input.is_action_just_pressed("ui_accept") and _on_ground:
		_apply_center_force(Vector3.UP * jump_force)

func _apply_center_force(force: Vector3) -> void:
	for i in get_point_count():
		add_surface_force(i, force / get_point_count())

func _get_center() -> Vector3:
	if get_point_count() == 0:
		return global_position
	var sum := Vector3.ZERO
	for i in get_point_count():
		sum += get_point_transform(i).origin
	return sum / get_point_count()
