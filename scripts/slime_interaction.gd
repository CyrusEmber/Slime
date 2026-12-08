extends Node3D

@export var poke_depth: float = 0.15
@export var poke_radius: float = 0.3

@onready var _soft: SoftBody3D = get_parent()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_try_poke(event.position)

func _try_poke(screen_pos: Vector2) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var origin := camera.project_ray_origin(screen_pos)
	var direction := camera.project_ray_normal(screen_pos)
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(
		origin, origin + direction * 100.0, _soft.collision_mask
	)
	var result := space.intersect_ray(query)
	if result.is_empty():
		return
	if result["collider"] != _soft:
		return
	var hit: Vector3 = result["position"]
	_apply_poke(hit, -direction)

func _apply_poke(hit_world: Vector3, inward: Vector3) -> void:
	for i in _soft.get_point_count():
		var pt: Vector3 = _soft.get_point_transform(i).origin
		var dist := pt.distance_to(hit_world)
		if dist < poke_radius:
			var strength := (1.0 - dist / poke_radius) * poke_depth
			_soft.set_point_pinned(i, false)
			# displace vertex inward; recovered by softbody constraints next frames
			var displaced := pt + inward * strength
			# SoftBody3D does not expose direct vertex write in 4.x;
			# apply an impulse-equivalent force toward inward direction instead
			_soft.add_surface_force(i, inward * strength * _soft.total_mass * 60.0)
