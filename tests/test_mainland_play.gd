extends SceneTree

const Entry := preload("res://scenes/play_test.tscn")
const Rules := preload("res://scripts/gen/poi_regions.gd")
const Provider := preload("res://tests/mainland_provider.gd")
const DRAIN_Z := preload("res://scripts/pcg/valley_field.gd").NEST_DRAIN_Z

var island: Node3D
var body: Node3D
var frame: Transform3D
var passed := true
var closest := INF


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		passed = false
		push_error(label)


func _run() -> void:
	var capture := OS.get_cmdline_user_args().find("--lip")
	if capture >= 0:
		RenderingServer.render_loop_enabled = false
	seed(2485)
	var entry := Entry.instantiate()
	island = entry.get_node("Islet")
	var plan := Rules.new()
	_check(plan.read_file(Rules.WORLD), "world")
	var data := plan.draft()
	data.valley.mode = "mainland"
	if "--shoal" in OS.get_cmdline_user_args():
		data.valley.terrain_seed = 76
	_check(plan.parse(data), "mainland mode")
	if "--real" not in OS.get_cmdline_user_args():
		plan.valley.mainland.provider = Provider
	island.pcg_plan = plan
	island.playable = true
	island.weather_seed_override = 2485
	root.add_child(entry)
	current_scene = entry
	if not island.opening.layer:
		push_error(plan.valley.mainland.error)
		quit(1)
		return
	frame = plan.valley.mainland.cave.frame
	body = island.course.player_state.body
	for tick in 16:
		await physics_frame
	_check(not island.opening.responded and _local().z > 5, "sheltered start")
	var view: Camera3D = island.camera
	var screen_y := view.unproject_position(body.body_center()).y / view.get_viewport().get_visible_rect().size.y
	print("OPENING player_y=", screen_y, " fov=", view.fov)
	_check(screen_y > 0.68 and screen_y < 0.86, "vessel below the stair opening")
	var follow_fov: float = view._opening_fov
	print("CAVE ", frame, " start=", _local(), " camera=", frame.affine_inverse() * island.camera.global_position)
	var backwards := "--backwards" in OS.get_cmdline_user_args()
	if backwards:
		island.camera._orbit_yaw += PI
	if await _walk(Vector2(0, -22)):
		if capture >= 0:
			var daylight := "--daylight" in OS.get_cmdline_user_args()
			var nightfall := "--nightfall" in OS.get_cmdline_user_args()
			if daylight:
				island.set_weather("sunset")
			RenderingServer.render_loop_enabled = true
			for i in 48:
				if daylight:
					island.weather.set_review_hour(12.0 + 6.0 * smoothstep(8, 39, i))
				if nightfall:
					if i == 10:
						island.set_weather("sunset")
					island.weather.set_review_hour(18.0 + 6.0 * smoothstep(16, 42, i))
				await RenderingServer.frame_post_draw
				var file := OS.get_cmdline_user_args()[capture + 1] + "/%03d.png" % i
				_check(root.get_texture().get_image().save_png(file) == OK, "lip frame")
			if nightfall:
				# Hold the old 45-degree midnight bearing even after removing the moon.
				var sky := Camera3D.new()
				root.add_child(sky)
				sky.global_position = island.camera.global_position
				sky.fov = 38
				sky.look_at(sky.global_position + Vector3.UP - frame.basis.x)
				sky.make_current()
				for tick in 4:
					await RenderingServer.frame_post_draw
				var sky_file := OS.get_cmdline_user_args()[capture + 1] + "/sky.png"
				_check(root.get_texture().get_image().save_png(sky_file) == OK, "midnight sky")
				sky.free()
			print("LIP_CAPTURE ", island.weather.hour(), " direction=", island._weather_rig.sun_direction())
			unload_current_scene()
			for tick in 5:
				await process_frame
			quit(0 if passed else 1)
			return
		for tick in 24:
			await physics_frame
		print("LIP ", _local(), " camera=", island.camera.global_position, " core=", body.body_surface_material().get_shader_parameter("cargo_sphere"))
		if "--real" in OS.get_cmdline_user_args():
			var west := -frame.basis.z
			var light: Vector3 = island._weather_rig.sun_direction()
			print("SUN hour=", island.weather.hour(), " west=", west, " light=", light, " eye=", island.camera.global_position,
					" celestial=", island.opening.layer._effects.orb.global_position)
			_check(Vector2(west.x, west.z).dot(Vector2(light.x, light.z).normalized()) > 0.999
					and light.y > 0.0, "evening sun above capital")
		if backwards:
			_check(not island.opening.responded, "backwards exit")
			island.camera._orbit_yaw -= PI
			for tick in 30:
				await physics_frame
		_check(island.opening.responded, "outgoing follow view")
		_check(is_equal_approx(view.fov, follow_fov), "normal field of view outside")
		var bush := await _harvest_verge()
		_check(await _walk(Vector2(0, 7)), "return to nest")
		_check(is_equal_approx(view.fov, follow_fov), "no opening zoom on return")
		if not bush.is_empty():
			for tick in ceili(bush.wait * Engine.physics_ticks_per_second) + 2:
				await physics_frame
			_check(bush.items.size() == 1 and bush.items[0] in island.course.resources.loose,
					"one replacement fruit after return")
		_check(closest > 1.0, "camera clearance")
		if island.opening.layer is Provider:
			_check(island.opening.layer.responses == 1 and island.opening.layer.builds == 1, "one call")
	print("CAVE clearance=", closest, " end=", _local())
	if passed:
		await _loop()
	if passed:
		await _water_revisit()
	unload_current_scene()
	for tick in 5:
		await process_frame
	print("PASS_MAINLAND_PLAY=", passed)
	quit(0 if passed else 1)


func _harvest_verge() -> Dictionary:
	var bag = island.course.resources
	var bush := {}
	var distance := 12.0
	for plot: Dictionary in island.course.colony.garden.crops.plots:
		var d: float = body.body_center().distance_to(plot.at)
		if plot.primary == "berry" and d < distance:
			bush = plot
			distance = d
	_check(not bush.is_empty() and bush.items.size() == 1, "ripe fruit at the opening fork")
	if not passed:
		return {}
	var local: Vector3 = frame.affine_inverse() * bush.at
	if not await _walk(Vector2(local.x, local.z)):
		return {}
	var fruit: RigidBody3D = bush.items[0]
	Input.action_press("cargo_collect")
	for tick in 2:
		await physics_frame
	Input.action_release("cargo_collect")
	for tick in 2:
		await physics_frame
	_check(fruit in bag.carried and fruit not in bag.loose and bush.items.is_empty() and bush.wait > 0,
			"pick the roadside berry into the bag and start regrowth")
	return bush


func _loop() -> void:
	# From inside the vessel, push into the intact back before leaving
	# through the fracture. The camera should stay behind the glass.
	var back: Vector3 = island.camera.movement_basis().inverse() * frame.basis.z
	var action := "move_back" if back.z > 0 else "move_forward"
	Input.action_press(action)
	for tick in 90:
		await physics_frame
	Input.action_release(action)
	_check(_local().z > 7.35 and _local().z < 8.25, "intact glass stops the slime")
	_check(await _walk(Vector2(0, 5)), "leave through broken glass")
	for goal in [Vector2(4.45, 5), Vector2(4.45, -3), Vector2(0, -3), Vector2(0, 5)]:
		if not await _walk(goal):
			return
	# Push against the locked drain before eating gel or acquiring Water.
	if not await _walk(Vector2(4.6, DRAIN_Z)):
		return
	var direction: Vector3 = island.camera.movement_basis().inverse() * frame.basis.x
	Input.action_press("crawl")
	for pair in [["move_right", direction.x], ["move_left", -direction.x]]:
		if pair[1] > 0.01:
			Input.action_press(pair[0], pair[1])
	for tick in 90:
		await physics_frame
	Input.action_release("move_right")
	Input.action_release("move_left")
	Input.action_release("crawl")
	_check(_local().x > 4.8 and _local().x < 6.3, "primitive cannot pass the gate")


func _water_revisit() -> void:
	var state = island.course.player_state
	var bag = island.course.resources
	if not await _walk(Vector2(-1.2, 5)):
		return
	for i in 12:
		await physics_frame
	print("HARVEST ", _local(), " reach=", bag.settings.reach_m)
	_check(bag.eat_resource() and state.gel_time_left > 0, "eat reachable gel")
	_check(bag.collect_nearest() and not bag.select_items({"berry": 1}).is_empty(), "collect berry")
	if not await _walk(Vector2(-3.8, 4)):
		return
	for i in 125:
		await physics_frame
	print("WATER at=", _local(), " amount=", state.water_amount, " digestion=", state.gel_time_left)
	_check(state.water_amount >= 50.0 and not state.request_form("water"), "no evolution at the shore")
	# Exercise the drain with an already learned body. Station acquisition is covered at the den.
	state.water_learned = true
	_check(state.debug_form("water"), "prepare water for return trip")
	for i in 8:
		await physics_frame
	body = state.body
	_check(state.form_id == "water", "water revisit")
	if not await _walk(Vector2(4.6, DRAIN_Z)):
		return
	Input.action_press("crawl")
	if await _walk(Vector2(8.2, DRAIN_Z)):
		_check(await _walk(Vector2(4, DRAIN_Z)), "return through the drain")
	Input.action_release("crawl")
	print("REVISIT ", _local(), " form=", state.form_id)


func _local() -> Vector3:
	return frame.affine_inverse() * body.body_center()


func _walk(goal: Vector2) -> bool:
	for tick in 1800:
		await physics_frame
		if not is_instance_valid(body) or body != island.course.player_state.body:
			_check(false, "lost primitive")
			return false
		closest = minf(closest, island.camera.global_position.distance_to(body.body_center()))
		var pos := _local()
		var delta := goal - Vector2(pos.x, pos.z)
		if delta.length() < 0.32:
			for action in ["move_forward", "move_back", "move_left", "move_right"]:
				Input.action_release(action)
			return true
		var direction: Vector3 = island.camera.movement_basis().inverse() * frame.basis * Vector3(delta.x, 0, delta.y).normalized()
		for pair in [["move_forward", -direction.z], ["move_back", direction.z], ["move_left", -direction.x], ["move_right", direction.x]]:
			if pair[1] > 0.01:
				Input.action_press(pair[0], pair[1])
			else:
				Input.action_release(pair[0])
	_check(false, "stuck at %s walking to %s" % [_local(), goal])
	return false
