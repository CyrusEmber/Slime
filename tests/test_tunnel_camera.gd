extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(game)
	var island := game.get_node("Islet")
	var course: Node3D = island.course
	var roof: Vector3 = course.get_node("TunnelRoof").global_position
	var camera: Camera3D = island.camera
	await physics_frame
	course.player_state.water_learned = true
	course.player_state.spawn("water", roof + Vector3(0, 0.02, 3.25))
	camera.reset_orbit()
	for tick in 60:
		await physics_frame

	# The box blocks the starting view. Only the transparent roof should be ignored.
	var start_distance := camera.global_position.distance_to(course.player.body_center())
	var previous := camera.global_position
	var max_step := 0.0
	var closest := INF
	var exited := false
	var slime := course.player.get_node("Slime") as SoftBody3D
	var counts: Array[int] = []
	var peak := 0.0
	Input.action_press("crawl")
	Input.action_press("move_forward")
	for tick in 660:
		await physics_frame
		var center: Vector3 = course.player.body_center()
		var z := center.z - roof.z
		if absf(z) < 1.85:
			closest = minf(closest, center.distance_to(camera.global_position))
			var folds := _measure_folds(slime)
			counts.append(int(folds.x))
			peak = maxf(peak, folds.y)
		max_step = maxf(max_step, previous.distance_to(camera.global_position))
		previous = camera.global_position
		if z < -3.2:
			exited = true
			break
	Input.action_release("move_forward")
	Input.action_release("crawl")
	var passed := exited and start_distance < 2.0 and is_finite(closest) and closest > 3.0 and max_step < 0.3
	print("PASS_tunnel_camera=", passed)
	print("box_distance_m=%.3f tunnel_min_m=%.3f max_step_m=%.3f" % [start_distance, closest, max_step])
	var residual := 0
	for tick in 120:
		await physics_frame
		if tick >= 90:
			residual = maxi(residual, int(_measure_folds(slime).x))
	counts.sort()
	var median := counts[counts.size() / 2] if not counts.is_empty() else -1
	var recovered: bool = (slime._hinges.size() == 1920 and median >= 0 and median <= 2
			and peak < deg_to_rad(150.0) and residual == 0)
	print("tunnel_ticks=%d peak_deg=%.2f sharp_median=%d sharp_peak=%s residual=%d" % [
			counts.size(), rad_to_deg(peak), median, counts.max(), residual])
	print("PASS_tunnel_folds=", recovered)
	quit(0 if passed and recovered else 1)


func _measure_folds(slime: SoftBody3D) -> Vector2:
	var points: PackedVector3Array = slime.body_surface_points()
	var sharp := 0
	var peak := 0.0
	for h: Vector4i in slime._hinges:
		var a := points[h.x]
		var edge := points[h.y] - a
		var normal := (points[h.z] - a).cross(edge)
		var opposite := points[h.w] - a
		if normal.dot(opposite) > 0.0:
			var angle := normal.angle_to(edge.cross(opposite))
			peak = maxf(peak, angle)
			if angle > PI * 0.5:
				sharp += 1
	return Vector2(sharp, peak)
