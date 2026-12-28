extends SceneTree

var _player: Node3D
var _rooms: Node3D
var _passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		push_error(detail)
		_passed = false


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _run() -> void:
	change_scene_to_file("res://scenes/pcg_test.tscn")
	await scene_changed
	_rooms = current_scene.get_node("Kingdom6/Encounters")
	_player = current_scene.course.player_state
	_player.water_learned = true
	_check(_rooms.actors.size() == 6 and _rooms.gates.size() == 3, "Generated inhabitants and obstacles")
	var drain: Vector3 = _rooms._sites.drain
	var cellar: Vector3 = _rooms._sites.cellar
	var prison: Vector3 = _rooms._sites.prison
	var guard: Dictionary = _rooms.actors[5]
	var weather: Node = _rooms._bag.terrain.weather
	weather.set_review_hour(1.85)
	await _ticks(125)
	_check(guard.night.asleep and guard.node.global_position.distance_to(guard.home) > 0.9,
			"Night guard reaches the bunk outside the cell")
	var chest: Vector3 = _rooms.to_global(guard.night.bed * Vector3(0, 0.85, 0))
	var combat := current_scene.course.get_node("WaterCombat") as Node3D
	var hit: Dictionary = combat._trace(chest + Vector3.UP * 0.48, chest)
	_check(hit.get("collider") == guard.node, "Prison guard can be hit on the bunk")
	if hit.get("collider") == guard.node:
		hit.collider.water_hit(1, Vector3.DOWN)
	await _ticks(6)
	_check(not guard.night.asleep and guard.state == "return", "A distant hit wakes the guard")
	await _ticks(225)
	_check(guard.night.asleep, "Guard settles again without sight of an intruder")
	_player.spawn("stone", guard.node.global_position + Vector3(0.8, 0.6, 0))
	await _ticks(6)
	_check(not guard.night.asleep and guard.state == "flee", "An intruder wakes the guard")
	weather.set_review_hour(9.0)
	# Approach the spider on the cask side of the web, then swap during windup.
	var point := cellar + Vector3(-0.44, 0.5, 1.48)
	var spider: Dictionary = _rooms.actors[4]
	_player.spawn("water", point)
	await _ticks(9)
	_check(spider.windup > 0, "Spider winds up against water")
	var before: float = _player.volume_ratio
	_player.spawn("fire", point)
	await _ticks(22)
	_check(spider.state == "flee" and spider.windup == 0 and is_equal_approx(before, _player.volume_ratio),
			"Fire interrupts the pending hit")
	_player.spawn("water", point + Vector3.UP * 0.62)
	await _ticks(45)
	_check(is_equal_approx(before - _player.volume_ratio, 0.08), "Water takes the stronger bite")
	_check(_rooms.cleared.is_empty(), "Wrong form did not clear the web")
	_rooms._bag.respawn(false)
	await _ticks(90)
	await _travel("water", drain, -3.35, 365)
	_check(_rooms.cleared.has("drain") and _player.body.body_center().z > drain.z, "Crawl under the sluice")
	await _travel("fire", cellar, 2.6, 165)
	_check(_rooms.cleared.has("cellar") and _player.body.body_center().z < cellar.z, "Burn through the web")
	await _travel("stone", prison, -1.8, 115)
	_check(_rooms.gates.has("prison"), "A slow touch cannot break the door")
	await _travel("stone", prison, -7.55, 260)
	_check(_rooms.gates.is_empty() and _rooms.cleared.size() == 3 and _player.body.body_center().z > prison.z,
			"Ram the door and enter the cell")
	print("PASS_DEPTHS_ENCOUNTERS=", _passed)
	unload_current_scene()
	await _ticks(30)
	quit(0 if _passed else 1)


func _travel(id: String, target: Vector3, offset: float, duration: int) -> void:
	_player.spawn(id, target + Vector3(0, 0.62, offset))
	# Movement follows the camera, including after returning to the gate checkpoint.
	current_scene.camera.arrive(_player.body.body_center(), target)
	await _ticks(20)
	Input.action_press("move_forward")
	if id == "water":
		Input.action_press("crawl")
	elif id == "fire":
		Input.action_press("roll")
	var fled := false
	var first_burn := -1
	var cleared_at := -1
	for i in duration:
		await physics_frame
		if id == "fire" and cleared_at < 0:
			if first_burn < 0 and _rooms._burn > 0.0:
				first_burn = i
			if _rooms.cleared.has("cellar"):
				cleared_at = i
		for actor in _rooms.actors:
			if actor.fear == id and actor.state == "flee":
				fled = true
	Input.action_release("move_forward")
	Input.action_release("roll")
	Input.action_release("crawl")
	if id == "fire":
		var burn_ticks := cleared_at - first_burn + 1
		print("Web contact tick=", first_burn, " clear tick=", cleared_at)
		_check(first_burn >= 0 and cleared_at >= first_burn
				and burn_ticks >= ceili(0.5 * Engine.physics_ticks_per_second), "Half-second web burn")
	_check(fled, "No retreat from " + id)
