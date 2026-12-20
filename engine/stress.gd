extends "probe.gd"


func _run() -> void:
	PhysicsServer3D.area_set_param(root.world_3d.space, PhysicsServer3D.AREA_PARAM_GRAVITY, 0.0)
	var mode := args[0]
	var dense := mode == "dense"
	var count := 8 if dense or mode == "isolated" else 1
	for i in count:
		var b := _make_body(-1)
		b.position = Vector3((i - 3.5) * (0.92 if dense else 3.0), 0, 0) if count > 1 else Vector3.ZERO
		bodies.append(b)
	var barriers := []
	var platform := AnimatableBody3D.new()
	if mode == "ride":
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(3, 0.1, 3)
		platform.add_child(shape)
		platform.sync_to_physics = false
		platform.position.y = -0.55
		root.add_child(platform)
	else:
		platform.free()
	if mode == "thin":
		_barrier(Vector3(0,0,-1), Vector3(4,4,0.03))
	for warm in 12:
		await physics_frame
	var first := bodies[0]
	if dense:
		first.apply_central_impulse(Vector3.RIGHT * SPEED)
		bodies[-1].apply_central_impulse(Vector3.LEFT * SPEED)
	elif mode == "thin":
		first.apply_central_impulse(Vector3.FORWARD * SPEED)
	elif mode == "roof":
		first.call("set_stretch", 0.65, 1.0)
	var valid := true
	var times := []
	var peak := 0.0
	var minimum := INF
	var constrained := 0.0
	var hold := 0.0
	var clearance := INF
	var supported_ticks := 0
	var released := true
	var last := 0.0
	for tick in 180:
		if mode == "roof":
			if tick == 30:
				barriers.append(_barrier(Vector3.UP * 0.4, Vector3(3, 0.1, 3)))
				barriers.append(_barrier(Vector3.DOWN * 0.4, Vector3(3, 0.1, 3)))
			if tick == 40:
				first.call("set_stretch", 1.0, 1.0)
			if tick == 85:
				hold = _height(first)
				for obstacle in barriers:
					obstacle.queue_free()
		if mode == "ride":
			if tick < 60:
				platform.position.y += 0.005
			elif tick == 60:
				platform.position.x = 5
		var start := Time.get_ticks_usec()
		await physics_frame
		times.append(Time.get_ticks_usec() - start)
		var center := _center(first)
		if mode == "thin" or (mode == "ride" and tick < 60):
			for i in points.size():
				var p := first.get_point_transform(i)
				valid = valid and p.is_finite()
				var gap := p.z + 0.985 if mode == "thin" else p.y - (platform.position.y + 0.05)
				clearance = minf(clearance, gap)
		if mode == "thin":
			valid = valid and center.z > -1.0
		if mode == "ride" and custom:
			var supported: bool = first.call("get_metrics").supported
			if tick < 60:
				supported_ticks += int(supported)
			elif tick > 61:
				released = released and not supported
		if mode == "ride" and tick == 59:
			peak = center.y
		if mode == "roof":
			minimum = minf(minimum, _height(first))
			if tick > 40 and tick < 85:
				constrained = maxf(constrained, _height(first))
		last = center.x
		for i in range(1, count):
			var x := _center(bodies[i]).x
			valid = valid and x > last
			last = x
	times.sort()
	var contacts := 0
	var ratio := 1.0
	for b in bodies:
		if custom:
			var m: Dictionary = b.call("get_metrics")
			valid = valid and _valid_cage(m)
			ratio = minf(ratio, m.min_volume)
			contacts += m.contacts
			if dense:
				valid = valid and m.contacts > 0
	if mode == "roof":
		print("ROOF ", minimum, " constrained ", constrained, " hold ", hold, " recovered ", _height(first))
		valid = valid and minimum < 0.65 and constrained < 0.71 and absf(_height(first) - 0.9) < 0.02
	if mode == "ride":
		print("RIDE clearance ", clearance, " supported ticks ", supported_ticks, " released ", released)
		valid = valid and peak > 0.15 and _center(first).y > peak and clearance >= -0.001
		valid = valid and supported_ticks > 0 and released
	if mode == "thin":
		print("THIN clearance ", clearance)
		valid = valid and clearance >= -0.001 and clearance < 0.05
	print("STRESS ", mode, " valid ", valid, " contacts ", contacts, " min cell ", ratio, " support ", peak,
			" us median/p95 ", (times[89] + times[90]) / 2.0, " ", times[170])
	quit(0 if valid and ratio > 0 else 1)
