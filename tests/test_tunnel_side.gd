extends "res://tests/batch_case.gd"

## A straight tunnel crossing misses sustained input against the side walls.
var _faces: PackedInt32Array


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := current_scene if current_scene else _start_play()
	var island := game.get_node("Islet")
	var course: Node3D = island.course
	var roof: Vector3 = course.get_node("TunnelRoof").global_position
	island.camera.set_process_input(false)
	await physics_frame
	# The volume and wall span checks use the authored Water body, before survival scaling.
	var player: Node3D = course.player_state
	player.water_learned = true
	var scale: float = player.body_volume_scale
	var radius: float = player.profiles.water.body.radius_m
	player.body_volume_scale = 1.0
	player.profiles.water.body.radius_m = player.Profiles.load_form("water").body.radius_m
	player.spawn("water", roof + Vector3(0, 0.02, 3.25))
	island.camera.reset_orbit()
	var slime := course.player.get_node("Slime") as SoftBody3D
	_faces = slime.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	for tick in 60:
		await physics_frame
	Input.action_press("crawl")
	Input.action_press("move_forward")
	for tick in 500:
		await physics_frame
		if slime.body_center().z <= roof.z:
			break
	Input.action_release("move_forward")
	var entered := absf(slime.body_center().z - roof.z) < 0.1
	var initial := _volume(slime)
	var minimum := initial
	# Hold left for four seconds, release Ctrl while moving right, then slide diagonally.
	Input.action_press("move_left")
	for tick in 240:
		await physics_frame
		minimum = minf(minimum, _volume(slime))
	var left: float = slime.body_center().x - roof.x
	var span := _wall_span(slime.body_surface_points(), roof.x - 0.96)
	var spread := span >= 0.75
	Input.action_release("move_left")
	Input.action_release("crawl")
	Input.action_press("move_right")
	for tick in 90:
		await physics_frame
		minimum = minf(minimum, _volume(slime))
	var right: float = slime.body_center().x - roof.x
	var start_z: float = slime.body_center().z
	Input.action_press("crawl")
	Input.action_press("move_forward")
	for tick in 90:
		await physics_frame
		minimum = minf(minimum, _volume(slime))
	Input.action_release("crawl")
	Input.action_release("move_right")
	Input.action_release("move_forward")
	var slide: float = start_z - slime.body_center().z
	var moved := entered and left < -0.3 and right > 0.3 and slide > 0.35
	var held := initial > 0.3 and minimum >= initial * 0.85
	print("left_m=%.3f right_m=%.3f slide_m=%.3f initial_m3=%.3f min_m3=%.3f" % [
			left, right, slide, initial, minimum])
	print("PASS_tunnel_side_motion=", moved)
	print("PASS_tunnel_side_volume=", held)
	print("wall_span_m=%.3f" % span)
	print("PASS_tunnel_side_spread=", spread)
	player.body_volume_scale = scale
	player.profiles.water.body.radius_m = radius
	_case_done(0 if moved and held and spread else 1)


func _wall_span(points: PackedVector3Array, wall_x: float) -> float:
	# Include the 29 mm point radius and the rounded transition at each end.
	var low := INF
	var high := -INF
	for point in points:
		if absf(point.x - wall_x) <= 0.06:
			low = minf(low, point.z)
			high = maxf(high, point.z)
	return maxf(0.0, high - low)


func _volume(slime: SoftBody3D) -> float:
	var points: PackedVector3Array = slime.body_surface_points()
	var center: Vector3 = slime.body_center()
	var volume := 0.0
	for i in range(0, _faces.size(), 3):
		var a := points[_faces[i]] - center
		var b := points[_faces[i + 1]] - center
		var c := points[_faces[i + 2]] - center
		volume -= a.dot(b.cross(c))
	return volume / 6.0
