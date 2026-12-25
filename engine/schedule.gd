extends "probe.gd"


func _run() -> void:
	PhysicsServer3D.area_set_param(root.world_3d.space, PhysicsServer3D.AREA_PARAM_GRAVITY, 0.0)
	# Register the bridge last so it must merge two existing components.
	var fixture := Node3D.new()
	# Diagonal offsets overlap swept boxes without any particle penetration.
	var positions := [Vector2.ZERO, Vector2(1.5, 0), Vector2(5, 0),
			Vector2(5.75, 0.75), Vector2(0.75, 0.75), Vector2(0.75, 0.75)]
	var precision := [3, 5, 4, 6, 7, 2]
	for i in positions.size():
		var body := _make_body(-1, fixture)
		body.position = Vector3(positions[i].x, positions[i].y, 0)
		body.simulation_precision = precision[i]
		bodies.append(body)
	bodies[-1].collision_layer = GROUP_B
	bodies[-1].collision_mask = GROUP_B
	root.add_child(fixture)
	for tick in 5:
		await physics_frame
	var before := []
	for b in bodies:
		before.append(b.call("get_metrics").steps)
	var valid := true
	for tick in 12:
		await physics_frame
		var traces := []
		for i in bodies.size():
			var metrics: Dictionary = bodies[i].call("get_metrics")
			var expected: int = [7, 7, 6, 6, 7, 2][i]
			valid = valid and metrics.steps - before[i] == expected
			valid = valid and _valid_cage(metrics) and metrics.contacts == 0
			before[i] = metrics.steps
			traces.append(metrics.schedule)
		valid = valid and _check_group([traces[0], traces[1], traces[4]], 7, [[0, 2], [1, 2]])
		valid = valid and _check_group([traces[2], traces[3]], 6, [[0, 1]])
		valid = valid and _check_group([traces[5]], 2, [])
		if bodies[0].call("get_metrics").workers == 4:
			valid = valid and traces[0][2] != traces[2][2]
		if not valid:
			print("Unexpected schedules ", traces, " steps ", before)
			break
	print("SCHEDULE valid ", valid, " steps ", before)
	quit(0 if valid else 1)
