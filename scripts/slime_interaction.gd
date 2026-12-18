extends Node3D

@export var poke_radius: float = 0.3
@export var poke_speed: float = 2.0

@onready var _soft: SoftBody3D = get_parent()

func _unhandled_input(event: InputEvent) -> void:
	if get_tree().has_group(&"open_game_menu"):
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_try_poke(event.position)

func _try_poke(screen_pos: Vector2) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		screen_pos = camera.unproject_position(_soft.body_center())
	var origin := camera.project_ray_origin(screen_pos)
	var direction := camera.project_ray_normal(screen_pos)
	var query := PhysicsRayQueryParameters3D.create(
		origin, origin + direction * 100.0, _soft.collision_mask | _soft.collision_layer
	)
	var result := _soft.get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty() or result["collider"] != _soft:
		return
	_apply_poke(result["position"], direction)

func _apply_poke(hit_world: Vector3, direction: Vector3) -> void:
	var count: int = _soft.point_count()
	if count == 0:
		return
	_soft.release_crawl_anchors()
	var point_mass := _soft.total_mass / float(count)
	var impulse := direction.normalized() * poke_speed * point_mass
	for i in count:
		var pt: Vector3 = _soft.get_point_transform(i)
		if pt.distance_to(hit_world) < poke_radius:
			_soft.apply_impulse(i, impulse)
