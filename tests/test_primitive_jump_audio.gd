extends "res://tests/slime_physics_fixture.gd"

const Library := preload("res://scripts/audio/primitive_jump_audio.gd")
var _events := []


func _track(node: Node) -> void:
	if node.has_meta(&"jump_surface"):
		_events.append([node.get_meta(&"takeoff"), node.get_meta(&"jump_surface")])


func _check_landings(host: Node3D) -> void:
	var library := Library.new()
	var body := AudioStreamPlayer3D.new()
	host.add_child(body)
	var full_limit := body.max_db
	var stone := {material = &"rock", water_depth = 0.0}
	var mix_db := Library.Sounds.db("squish")
	# The controller supplies the impact gain before emitting support_sound.
	for weight: float in [0.25, 0.5, 1.0]:
		var trim_db := linear_to_db(weight)
		body.volume_db = mix_db + trim_db
		library.play(body, false, Vector3.ZERO, stone, weight, host)
		_check(is_equal_approx(body.volume_db, mix_db + trim_db - 2.0)
				and is_equal_approx(body.max_db, full_limit + trim_db), "body_land_" + str(weight))
	var count := host.get_child_count()
	body.volume_db = mix_db + linear_to_db(0.5)
	library.play(body, false, Vector3.ZERO, stone, 0.5, host)
	_check(host.get_child_count() == count
			and is_equal_approx(body.volume_db, mix_db + linear_to_db(0.5) - 16.0)
			and is_equal_approx(body.max_db, full_limit + linear_to_db(0.5) - 14.0), "quiet_rebound")
	body.volume_db = mix_db
	library.play(body, false, Vector3.ZERO, stone, 1.0, host)
	_check(is_equal_approx(body.max_db, full_limit) and host.get_child_count() == count + 1,
			"land_after_rebound")


func _run() -> void:
	var camera := Camera3D.new()
	camera.position = Vector3.BACK * 4.0
	root.add_child(camera)
	camera.make_current()
	var preview := Node3D.new()
	root.add_child(preview)
	var library := Library.new()
	var body_voice := AudioStreamPlayer3D.new()
	preview.add_child(body_voice)
	var shore := {material = &"sand", water_depth = 0.12}
	var full_limit := body_voice.max_db
	library.play(body_voice, true, Vector3.ZERO, shore, 0.2, preview)
	var light_db := body_voice.volume_db
	var light_limit := body_voice.max_db
	var light := preview.get_child(2) as AudioStreamPlayer3D
	_check(preview.get_child(1).get_meta(&"jump_surface") == &"water"
			and light.get_meta(&"jump_surface") == &"sand", "shallow_water_over_bed")
	library.play(body_voice, true, Vector3.ZERO, shore, 1.0, preview)
	var heavy := preview.get_child(4) as AudioStreamPlayer3D
	_check(heavy.volume_db > light.volume_db and heavy.pitch_scale < light.pitch_scale
			and heavy.max_distance > light.max_distance and heavy.max_distance == 18.0
			and heavy.attenuation_filter_db < 0.0, "weight_and_distance")
	var lift_range := heavy.volume_db - light.volume_db
	_check(is_equal_approx(body_voice.volume_db, Library.Sounds.db("jump") - 2.0)
			and is_equal_approx(body_voice.max_db, full_limit)
			and is_equal_approx(body_voice.volume_db - light_db, lift_range)
			and is_equal_approx(full_limit - light_limit, lift_range), "body_lift_dynamics")
	library.play(body_voice, true, Vector3.ZERO, shore, 0.2, preview)
	_check(is_equal_approx(body_voice.volume_db, light_db)
			and is_equal_approx(body_voice.max_db, light_limit), "repeat_light_lift")
	_check_landings(preview)
	preview.free()
	for material in Library.BANKS:
		var pools: Array = Library.BANKS[material]
		_check(pools.size() == 2 and pools[0] != pools[1], "actions_" + material)
		for pool: AudioStreamRandomizer in pools:
			var variants := []
			for i in pool.streams_count:
				var clip := pool.get_stream(i) as AudioStreamWAV
				if clip and not clip.stereo and clip.get_length() > 0.05 and not variants.has(clip.data):
					variants.append(clip.data)
			_check(variants.size() == 3 and pool.playback_mode == AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS,
					"variants_" + material)
	var floor_body := _add_floor(Vector3.DOWN * 0.5, Vector3(16, 1, 16))
	floor_body.set_meta(&"surface_material", &"wood")
	var form := WaterForm.new()
	form.setup(Profiles.load_form("primitive"), Vector3.UP, Vector3.ZERO, 1.0, {})
	root.add_child(form)
	await _ticks(65)
	var slime: SoftBody3D = form.get_node("Slime")
	node_added.connect(_track)
	Input.action_press("jump")
	await _ticks(12)
	slime.cancel_jump_charge()
	Input.action_release("jump")
	await _ticks(24)
	_check(_events.is_empty(), "cancelled")
	Input.action_press("jump")
	await _ticks(30)
	_check(_events.is_empty(), "charge_quiet")
	Input.action_release("jump")
	await _ticks(2)
	_check(_events == [[true, &"wood"]] and slime.get_node("JumpSound").playing, "wood_lift")
	var voice := form.get_node_or_null("SurfaceLift") as AudioStreamPlayer3D
	_check(voice != null and voice.bus == &"Action" and slime.get_node("JumpSound").bus == &"Action",
			"action_bus")
	_check(voice != null and voice.playing and absf(voice.global_position.y) < 0.01 and voice.top_level, "contact_point")
	for i in 30:
		if not form.body_is_grounded():
			break
		await _ticks(1)
	_check(not form.body_is_grounded(), "airborne")
	# Change the support while airborne to catch a stale takeoff sample.
	floor_body.set_meta(&"surface_material", &"grass")
	for i in 120:
		await _ticks(1)
		if _events.size() >= 2:
			break
	_check(_events == [[true, &"wood"], [false, &"grass"]] and slime.get_node("SquishSound").playing, "grass_land")
	await _ticks(85)
	_check(_events.size() == 2, "no_rebound_retrigger")
	_check(not form.get_children().any(func(n): return n.has_meta(&"jump_surface")), "cleanup")
	form.free()
	_events.clear()
	# Airborne input is silent until it causes a genuine launch on support.
	var buffered := WaterForm.new()
	buffered.setup(Profiles.load_form("primitive"), Vector3.UP * 2.0, Vector3.ZERO, 1.0, {})
	root.add_child(buffered)
	await _ticks(5)
	Input.action_press("jump")
	await _ticks(5)
	Input.action_release("jump")
	await _ticks(10)
	_check(_events.is_empty() and not buffered.get_node("Slime/JumpSound").playing, "silent_air_input")
	await _ticks(20)
	_check(_events.count([true, &"grass"]) == 1 and buffered.get_node("Slime/JumpSound").playing, "buffered_launch")
	buffered.free()
	_events.clear()
	var water := WaterForm.new()
	water.setup(Profiles.load_form("water"), Vector3.UP, Vector3.ZERO, 1.0, {})
	root.add_child(water)
	await _ticks(56)
	_events.clear()
	Input.action_press("jump")
	await _ticks(18)
	Input.action_release("jump")
	await _ticks(3)
	var jump := water.get_node("Slime/JumpSound") as AudioStreamPlayer3D
	_check(jump.playing and jump.stream == Library.Sounds.water_jump
			and is_equal_approx(jump.volume_db, Library.Sounds.db("water_jump"))
			and _events == [[true, &"grass"]], "water_body_and_surface")
	quit(1 if _failed else 0)
