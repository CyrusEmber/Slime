extends "res://tests/test_phase_three.gd"

const Post := preload("res://scripts/gen/island_outpost.gd")


## Exercise all five actual patrol loops. Narrow streets may cross a landing
## in the walled layout, but no guard should wait there or inside a wall.
func _check_routes(post: Post, residents: Array, walled: bool) -> void:
	var connected := true
	var clear_stops := true
	var nearest := INF
	var grid := post._patrol_grid
	var routes := post.PatrolRoutes.new(grid)
	var requests := []
	for resident in residents:
		var path: Array = resident.path
		if walled:
			path = path.map(post._patrol_stop)
		for i in path.size():
			var start: Vector3 = path[i]
			var end: Vector3 = path[(i + 1) % path.size()]
			if start.z >= 0:
				continue
			var cell := post._cell(start)
			clear_stops = clear_stops and not grid.is_point_solid(cell) and grid.get_point_weight_scale(cell) == 1
			if end.z >= 0:
				continue
			var route := grid.get_id_path(cell, post._cell(end))
			requests.append([cell, post._cell(end), route])
			connected = connected and not route.is_empty()
			for step in route:
				var p := grid.get_point_position(step)
				for door in post._doorways:
					var local: Vector3 = door.pose.inverse() * Vector3(p.x, 0, p.y)
					if local.z >= 0:
						nearest = minf(nearest, Vector2(local.x, maxf(local.z - 1.22, 0)).length())
	var place := "walled" if walled else "village"
	var start_us := Time.get_ticks_usec()
	for query in requests:
		var path := routes.path(query[0], query[1])
		connected = connected and path == query[2]
	var build := Time.get_ticks_usec() - start_us
	var times := [[], []]
	for cycle in 6:
		for mode in [cycle % 2, 1 - cycle % 2]:
			start_us = Time.get_ticks_usec()
			for n in 15:
				for query in requests:
					if mode:
						routes.path(query[0], query[1])
					else:
						grid.get_id_path(query[0], query[1], true)
			times[mode].append((Time.get_ticks_usec() - start_us) / (15.0 * requests.size()))
	for series in times:
		series.sort()
	_check(place + "_cache", routes.hits >= requests.size() * 90 and routes.builds == 1)
	print("NAV ", place, " requests=", requests.size(), " initial_us=", build, " hits=", routes.hits,
			" searches=", routes.searches, " raw_us=", times[0][3], " cached_us=", times[1][3])
	_check(place + "_stops", clear_stops and not post._doorways.is_empty())
	_check(place + "_patrol_connected", connected and is_finite(nearest))
	if not walled:
		# Radius of the guard and player plus contact margin on the door route.
		_check("village_landing_clear", nearest >= 0.84)


func _run() -> void:
	var entry := current_scene
	var after_hunt := entry != null
	if not entry:
		entry = _start_play()
		await _ticks(5)
	var island := entry.get_node("Islet")
	var route: Node3D = island.course
	route.camera.set_process_input(false)
	route.camera.reset_orbit()
	var camp := route.get_node("Outpost")
	_check_routes(camp, camp.people, false)
	var walled := Post.new()
	root.add_child(walled)
	walled.set_physics_process(false)
	walled._player = route.player_state
	walled._build_camp(true, 1957)
	_check_routes(walled, camp.people, true)
	walled.free()
	var cues := []
	var record := func(node): cues.append(node.get_meta(&"cue", ""))
	camp.child_entered_tree.connect(record)
	var guard: Dictionary = camp.people[0]
	var initial_laps: int = guard.laps
	await _ticks(44)
	_check("camp", camp.people.size() == 5 and guard.state == "patrol")
	_check("private_patrol", guard.body.ai.current == &"Patrol" and guard.body.ai != camp.people[1].body.ai)
	await _check_brains("residents", camp.people.map(func(person): return person.body))
	await _shot("village")
	_check("area_x5", is_equal_approx(camp.DECK_SIZE.x * camp.DECK_SIZE.z, 8.0 * 6.4 * 5))
	_check("roles", camp.people.filter(func(p): return p.bow).size() == 2)
	var player: Node3D = route.player_state
	player.water_learned = true
	var runner: Dictionary = camp.people[3]
	var archer: Dictionary = camp.people[4]
	# The hunt lasts beyond both sentries' initial waits. Start the timed
	# approaches from the same patrol stops as a fresh scene.
	if after_hunt:
		for sentry in [runner, archer]:
			sentry.body.position = sentry.path[0]
			sentry.index = 1
			sentry.wait = 1.6
			sentry.erase("target")
	var start: Vector3 = runner.body.position
	player.spawn("water", camp.global_position + Vector3(-4, 0.55, -6.1))
	await _ticks(12)
	_check("chase", runner.anim.current_animation == "Run" and runner.body.position.z > start.z
			and camp._caster.is_empty() and not camp._arrow.visible)
	_check("alert_score", runner.body.ai.current == &"Alert" and runner.body.ai.evaluate() == &"Alert")
	# A later leaf can win a preview without moving the guard or starting a cast.
	var tree: BTTask = runner.body.brain.get_bt_instance().get_root_task()
	var patrol := tree.get_child(tree.get_child_count() - 1)
	var original: float = patrol.score
	var before: Vector3 = runner.body.position
	patrol.score = 110.0
	_check("patrol_preview", runner.body.ai.evaluate() == &"Patrol" and runner.body.ai.current == &"Alert"
			and runner.body.position == before and runner.state == "alert" and camp._caster.is_empty())
	patrol.score = original
	await _ticks(24)
	_check("club_attack", camp._caster == runner and runner.anim.current_animation == "ClubAttack"
			and runner.anim.current_animation_position > 0)
	player.spawn("water", player.checkpoint)
	await _ticks(4)
	_check("cancel_club", camp._caster.is_empty() and not camp._arrow.visible)
	_check("return_score", runner.body.ai.current == &"Return")
	player.spawn("water", camp.global_position + Vector3(4, 0.55, -6.1))
	await _ticks(12)
	_check("bow_attack", camp._caster == archer and archer.anim.current_animation == "BowAttack"
			and archer.anim.current_animation_position > 0)
	player.spawn("water", player.checkpoint)
	await _ticks(4)
	_check("cancel_bow", camp._caster.is_empty() and not camp._arrow.visible)
	await _ticks(1150)
	_check("patrol", guard.laps > initial_laps and guard.state == "patrol")
	player.spawn("water", route.origin + Vector3(0, 0.55, -4.45))
	await _ticks(120)
	_check("safe_berries", camp._caster.is_empty() and not camp._arrow.visible and player.volume_ratio == 0.8)
	player.spawn("water", camp.global_position + Vector3(0, 0.55, 0.35))
	await _ticks(90)
	_check("safe_gate", camp._caster.is_empty() and not camp._arrow.visible and player.volume_ratio == 0.8)
	var yard: Vector3 = camp.global_position + Vector3(-1.05, 0.55, -1.7)
	player.spawn("water", yard)
	await _ticks(32)
	_check("alert", not camp._caster.is_empty() and player.volume_ratio == 0.8)
	await _shot("alert")
	player.spawn("water", camp.global_position + Vector3(0, 0.55, 0.35))
	await _ticks(65)
	_check("cancel", camp._caster.is_empty() and not camp._arrow.visible and player.volume_ratio == 0.8)
	player.spawn("water", yard)
	await _ticks(75)
	_check("single_hit", is_equal_approx(player.volume_ratio, 0.7))
	player.spawn("water", player.checkpoint)
	await _ticks(125)
	_check("leave", camp._caster.is_empty() and not camp._arrow.visible and not guard.sign.visible and is_equal_approx(player.volume_ratio, 0.7))
	var lap: int = guard.laps
	await _ticks(950)
	_check("return", guard.laps > lap and guard.state == "patrol")
	# Both hearth residents can see the middle of the yard. A second guard
	# must not inherit the interrupted caster's pending attack.
	player.spawn("water", camp.global_position + Vector3(0, 0.55, -2.1))
	await _ticks(12)
	var watching: Array = camp.people.filter(func(p): return p.state == "alert")
	_check("shared_attack", watching.size() >= 2 and camp._caster == watching[0])
	if not camp._caster.is_empty():
		var caster: Dictionary = camp._caster
		_check("alert_health", caster.sign.text == "!  ●●●●●●●")
		caster.body.water_hit(1, Vector3.ZERO)
		await _ticks(1)
		_check("alert_hit", caster.sign.text == "!  ●●●●●●")
		for i in 2:
			caster.body.water_hit(2, Vector3.ZERO)
		await _ticks(1)
		_check("still_attacking", caster.body.health == 2 and camp._caster == caster)
		caster.body.water_hit(2, Vector3.ZERO)
		_check("recover_preview", caster.body.ai.evaluate() == &"Recover" and caster.body.ai.current == &"Alert"
				and caster.state == "alert" and caster.body.rest == 9.0)
		await _ticks(1)
		_check("interrupted", caster.state == "rest" and camp._caster.is_empty() and not camp._arrow.visible and camp._cooldown == 0.0)
		_check("independent_scores", caster.body.ai.current == &"Recover" and watching[1].body.ai.current == &"Alert")
		_check("stagger_sound", cues.count("stagger") == 1 and not cues.has("death"))
		await _ticks(10)
		_check("new_attack", not camp._caster.is_empty() and camp._caster != caster)
		player.spawn("water", yard)
		await _ticks(72)
		_check("dodge", camp._cooldown > 0.0 and camp._caster.is_empty() and not camp._arrow.visible
				and is_equal_approx(player.volume_ratio, 0.7))
	camp.child_entered_tree.disconnect(record)
	_case_done(0 if _passed else 1)
