extends SceneTree

var _player: Node3D
var _rooms: Node3D
var _passed := true


class AttackSink extends Node3D:
	var guard: Node3D
	var hits: Array[float] = []

	func receive_attack(amount: float, _incoming: Vector3, _repel: Callable) -> void:
		hits.append(amount)


## Exercise the real hunt and cancellation code without taking health from
## the route player or changing the live inhabitants' cooldowns.
func _attack_windows() -> void:
	var controller := preload("res://scripts/gen/depths_encounters.gd").new()
	var sink := AttackSink.new()
	controller._bag = sink
	var step := 1.0 / Engine.physics_ticks_per_second
	for original: Dictionary in _rooms.actors:
		controller.actors.append(original.duplicate())
	for actor in controller.actors:
		controller._center = actor.node.global_position + Vector3.RIGHT * 0.2
		for advantage in [false, true]:
			controller.form = actor.prey if advantage else ("fire" if actor.prey == "primitive" else "primitive")
			var duration := 0.24 if advantage else 0.48
			var first := ceili(duration / step)
			sink.hits.clear()
			controller._cooldown = 0.0
			actor.windup = 0.0
			for tick in first - 1:
				controller.hunt(actor, step)
			_check(sink.hits.is_empty() and actor.windup > 0, "No early hit")
			var form := controller.form
			controller._changed("water" if form != "water" else "fire", _player.body)
			_check(actor.windup == 0.0 and sink.hits.is_empty(), "Change cancels the last windup step")
			controller.form = form
			for tick in first:
				controller.hunt(actor, step)
				_check(sink.hits.size() == int(tick == first - 1), "First eligible hit only")
			_check(sink.hits == [0.08 if advantage else 0.04] and actor.windup == 0.0
					and is_equal_approx(controller._cooldown, 1.4), "Attack strength and cooldown")
			for other in controller.actors:
				controller._center = other.node.global_position + Vector3.RIGHT * 0.2
				controller.hunt(other, step)
				_check(other.windup == 0.0 and sink.hits.size() == 1, "Cooldown shared across attackers")
			controller._center = actor.node.global_position + Vector3.RIGHT * 0.2
	controller.free()
	sink.free()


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
	var kinds: Array = _rooms.actors.map(func(actor): return actor.kind)
	_check(kinds == ["rat", "rat", "rat", "mud", "spider", "guard"], "Generated attack order")
	var identities := {}
	var expect_phase := not OS.has_environment("SLIME_ECS_ACTOR_PHASE") or OS.get_environment(
			"SLIME_ECS_ACTOR_PHASE") in ["default", "depths"]
	for actor in _rooms.actors:
		_check(not identities.has(actor.lod.identity), "Each enemy has a distinct scheduler identity")
		identities[actor.lod.identity] = true
		_check(actor.lod.phase_family == &"depths" and (actor.lod._binding != null) == expect_phase,
				"Each enemy uses its selected phase owner")
	_attack_windows()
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
	var step := 1.0 / Engine.physics_ticks_per_second
	_rooms._physics_process(step)
	var clock: float = _rooms._clock
	var pending: float = spider.windup
	var decisions: int = spider.lod.decisions
	_rooms._physics_process(step)
	_check(_rooms._clock == clock and pending > 0.0 and spider.windup == pending
			and spider.state == "attack" and spider.lod.decisions == decisions, "One attack update per physics tick")
	var before: float = _player.volume_ratio
	await physics_frame
	spider.brain.updated.connect(func(_status): _player.spawn("fire", point), CONNECT_ONE_SHOT)
	_rooms._physics_process(step)
	_check(spider.windup == 0.0 and _rooms.form == "fire" and guard.lod.last_tick != Engine.get_physics_frames(),
			"Body change cancels windup and ends the old observation")
	await _ticks(22)
	_check(spider.state == "flee" and spider.windup == 0 and is_equal_approx(before, _player.volume_ratio),
			"Fire interrupts the pending hit")
	_player.spawn("water", point + Vector3.UP * 0.62)
	var strikes := 0
	for i in 45:
		var cooldown: float = _rooms._cooldown
		var windup: float = spider.windup
		await physics_frame
		if _rooms._cooldown > cooldown:
			strikes += 1
			_check(windup < 0.24 and windup + step >= 0.24 and spider.windup == 0.0
					and is_equal_approx(_rooms._cooldown, 1.4), "Preferred prey hit on the first eligible tick")
	_check(strikes == 1, "The shared cooldown prevents a second bite")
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
