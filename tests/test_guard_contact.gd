extends "res://tests/test_phase_three.gd"

var camp: Node3D
var player: Node3D


func _run() -> void:
	var entry := current_scene
	if not entry:
		entry = _start_play()
		await _ticks(6)
	var route: Node3D = entry.get_node("Islet").course
	camp = route.get_node("Outpost")
	var cues := []
	var record := func(node): cues.append(node.get_meta(&"cue", ""))
	camp.child_entered_tree.connect(record)
	route.resources.child_entered_tree.connect(record)
	player = route.player_state
	player.water_learned = true
	var yard := camp.global_position + Vector3(-4, 0, -7)
	# Isolate one actor on the open street. Keep its real BT and skinned clip.
	for person in camp.people:
		_check("guard_phase", person.body.lod.phase_family == &"guard"
				and (person.body.lod._binding != null) == (OS.get_environment("SLIME_ECS_ACTOR_PHASE") == "guard"))
		person.body.rest = 30.0
	var runner: Dictionary = camp.people[3]
	var archer: Dictionary = camp.people[4]
	await _start(runner, yard, 1.25)
	await _ticks(2)
	# Simulate hits at the 0.4 s whip interval (frames 2, 26, 50).
	runner.body.water_hit(2, Vector3.ZERO)
	await _ticks(24)
	runner.body.water_hit(2, Vector3.ZERO)
	await _ticks(8)
	_check("raised_club_safe", camp._caster == runner and player.volume_ratio == 0.8)
	await _ticks(16)
	runner.body.water_hit(2, Vector3.ZERO)
	_check("survives_three_whips", runner.body.health == 1 and camp._caster == runner
			and player.volume_ratio == 0.8)
	await _ticks(21)
	_check("club_hits_once", is_equal_approx(player.volume_ratio, 0.7))
	await _start(runner, yard, 1.25)
	await _ticks(34)
	player.spawn("water", yard + Vector3(1.1, 0.55, 1.25))
	await _ticks(45)
	_check("swing_miss", camp._cooldown > 0 and is_equal_approx(player.volume_ratio, 0.7))
	_check("club_sound", cues.count("hurt") == 1)
	runner.body.rest = 30.0
	await _start(archer, yard, 2.85)
	await _release()
	var tip: Vector3 = camp._arrow.global_position
	await _ticks(4)
	_check("free_flight", camp._arrow.visible and camp._arrow.global_position.distance_to(tip) > 0.3
			and is_equal_approx(player.volume_ratio, 0.7))
	player.spawn("water", yard + Vector3(1.25, 0.55, 2.85))
	await _ticks(38)
	_check("dodge_after_release", not camp._arrow.visible and is_equal_approx(player.volume_ratio, 0.7))
	await _start(archer, yard, 2.85)
	await _release()
	archer.body.rest = 30.0
	await _ticks(35)
	_check("arrow_hits_once", not camp._arrow.visible and is_equal_approx(player.volume_ratio, 0.6))
	_check("arrow_sound", cues.count("arrow") == 2 and cues.count("hurt") == 2)
	_check("draw_sound", cues.count("bow_draw") == 2)
	# A single long physics step crosses a house before reaching the player.
	var lane := camp.global_position + Vector3(-6.45, 0.45, -9.2)
	player.spawn("water", lane + Vector3.BACK * 3.8)
	await _ticks(5)
	camp._arrow.global_position = lane
	camp._arrow.show()
	camp._flight = Vector3.BACK * 7.5
	camp._flight_left = 1.0
	camp._advance_arrow(0.6)
	await _ticks(3)
	_check("wall_first", not camp._arrow.visible and is_equal_approx(player.volume_ratio, 0.6))
	camp.child_entered_tree.disconnect(record)
	route.resources.child_entered_tree.disconnect(record)
	await _neutral_guard(entry.get_node("Islet"))
	_case_done(0 if _passed else 1)


func _neutral_guard(island: Node3D) -> void:
	var watch: Node3D = island.valley_region.places[7].get_node("DailyLife").guard
	var sentry: Area3D = watch.people[0].body
	island.weather.set_review_hour(12.0)
	island.course.camera.reset_orbit()
	await _ticks(6)
	player.spawn("water", sentry.global_position + Vector3(0, 0.54, 1.6))
	await _ticks(30)
	_check("neutral_meal", watch.alarm == 0 and sentry.ai.current == &"Break")
	var event := InputEventAction.new()
	event.action = &"water_whip"
	event.pressed = true
	root.push_input(event, true)
	await _ticks(28)
	_check("first_whip", sentry.health == sentry.MAX_HEALTH - 2 and watch.alarm > 0
			and sentry.ai.current == &"Alert")
	event.pressed = false
	root.push_input(event, true)
	watch.alarm = 0.0
	sentry.health = sentry.MAX_HEALTH
	island.weather.set_review_hour(-1.0)


func _start(actor: Dictionary, at: Vector3, distance: float) -> void:
	player.spawn("water", player.checkpoint)
	await _ticks(5)
	camp._cooldown = 0.0
	actor.body.rest = 0.0
	actor.body.scale = Vector3.ONE
	actor.body.global_position = at
	actor.wait = 1.0
	player.spawn("water", at + Vector3(0, 0.55, distance))


func _release() -> void:
	for i in 65:
		await _ticks(1)
		if camp._flight_left > 0:
			break
	_check("released", camp._flight_left > 0 and camp._caster.is_empty())
