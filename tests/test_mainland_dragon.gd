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
	ok = ok and dragon.body.visible and not dragon.sleeper.visible
	var trails := dragon.trails
	ok = ok and trails.mesh.get_faces().size() == 256 * 3
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = dragon.body.position
	camera.make_current()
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
	if not ok:
		push_error("Dragon route or state regression")
	print("DRAGON_TEST ",ok)
	_case_done(int(not ok))
