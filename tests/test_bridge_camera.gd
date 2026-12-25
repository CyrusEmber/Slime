extends SceneTree

const Entry := preload("res://scenes/play_test.tscn")
const Surface := preload("res://scripts/gen/kingdom_surface.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(2485)
	var entry := Entry.instantiate()
	root.add_child(entry)
	current_scene = entry
	var island := entry.get_node("Islet")
	for tick in 6:
		await physics_frame
	var city: Node3D = island.course.colony.kingdom
	var gate := city.to_global(Vector3(0, 0, Surface.BRIDGE_START))
	var link: Dictionary = island.pcg_plan.valley.routes.bridges[0]
	var crest: Vector3 = link.start.lerp(link.end, 0.5)
	crest.y += minf(2.1, link.start.distance_to(link.end) * 0.063)
	var passed := await _orbit(island, crest, link.end, true)
	passed = _contacts(island, crest, link.end) and passed
	passed = _world_layers(island) and passed
	passed = await _orbit(island, gate.lerp(link.start, 0.47), link.start) and passed
	passed = passed and island.course.get_node("TunnelRoof").collision_layer == PhysicsLayers.WORLD \
			and island.course.get_node("TunnelNorth").collision_layer == PhysicsLayers.SOLID_WORLD \
			and ProjectSettings.get_setting("layer_names/3d_physics/layer_13") == "CameraBlocker"
	print("PASS_bridge_camera=", passed)
	quit(0 if passed else 1)


func _world_layers(island: Node3D) -> bool:
	var roof: Node = island.course.get_node("TunnelRoof")
	var causeway: Node = island.valley_region.get_node("Bridge_0")
	var passed := true
	for body in island.find_children("*", "PhysicsBody3D", true, false):
		if not (body.collision_layer & PhysicsLayers.WORLD):
			continue
		if body == roof or body.get_parent() == causeway:
			continue
		if not (body.collision_layer & PhysicsLayers.CAMERA_BLOCKER):
			push_error("Missing CameraBlocker on %s" % body.get_path())
			passed = false
	return passed


func _contacts(island: Node3D, crest: Vector3, end: Vector3) -> bool:
	var body: Node3D = island.course.player_state.body
	var along := Vector3(end.x - crest.x, 0, end.z - crest.z).normalized()
	var across := Vector3.UP.cross(along)
	var space := root.world_3d.direct_space_state
	var passed := true
	for part in ["rail", "post", "lamp", "deck"]:
		var start := crest + Vector3.UP * 0.6
		var motion := across * 2.2
		match part:
			"rail":
				start += along + Vector3.UP * 0.25
			"lamp":
				start += Vector3.UP
			"deck":
				motion = Vector3.DOWN
		var query := PhysicsRayQueryParameters3D.create(start, start + motion,
				body.body_collision_mask(), [body.body_rid()])
		var solid := not space.intersect_ray(query).is_empty()
		query.collision_mask = PhysicsLayers.CAMERA_BLOCKER
		var blocks := not space.intersect_ray(query).is_empty()
		print(part, " player=", solid, " camera=", blocks)
		passed = passed and solid and blocks == (part == "deck")
	return passed


func _orbit(island: Node3D, point: Vector3, focus: Vector3, causeway := false) -> bool:
	var state: Node3D = island.course.player_state
	var camera: Camera3D = island.camera
	var spawn := point + Vector3.UP * 0.82
	state.spawn("primitive", spawn)
	camera.arrive(spawn, focus)
	if causeway:
		camera._orbit_pitch = deg_to_rad(12.0) - camera._base_elevation()
	for tick in 60:
		await physics_frame
	var start: float = camera._orbit_yaw
	var error := 0.0
	var closest := INF
	var max_step := 0.0
	var previous := camera.global_position.distance_to(state.body.body_center())
	var visible := true
	var sight := PhysicsRayQueryParameters3D.new()
	sight.exclude = [state.body.body_rid()]
	sight.collision_mask = PhysicsLayers.CAMERA_BLOCKER
	# One continuous revolution, then one with two ticks of input per event.
	for tick in 240:
		var steps := tick + 1 if tick < 120 else tick + 2 - tick % 2
		camera._orbit_yaw = wrapf(start + TAU * steps / 120.0, -PI, PI)
		await physics_frame
		var yaw: float = camera.movement_basis().get_euler().y
		error = maxf(error, absf(angle_difference(camera.global_basis.get_euler().y, yaw)))
		sight.from = state.body.body_center()
		sight.to = camera.global_position
		var radius := sight.from.distance_to(sight.to)
		closest = minf(closest, radius)
		max_step = maxf(max_step, absf(radius - previous))
		previous = radius
		visible = visible and camera.is_position_in_frustum(sight.from) \
				and root.world_3d.direct_space_state.intersect_ray(sight).is_empty()
	print("bridge=", point, " worst_yaw_deg=", rad_to_deg(error), " closest=", closest,
			" visible=", visible, " radial_step=", max_step, " final=", previous)
	var minimum: float = camera.offset.length() - 0.05 if causeway else camera.CLOSE_DISTANCE
	return visible and error < deg_to_rad(3.0) and closest >= minimum \
			and max_step < 0.3 and previous > 3.5
