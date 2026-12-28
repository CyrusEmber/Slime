extends "res://tests/test_guard_contact.gd"

var _yard: Vector3
var _guard: Node


func _check_patch() -> void:
	var patch := preload("res://scripts/slime_forms/impact_burst.gd").ContactPatch.new()
	patch.axis = Vector3.RIGHT
	patch.sample(PackedVector3Array([Vector3.RIGHT, Vector3.UP]), Vector3.ZERO, 1.0, 0.1)
	var center := Vector3(5, 1, -2)
	patch.sample(PackedVector3Array([center + Vector3.UP, center + Vector3.LEFT]), center, 1.0, 0.1)
	_check("patch_tracks_rotation", patch.axis.is_equal_approx(Vector3.UP))
	_check("no_rigid_spray", is_zero_approx(patch.speed) and is_zero_approx(patch.compression))
	patch.sample(PackedVector3Array([center + Vector3.UP * 0.9, center]), center, 1.0, 0.1)
	_check("local_dent", is_equal_approx(patch.compression, 0.1) and is_equal_approx(patch.speed, -1.0))
	patch.sample(PackedVector3Array([center + Vector3.UP, center]), center, 1.0, 0.1)
	_check("local_release", is_equal_approx(patch.speed, 1.0))


func _button(down: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_MIDDLE
	click.pressed = down
	root.push_input(click, true)


func _begin(actor: Dictionary, distance: float) -> void:
	await _start(actor, _yard, distance)
	player.spawn("primitive", _yard + Vector3(0, 0.55, distance))
	await _ticks(12)
	_button(true)


func _height() -> float:
	return player.body.body_extent(Vector3.UP) + player.body.body_extent(Vector3.DOWN)


func _club(actor: Dictionary, release: int, loss: float, label: String) -> void:
	var before: float = player.volume_ratio
	await _begin(actor, 1.25)
	var braced := 0.0
	if label == "on_contact":
		await _ticks(32)
		braced = _height()
		var yaw: float = player.body.get_node("Slime").face_yaw
		var toward: Vector3 = actor.body.global_position - player.body.body_center()
		_check("face_club", Vector3(sin(yaw), 0, cos(yaw)).dot(toward.normalized()) > 0.9)
		await _ticks(release - 44)
	else:
		await _ticks(release - 12)
	_button(false)
	if label == "on_contact":
		var struck := _height()
		var strike: float = actor.anim.current_animation_position
		await _ticks(1)
		var slime: SoftBody3D = player.body.get_node("Slime")
		var points: PackedVector3Array = slime.body_surface_points()
		var material: ShaderMaterial = player.body.body_surface_material()
		var burst: Node3D = _guard._colony.resources.feedback.get_child(0)
		var pose: float = actor.anim.current_animation_position
		var at: Vector3 = actor.body.global_position
		var clock: float = camp._time
		var rest: float = camp.people[0].body.rest
		# An arrow already in flight belongs to neither participant.
		var tip := _yard + Vector3.UP * 3.0
		camp._arrow.global_position = tip
		camp._flight = Vector3.RIGHT * 6.0
		camp._flight_left = 0.1
		camp._arrow.show()
		for i in 3:
			await _ticks(1)
			_check("held_surface", points == slime.body_surface_points())
			_check("held_guard", actor.body.global_position == at and actor.anim.current_animation_position == pose)
		_check("world_continues", camp._time > clock and Engine.time_scale == 1.0)
		_check("bystander_continues", camp.people[0].body.rest < rest)
		_check("arrow_continues", camp._arrow.visible and camp._arrow.global_position.x > tip.x + 0.2)
		var held: Vector3 = material.get_shader_parameter("impact_response")
		_check("no_release_in_hit_stop", is_zero_approx(held.y) and burst._release_time < 0.0)
		for i in 4:
			await _ticks(1)
			struck = minf(struck, _height())
		var pushed: Vector3 = material.get_shader_parameter("impact_response")
		_check("compression_from_cage", pushed.x > held.x and pushed.y < 0.0)
		await _ticks(6)
		_check("spray_after_release", burst._release_time > 0.0 and burst._drops.visible_instance_count > burst._release_start)
		_check("club_recoils", actor.anim.current_animation_position < strike)
		print("GUARD heights=", [braced, struck, _height()])
		_check("guard_squash_and_release", braced - struck > 0.08 and _height() - struck > 0.15)
		await _ticks(68 - release)
	else:
		await _ticks(82 - release)
	var actual: float = before - player.volume_ratio
	print(label, " loss=", actual, " recoil=", _yard.z - actor.body.global_position.z)
	_check(label, is_equal_approx(actual, loss))
	if loss == 0.0:
		_check(label + "_recoil", actor.body.global_position.z < _yard.z - 0.15)
	await _ticks(23)


func _run() -> void:
	_check_patch()
	var entry := current_scene if current_scene else _start_play()
	await _ticks(6)
	var route: Node3D = entry.get_node("Islet").course
	route.camera.set_process_input(false)
	route.camera.reset_orbit()
	player = route.player_state
	var initial: float = player.volume_ratio
	_check("guard_start_volume", is_equal_approx(initial, 0.8))
	player.water_learned = true
	camp = route.get_node("Outpost")
	_guard = route.resources.guard
	var cues := []
	var track := func(node: Node): cues.append(node.get_meta(&"cue", ""))
	_guard.child_entered_tree.connect(track)
	route.get_node("CourseAudio/Impacts").child_entered_tree.connect(track)
	_yard = camp.global_position + Vector3(-4, 0, -7)
	for person in camp.people:
		person.body.rest = 30.0
	var runner: Dictionary = camp.people[3]
	var bow: Dictionary = camp.people[4]
	var contacts := []
	var effects := []
	route.resources.feedback.child_entered_tree.connect(func(burst): effects.append(burst.kind))
	route.resources.feedback.hit.connect(func(kind, source, _target, point, _direction, _magnitude):
		if kind == &"counter":
			contacts.append(point.distance_to(source.body_center())))
	await _club(runner, 54, 0.0, "on_contact")
	_check("counter_only", effects == [&"counter"])
	_check("club_surface_contact", contacts.size() == 1 and contacts[0] > 0.1)
	_check("counter_sound", cues.count("guard_brace") == 1 and cues.count("guard_release") == 1
			and not cues.has("guard_block"))
	await _club(runner, 72, 0.04, "held")
	_check("held_block_only", effects == [&"counter", &"block"])
	_check("block_sound", cues.count("guard_block") == 1 and cues.count("guard_release") == 1)
	await _club(runner, 30, 0.10, "too_early")
	_check("early_release_hurt", effects == [&"counter", &"block", &"hurt"])
	effects.clear()
	_check("no_false_counter", contacts.size() == 1)
	runner.body.rest = 30.0
	await _begin(bow, 2.85)
	await _release()
	for i in 45:
		await _ticks(1)
		if _guard._pending > 0:
			break
	_check("arrow_contact", _guard._pending > 0)
	_check("no_premature_block", effects.is_empty())
	_button(false)
	await _ticks(2)
	_check("arrow_counter_only", effects == [&"arrow_counter"])
	_check("arrow_returned", camp._reflected and camp._arrow.visible)
	_check("arrow_sound", cues.count("guard_release") == 2)
	_check("arrow_counter_feedback", route.camera.shake.is_processing()
			and not route.resources.feedback.is_stopped(player.body.get_node("Slime"))
			and not route.resources.feedback.is_stopped(camp._arrow))
	await _ticks(40)
	_check("arrow_hits_archer", bow.body.health == 6 and not camp._arrow.visible
			and is_equal_approx(player.volume_ratio, initial - 0.14))

	player.spawn("primitive", player.checkpoint)
	await _ticks(20)
	var counters := []
	var reflect := func(strength: float): counters.append(strength)
	_button(true)
	await _ticks(15)
	_button(false)
	await _ticks(2)
	route.resources.receive_attack(0.10, Vector3.BACK, reflect)
	route.resources.receive_attack(0.10, Vector3.BACK, reflect)
	await _ticks(5)
	_check("single_use", counters.size() == 1 and counters.front() < 1.0
			and is_equal_approx(player.volume_ratio, initial - 0.24))
	_check("second_hit_hurts", effects == [&"arrow_counter", &"hurt"])
	var injured: ShaderMaterial = player.body.body_surface_material()
	_check("dent_survives_resize", injured.get_shader_parameter("impact_profile") == Vector4(0, 0, 1, 0))
	effects.clear()
	_button(true)
	await _ticks(30)
	_check("dent_clears", injured.get_shader_parameter("impact_profile") == Vector4.ZERO)
	route.resources.take_damage(0.05)
	await _ticks(6)
	_check("unrelated_damage", is_equal_approx(player.volume_ratio, initial - 0.29))
	_check("held_after_resize", player.body.get_node("Slime").guarding)
	player.spawn("water", player.checkpoint)
	_button(false)
	route.resources.receive_attack(0.1, Vector3.BACK, reflect)
	await _ticks(6)
	_check("no_form_leak", counters.size() == 1 and is_equal_approx(player.volume_ratio, initial - 0.39))
	_check("no_environment_or_water_burst", effects.is_empty())
	player.spawn("primitive", player.checkpoint)
	await _ticks(10)
	_button(true)
	await _ticks(16)
	await _key(KEY_TAB)
	_button(false)
	await _ticks(3)
	_check("menu_cancels_guard", not player.body.get_node("Slime").guarding and _guard._release_left == 0.0)
	await _key(KEY_TAB)
	var rooms: Node3D = route.colony.kingdom.encounters
	var spider: Dictionary = rooms.actors[4]
	player.spawn("primitive", rooms._sites.cellar + Vector3(-0.44, 0.5, 1.48))
	await _ticks(2)
	_button(true)
	for i in 70:
		await _ticks(1)
		if _guard._pending > 0:
			break
	var at: Vector3 = spider.node.global_position
	_check("bite_contact", _guard._pending > 0.0)
	_button(false)
	await _ticks(8)
	_check("bite_reflected", is_equal_approx(player.volume_ratio, initial - 0.39)
			and spider.state == "recoil" and spider.node.global_position.distance_to(at) > 0.05)
	player.spawn("primitive", player.checkpoint)
	await _ticks(24)
	effects.clear()
	_button(true)
	await _ticks(15)
	var first: Vector3 = player.body.body_center() + Vector3.FORWARD * 0.5
	var second := first + Vector3.RIGHT * 0.3
	route.resources.receive_attack(0.10, Vector3.BACK, reflect, first)
	_check("hold_for_decision", effects.is_empty())
	route.resources.receive_attack(0.10, Vector3.LEFT, reflect, second)
	var feedback: Node = route.resources.feedback
	_check("overlap_immediate", effects == [&"block"] and feedback.get_child(0).global_position == second)
	await _ticks(8)
	_check("overlap_keeps_first_contact", effects == [&"block", &"block"]
			and feedback.get_child(1).global_position == first and is_equal_approx(player.volume_ratio, initial - 0.47))
	var braced: ShaderMaterial = player.body.body_surface_material()
	_check("brace_survives_resize", braced.get_shader_parameter("impact_profile") == Vector4(0, 1, 0, 0))
	_check("guard_wave_after_resize", is_equal_approx(braced.get_shader_parameter("impact_wave"),
			player.body.get_node("Slime").ground_motion.guard_wave))
	_check("no_guard_spray", feedback.get_child(1).get_child_count() == 0)
	_button(false)
	player.spawn("primitive", player.checkpoint)
	_check("spawn_resets_impact", player.body.body_surface_material().get_shader_parameter("impact_profile") == Vector4.ZERO)
	_case_done(0 if _passed else 1)
