extends "res://tests/batch_case.gd"

const Surface := preload("res://scripts/gen/kingdom_surface.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(2485)
	var entry := current_scene if current_scene else _start_play()
	var island := entry.get_node("Islet")
	for tick in 6:
		await physics_frame
	var city: Node3D = island.course.colony.kingdom
	var gate := city.to_global(Vector3(0, 0, Surface.BRIDGE_START))
	var link: Dictionary = island.pcg_plan.valley.routes.bridges[0]
	var crest: Vector3 = link.start.lerp(link.end, 0.5)
	crest.y += minf(2.1, link.start.distance_to(link.end) * 0.063)
	var passed := await _orbit(island, crest, link.end, true)
	passed = _contacts(island, link) and passed
	passed = _world_layers(island) and passed
	passed = await _orbit(island, gate.lerp(link.start, 0.47), link.start) and passed
	if island.pcg_plan.valley.mainland:
		passed = await _stair_orbit(island) and passed
		passed = await _fast_stair_turn(island, -35.0, 240.0) and passed
		passed = await _fast_stair_turn(island, 5.0, 200.0) and passed
	passed = passed and island.course.get_node("TunnelRoof").collision_layer == PhysicsLayers.WORLD \
			and island.course.get_node("TunnelNorth").collision_layer == PhysicsLayers.SOLID_WORLD \
			and ProjectSettings.get_setting("layer_names/3d_physics/layer_13") == "CameraBlocker"
	print("PASS_bridge_camera=", passed)
	_case_done(0 if passed else 1)


func _stair_orbit(island: Node3D) -> bool:
	var frame: Transform3D = island.pcg_plan.valley.mainland.cave.frame
	var point := frame * Vector3(0, 0, -6.26)
	point.y = island.height_at(point.x, point.z) + 0.36
	# The lens must clear the tread above the continuous walking grade.
	var ray := PhysicsRayQueryParameters3D.create(point, point + Vector3.DOWN, PhysicsLayers.WORLD)
	var space := root.world_3d.direct_space_state
	var ground := space.intersect_ray(ray)
	ray.collision_mask = PhysicsLayers.CAMERA_BLOCKER
	var tread := space.intersect_ray(ray)
	if ground.is_empty() or tread.is_empty() or tread.position.y <= ground.position.y:
		push_error("Missing camera clearance over the stair ramp")
		return false
	var state: Node3D = island.course.player_state
	var camera: Camera3D = island.camera
	state.spawn("primitive", point)
	camera.arrive(point, point - frame.basis.z)
	for tick in 40:
		await physics_frame
	var start: float = camera._orbit_yaw
	var clipped := 0
	var hidden := 0
	var worst_yaw := 0.0
	for tick in 240:
		camera._orbit_yaw = start + TAU * tick / 240.0
		camera._orbit_pitch = deg_to_rad(-55) - camera._base_elevation()
		await physics_frame
		var center: Vector3 = state.body.body_center()
		var heading: Vector3 = camera.movement_basis().z
		var back := (camera.global_position - center).slide(Vector3.UP)
		worst_yaw = maxf(worst_yaw, rad_to_deg(heading.angle_to(back)))
		if not camera.is_position_in_frustum(center - camera.global_basis.y * camera.FRAME_RADIUS):
			clipped += 1
		ray.from = center
		ray.to = camera.global_position
		if not space.intersect_ray(ray).is_empty():
			hidden += 1
	print("stair orbit clipped=", clipped, " hidden=", hidden, " worst_yaw_deg=", worst_yaw)
	return clipped == 0 and hidden == 0 and worst_yaw < 3.0


func _fast_stair_turn(island: Node3D, pitch: float, speed: float) -> bool:
	var frame: Transform3D = island.pcg_plan.valley.mainland.cave.frame
	var point := frame * Vector3(-0.27, 0, -6.06)
	point.y = island.height_at(point.x, point.z) + 0.29
	var state: Node3D = island.course.player_state
	var camera: Camera3D = island.camera
	state.spawn("primitive", point)
	camera.arrive(point, point + Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(-96)))
	camera._orbit_pitch = deg_to_rad(pitch) - camera._base_elevation()
	for tick in 60:
		await physics_frame
	# Turn near and above the automatic rate for three revolutions. Check the
	# rendered heading as well as the arm, including across the yaw wrap.
	var previous := camera.global_basis.z.slide(Vector3.UP)
	var worst := 0.0
	var reversed := 0
	var hidden := 0
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = PhysicsLayers.CAMERA_BLOCKER
	var step := deg_to_rad(speed) / Engine.physics_ticks_per_second
	for tick in roundi(3.0 * TAU / step):
		camera._orbit_yaw = wrapf(camera._orbit_yaw - step, -PI, PI)
		await physics_frame
		var back := camera.global_basis.z.slide(Vector3.UP)
		if previous.signed_angle_to(back, Vector3.UP) >= 0.0:
			reversed += 1
		previous = back
		ray.from = state.body.body_center()
		ray.to = camera.global_position
		var heading: Vector3 = camera.movement_basis().z
		var arm := (ray.to - ray.from).slide(Vector3.UP)
		worst = maxf(worst, maxf(heading.angle_to(back), heading.angle_to(arm)))
		if not camera.is_position_in_frustum(ray.from) \
				or not root.world_3d.direct_space_state.intersect_ray(ray).is_empty():
			hidden += 1
	print("fast stair turn pitch=", pitch, " speed=", speed, " worst_deg=", rad_to_deg(worst),
			" stalled_or_reversed=", reversed, " hidden=", hidden)
	return worst < deg_to_rad(3.0) and reversed == 0 and hidden == 0


func _world_layers(island: Node3D) -> bool:
	var roof: Node = island.course.get_node("TunnelRoof")
	var causeway: Node = island.valley_region.get_node("Bridge_0")
	# The transparent birth vessel stops the slime but passes the camera.
	# Identify only its rear glass by contact, never exempt the entire cave.
	var glass: PhysicsBody3D
	if island.pcg_plan.valley.mainland:
		var frame: Transform3D = island.pcg_plan.valley.mainland.cave.frame
		var vessel := preload("res://scripts/pcg/mainland/nest.gd").VESSEL
		var start := frame * vessel
		start.y = island.height_at(start.x, start.z) + 0.5
		var query := PhysicsRayQueryParameters3D.create(start, start + frame.basis.z * 1.5, PhysicsLayers.WORLD)
		var hit := island.get_world_3d().direct_space_state.intersect_ray(query)
		glass = hit.get("collider")
		if not glass or glass.get_parent() != island.valley_region.get_node("BirthCave") \
				or glass.collision_layer != PhysicsLayers.WORLD:
			push_error("Birth vessel glass must block the player and pass the camera")
			return false
	var passed := true
	for body in island.find_children("*", "PhysicsBody3D", true, false):
		if not (body.collision_layer & PhysicsLayers.WORLD):
			continue
		if body == roof or body == glass or body.get_parent() == causeway:
			continue
		if not (body.collision_layer & PhysicsLayers.CAMERA_BLOCKER):
			push_error("Missing CameraBlocker on %s" % body.get_path())
			passed = false
	return passed


func _contacts(island: Node3D, link: Dictionary) -> bool:
	var body: Node3D = island.course.player_state.body
	var span: Vector3 = link.end - link.start
	var along := span.slide(Vector3.UP).normalized()
	var across := Vector3.UP.cross(along)
	# Match valley_crossing.span. The first joint always has a lamp on -X.
	# A longer mainland bridge need not have a lamp at its midpoint.
	var count := maxi(2, ceili(span.length() / 3.0))
	var space := root.world_3d.direct_space_state
	var passed := true
	for part in ["rail", "post", "lamp", "deck"]:
		var t := (1.0 if part == "lamp" else floorf(count * 0.5)) / count
		var start: Vector3 = link.start + span * t
		start.y += minf(2.1, span.length() * 0.063) * sin(PI * t) + 0.6
		var motion := across * 2.2
		match part:
			"rail":
				start += along + Vector3.UP * 0.25
			"lamp":
				start += Vector3.UP
				motion = -motion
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
