extends SoftBody3D

@export var move_force: float = 8.0
@export var jump_impulse: float = 3.0

var _on_ground: bool = false

func _physics_process(_delta: float) -> void:
	_check_ground()
	_handle_movement()
	_handle_jump()

func _check_ground() -> void:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(
		global_position, global_position + Vector3.DOWN * 0.65, collision_mask
	)
	query.exclude = [get_physics_rid()]
	_on_ground = not space.intersect_ray(query).is_empty()

func _handle_movement() -> void:
	var dir := Vector3(
		Input.get_axis("ui_left", "ui_right"), 0.0, Input.get_axis("ui_up", "ui_down")
	)
	if dir.length_squared() > 0.0:
		apply_central_force(dir.normalized() * move_force)

func _handle_jump() -> void:
	if Input.is_action_just_pressed("ui_accept") and _on_ground:
		apply_central_impulse(Vector3.UP * jump_impulse)

func point_count() -> int:
	if mesh == null:
		return 0
	var arrays := mesh.surface_get_arrays(0)
	if arrays.is_empty():
		return 0
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	return verts.size()
