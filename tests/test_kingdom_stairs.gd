extends "res://tests/slime_physics_fixture.gd"

const Surface := preload("res://scripts/gen/kingdom_surface.gd")
const Kingdom := preload("res://scripts/gen/kingdom.gd")


func _run() -> void:
	var kit := Surface.new()
	kit.build(2167, true)
	var city := Kingdom.new()
	root.add_child(city)
	city.add_child(city._ground)
	city._build_solids(city._ground, kit.solid_chunks())
	city._build_solids(city._ground, Kingdom.flight_chunks(kit.ramps)).add_to_group("grip_ramps")
	city._build_solids(city._ground, Kingdom.flight_chunks(kit.stairs)).add_to_group("stair_flights")
	var profile := Profiles.load_form("water")
	await _cross_bridge(profile, kit.bridge_drop)
	await _climb(profile, Vector3(0, 3, -6.1), -9.3, Surface.DAIS)
	await _climb(profile, Vector3(1.91, 0.63, 0.15), -4.47, Surface.TERRACE)
	await _climb(profile, Vector3(16.28, 3, -8.3), -11.08, Surface.TERRACE + 1.34)
	_case_done(1 if _failed else 0)


func _cross_bridge(profile: Dictionary, drop: float) -> void:
	var foot := Vector3(0, 0.06 - drop, Surface.BRIDGE_START + Surface.BRIDGE_RUN)
	var ground := _add_floor(foot + Vector3.DOWN * 0.5, Vector3(6, 1, 6))
	var form := WaterForm.new()
	form.setup(profile, foot + Vector3(0, 0.6, 1.5), Vector3.ZERO, 1.0, {})
	root.add_child(form)
	await _ticks(90)
	Input.action_press("move_forward")
	for tick in 1200:
		await physics_frame
		if form.body_center().z < Surface.BRIDGE_START - 0.6:
			break
	Input.action_release("move_forward")
	var end := form.body_center()
	print("bridge_end=", end)
	_check(end.z < Surface.BRIDGE_START - 0.6 and end.y > 0.35, "bridge_to_gate")
	form.queue_free()
	ground.queue_free()
	await _ticks(2)


func _climb(profile: Dictionary, start: Vector3, top_z: float, top_y: float) -> void:
	var form := WaterForm.new()
	form.setup(profile, start, Vector3.ZERO, 1.0, {})
	root.add_child(form)
	var cage := form.get_node("Slime") as SoftBody3D
	var rest: PackedVector3Array = cage.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var belly := PackedInt32Array()
	for i in rest.size():
		if rest[i].y < -0.40:
			belly.append(i)
	await _ticks(90)
	for landing in [false, true]:
		var goal := top_z + 0.22 if landing else lerpf(start.z, top_z, 0.6)
		var low := INF
		var high := -INF
		var slope_ticks := 0
		Input.action_press("move_forward")
		for tick in 300:
			await physics_frame
			# Track the same particles relative to the center, excluding the entry transition.
			if cage.is_grounded() and cage._ground_hit.collider.is_in_group("stair_flights") \
					and cage._ground_hit.normal.y < 0.95:
				slope_ticks += 1
				if slope_ticks > 10:
					var offset := 0.0
					for i in belly:
						offset += cage._points[i].z - cage._center.z
					offset /= belly.size()
					low = minf(low, offset)
					high = maxf(high, offset)
			if form.body_center().z < goal:
				break
		Input.action_release("move_forward")
		print("belly_travel_m=", high - low, " slope_ticks=", slope_ticks)
		_check(high - low > 0.05, "stairs_belly_stroke")
		var release := form.body_center()
		await _ticks(30)
		var stop := form.body_center()
		var drift := 0.0
		for tick in 180:
			await physics_frame
			drift = maxf(drift, stop.distance_to(form.body_center()))
		var normal: Vector3 = cage._ground_hit.get("normal", Vector3.ZERO)
		print("stairs_x=%.2f landing=%s release=%s drift_m=%.4f" % [start.x, landing, release, drift])
		print("braking_m=", stop.distance_to(release), " min_volume=", cage.get_metrics().min_volume)
		_check(release.z < goal and stop.distance_to(release) < 0.15 and drift < 0.03
				and cage.is_grounded() and cage.get_metrics().min_volume > 0.0, "stairs_stop")
		if landing:
			_check(normal.y > 0.99 and absf(stop.y - top_y - 0.49) < 0.05, "level_landing")
		else:
			_check(normal.y > 0.7 and normal.y < 0.95, "mid_flight")
	form.queue_free()
	await _ticks(2)
