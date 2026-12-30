extends "res://tests/batch_case.gd"

const Dragon := preload("res://scripts/environment/mainland_dragon.gd")


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var entry := current_scene if current_scene else _start_play()
	for i in 20:
		await process_frame
	var island := entry.get_node("Islet")
	var dragon := island.get_node_or_null("Dragon") as Dragon
	if not dragon:
		push_error("Play entry did not generate a dragon")
		_case_done(1)
		return
	dragon.set_process(false)
	var length := dragon.route.get_baked_length()
	var clearance := INF
	var wing_clearance := INF
	for i in range(0, int(length), 5):
		var p := dragon.route.sample_baked(i)
		var side := p.direction_to(dragon.route.sample_baked(i + 2)).cross(Vector3.UP).normalized()
		clearance = minf(clearance, p.y - island.height_at(p.x, p.z))
		if i > 135 and i < length - 135:
			for sign_x in [-1.0, 1.0]:
				var end: Vector3 = p + side * 55 * sign_x
				wing_clearance = minf(wing_clearance, end.y - island.height_at(end.x, end.z))
	print("DRAGON route=", length, " roost=", dragon.roost, " clearance=", clearance, " wings=", wing_clearance)
	var ok := clearance >= 3.0 and wing_clearance > 23.0
	var native := OS.get_environment("SLIME_ECS_FLIGHT") == "1"
	ok = ok and (dragon._entity != 0) == native
	ok = ok and dragon.body.visible and not dragon.sleeper.visible
	var trails := dragon.trails
	ok = ok and trails.mesh.get_faces().size() == 256 * 3
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = dragon.body.position
	camera.make_current()
	if "--profile-flight" in OS.get_cmdline_user_args():
		var start_camera := camera.position
		ok = _profile_flight(dragon, camera, native) and ok
		camera.position = start_camera
	dragon.seek_flight(2.0)
	var flight: Vector3 = trails.get_instance_shader_parameter("flight")
	ok = ok and trails.is_visible_in_tree() and is_equal_approx(flight.y, 2.0 / Dragon.LOOP)
	dragon.seek_flight(0.0)
	var start: Vector3 = trails.get_instance_shader_parameter("flight")
	ok = ok and is_equal_approx(flight.x - start.x, Dragon.SPEED * 2)
	for metres in [600, 900, 2000, 3000]:
		camera.position = dragon.body.position + Vector3.UP * metres
		dragon.seek_flight(0.0)
		ok = ok and not dragon.wake.visible and trails.is_visible_in_tree()
		ok = ok and trails.transform.is_equal_approx(dragon.body.transform)
	camera.position = dragon.body.position + Vector3.UP * camera.far * 0.95
	dragon.seek_flight(0.0)
	var fading: Vector3 = trails.get_instance_shader_parameter("flight")
	ok = ok and fading.z > 0.0 and fading.z < 1.0
	camera.position = dragon.body.position + Vector3.UP * (camera.far + 10.0)
	dragon.seek_flight(0.0)
	ok = ok and not trails.is_visible_in_tree()
	var before := dragon.body.position
	camera.position = before - Vector3.BACK * 800
	dragon._process(1.0)
	ok = ok and not dragon.body.visible and dragon.body.position.distance_to(before) > 30.0
	camera.position = dragon.body.position + Vector3.BACK * 900
	dragon._process(1.0)
	var resumed := dragon.body.transform
	ok = ok and dragon.body.visible and trails.visible and not dragon.wake.visible
	dragon.seek_flight(2.0)
	ok = ok and dragon.body.transform.is_equal_approx(resumed)
	camera.free()
	dragon._process(length / Dragon.SPEED)
	ok = ok and dragon.resting and dragon.sleeper.visible and not trails.is_visible_in_tree()
	dragon.rest_step(Dragon.REST + 1.0, dragon.roost)
	ok = ok and dragon.alert == 1.0 and dragon.resting
	dragon.rest_step(1.0, dragon.roost + Vector3.RIGHT * 40)
	ok = ok and dragon.resting
	dragon.rest_step(2.0, dragon.roost + Vector3.RIGHT * 60)
	ok = ok and not dragon.resting and dragon.body.position.is_equal_approx(dragon.roost)
	dragon._process(5.0)
	ok = ok and dragon.body.position.distance_to(dragon.roost) > 100.0
	if native:
		ok = _flight_handoff(dragon) and ok
	if not ok:
		push_error("Dragon route or state regression")
	print("DRAGON_TEST ",ok)
	_case_done(int(not ok))


func _profile_flight(dragon: Dragon, camera: Camera3D, native: bool) -> bool:
	var start := dragon.route.sample_baked(dragon._offset)
	var dt := 1.0 / 60.0
	for distance in [0.0, 900.0, -800.0]:
		camera.position = start + Vector3.BACK * distance
		var samples := []
		for block in 18:
			dragon.seek_flight(0.0)
			var begin := Time.get_ticks_usec()
			for tick in 120:
				dragon._process(dt)
			var elapsed := Time.get_ticks_usec() - begin
			if (dragon._entity != 0) != native or dragon.body.visible != (distance >= 0.0) \
					or not dragon.body.position.is_equal_approx(dragon.route.sample_baked(dragon._offset + 2.0 * Dragon.SPEED)):
				return false
			if block >= 2:
				samples.append(elapsed)
		print("FLIGHT ", JSON.stringify([native, distance, samples]))
	return true


func _flight_handoff(dragon: Dragon) -> bool:
	var store := dragon._store
	var id := dragon._entity
	if not store or not id or store.read(id, &"flight_time") != 5.0:
		return false
	var host := dragon.get_parent()
	var previous := dragon.body.transform
	host.remove_child(dragon)
	var ok: bool = not store.alive(id) and dragon._time == 5.0
	host.add_child(dragon)
	ok = ok and dragon._entity != 0 and dragon._entity != id and dragon.body.transform == previous
	dragon._process(0.25)
	var resumed := dragon.body.position
	ok = ok and store.read(dragon._entity, &"flight_time") == 5.25
	var denied: int = store.compile_query([&"agent", &"view", &"flight_time"])
	dragon._query = denied
	id = dragon._entity
	dragon._process(0.25)
	return ok and not store.alive(id) and dragon._entity == 0 and dragon._time == 5.5 \
			and resumed.is_equal_approx(dragon.route.sample_baked(5.25 * Dragon.SPEED)) \
			and dragon.body.position.is_equal_approx(dragon.route.sample_baked(5.5 * Dragon.SPEED))
