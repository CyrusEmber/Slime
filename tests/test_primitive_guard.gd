extends "res://tests/test_guard_contact.gd"

var _yard: Vector3
var _guard: Node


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
		for i in 4:
			await _ticks(1)
			struck = minf(struck, _height())
		await _ticks(6)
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
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	await _ticks(6)
	var route: Node3D = entry.get_node("Islet").course
	route.camera.set_process_input(false)
	route.camera.reset_orbit()
	player = route.player_state
	player.water_learned = true
	camp = route.get_node("Outpost")
	_guard = route.resources.guard
	_yard = camp.global_position + Vector3(-4, 0, -7)
	for person in camp.people:
		person.body.rest = 30.0
	var runner: Dictionary = camp.people[3]
	var bow: Dictionary = camp.people[4]
	await _club(runner, 54, 0.0, "on_contact")
	await _club(runner, 72, 0.04, "held")
	await _club(runner, 30, 0.10, "too_early")
	runner.body.rest = 30.0
	await _begin(bow, 2.85)
	await _release()
	for i in 45:
		await _ticks(1)
		if _guard._pending > 0:
			break
	_check("arrow_contact", _guard._pending > 0)
	_button(false)
	await _ticks(2)
	_check("arrow_returned", camp._reflected and camp._arrow.visible)
	await _ticks(40)
	_check("arrow_hits_archer", bow.body.health == 6 and not camp._arrow.visible
			and is_equal_approx(player.volume_ratio, 0.86))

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
			and is_equal_approx(player.volume_ratio, 0.76))
	_button(true)
	await _ticks(30)
	route.resources.take_damage(0.05)
	await _ticks(6)
	_check("unrelated_damage", is_equal_approx(player.volume_ratio, 0.71))
	_check("held_after_resize", player.body.get_node("Slime").guarding)
	player.spawn("water", player.checkpoint)
	_button(false)
	route.resources.receive_attack(0.1, Vector3.BACK, reflect)
	await _ticks(6)
	_check("no_form_leak", counters.size() == 1 and is_equal_approx(player.volume_ratio, 0.61))
	player.spawn("primitive", player.checkpoint)
	await _ticks(10)
	_button(true)
	await _ticks(16)
	await _key(KEY_B)
	_button(false)
	await _ticks(3)
	_check("menu_cancels_guard", not player.body.get_node("Slime").guarding and _guard._release_left == 0.0)
	await _key(KEY_B)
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
	_check("bite_reflected", is_equal_approx(player.volume_ratio, 0.61)
			and spider.state == "recoil" and spider.node.global_position.distance_to(at) > 0.05)
	quit(0 if _passed else 1)
