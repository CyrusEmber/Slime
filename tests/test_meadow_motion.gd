extends "res://tests/batch_case.gd"

const Animal := preload("res://scripts/ai/meadow_animal.gd")
const Motion := preload("res://scripts/ai/action_motion.gd")
const Pose := preload("res://scripts/environment/meadow_pose.gd")
const STEP := 1.0 / 60.0
var _recipes: Dictionary = preload("res://data/world/catalog.tres").meadow_recipes()
var _passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	_passed = _passed and ok


func _run() -> void:
	var backend := Animal.Queries.simulation
	var has_landing := backend != null and backend.has_method(&"overlaps_clearance")
	_check("landing_opt_in", (Animal.Queries.landing != null) ==
			(has_landing and OS.get_environment("SLIME_NATIVE_ANIMAL_LANDING") == "1"))
	if OS.get_environment("SLIME_REQUIRE_ACTIVITY_NATIVE") == "1":
		_check("native_simulation", backend != null)
		_check("native_clearance", has_landing)
	if has_landing:
		var original := Animal.Queries.landing
		Animal.Queries.landing = backend
		await _landing_parity()
		Animal.Queries.landing = original
	for hz in [30, 60, 120]:
		_check("steering_%d" % hz, _steering(hz))
		if backend:
			_check("native_steering_%d" % hz, _same_steering(backend, hz))
	_landing()
	_peer_order()
	_group_order()
	_group_interruption()
	_retired_landing()
	_replacement_landing()
	_warning_chain()
	_hidden_placement()
	await _departure()
	for mode in ["finish", "lost", "danger", "interrupted", "distracted"]:
		_pair(mode)
	_case_done(0 if _passed else 1)


func _peer_order() -> void:
	var host := Node3D.new()
	root.add_child(host)
	for point in [Vector3.ZERO, Vector3.LEFT, Vector3.RIGHT, Vector3.UP * 4.5]:
		var member := Node3D.new()
		host.add_child(member)
		member.position = point
	var members := host.get_children()
	_check("pair_uses_local_scan", Animal.closest_peers(members.slice(0, 2)).is_empty())
	if Animal.Queries.native and Animal.Queries.native.has_method(&"nearest_peers"):
		# Equal distances keep the first visible member. The cutoff is exclusive.
		_check("peer_tie_and_radius", Animal.closest_peers(members) == PackedInt32Array([1, 0, 0, -1]))
		members[1].hide()
		_check("peer_visibility", Animal.closest_peers(members) == PackedInt32Array([2, -1, 0, -1]))
		members[1].show()
		members.reverse()
		_check("peer_order", Animal.closest_peers(members) == PackedInt32Array([-1, 3, 3, 1]))
	elif OS.get_environment("SLIME_REQUIRE_ACTIVITY_NATIVE") == "1":
		_check("native_peers", false)
	host.free()


func _landing_parity() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var hen := _actor(host, "hen", Vector3.ZERO)
	var backend := Animal.Queries.landing
	var blocker := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	blocker.collision_layer = PhysicsLayers.WORLD
	blocker.add_child(box)
	host.add_child(blocker)
	blocker.position = Vector3.RIGHT * 3.0
	await physics_frame
	var matches := true
	hen._clearance.rabbit = 1.0
	for shown in [true, false]:
		hen.visible = shown
		for count in [0, 2, 7, 64]:
			hen._locations.clear()
			for i in count:
				var key := "peer%d" % i
				hen._clearance[key] = 0.6
				hen._locations[key] = Vector3.BACK * (i + 1)
			for x: float in [-1.0, -0.5, 0.0, 0.5, 1.0, 1.0001]:
				hen._locations.rabbit = Vector3.RIGHT * x
				for offset: float in [-0.5, 0.0, 0.5, 1.5, 3.0]:
					var at := Vector3.RIGHT * offset
					Animal.Queries.landing = null
					var reference := hen._landing(at)
					Animal.Queries.landing = backend
					matches = matches and hen._landing(at) == reference
	_check("live_occupancy", matches)
	hen._locations.clear()
	for excluded in [false, true]:
		hen._query.exclude = [blocker.get_rid()] if excluded else []
		Animal.Queries.landing = null
		var expected := hen._landing(blocker.position)
		Animal.Queries.landing = backend
		_check("shape_exclusion_%s" % excluded, expected.is_finite() == excluded
				and hen._landing(blocker.position) == expected and hen._landing(Vector3.ZERO) == Vector3.ZERO)
	host.free()


func _same_steering(backend: RefCounted, hz: int) -> bool:
	var motion := Motion.new()
	var dt := 1.0 / hz
	for i in hz * 3:
		var offset := Vector3(sin(i * 0.13), 0, cos(i * 0.17)) if i % 11 else Vector3.ZERO
		var pace := 0.0 if i % 7 == 0 else 2.31
		var ramp := 0.068 if i % 3 else 0.12
		var result: PackedFloat64Array = backend.animal_steer(offset, motion.heading, motion.speed,
				motion.turn_speed, pace, 5.2, 7.4, dt, ramp)
		var step := motion.steer(offset, pace, 5.2, 7.4, dt, ramp)
		if result != PackedFloat64Array([motion.heading, motion.speed, motion.turn_speed, step.x, step.z]):
			return false
	return true


func _steering(hz: int) -> bool:
	var motion := Motion.new()
	var dt := 1.0 / hz
	var offset := Vector3.FORWARD * 3.0
	var travel := Vector3.ZERO
	var top := 0.0
	for i in hz * 2:
		var yaw := motion.heading
		var speed := motion.speed
		var step := motion.steer(offset - travel, 1.0 if i < hz else 0.0, 5.0, 7.4, dt, 0.12)
		if absf(angle_difference(yaw, motion.heading)) > 7.4 * dt + 0.00001 \
				or absf(speed - motion.speed) > 5.0 * dt + 0.00001:
			return false
		if i == 0 and (absf(motion.heading) >= 7.4 * dt or step.length() > 0.0):
			return false
		if not step.is_zero_approx() and step.normalized().dot(Vector3.BACK.rotated(Vector3.UP, motion.heading)) < 0.999:
			return false
		travel += step
		top = maxf(top, motion.speed)
	return travel.z < -0.45 and top == 1.0 and motion.speed == 0.0


func _landing() -> void:
	var bunny := Pose.new()
	bunny.assemble("rabbit", _recipes.rabbit, 0)
	bunny.hop(0.2, PI / 10.0, false)
	var apex := bunny.position.y
	bunny.position.y = 0.0
	bunny.hop(STEP, 0.0, true)
	_check("hop_release", bunny.position.y > 0.0 and bunny.position.y < apex
			and bunny.parts.head.rotation.x > -0.35)
	for i in 12:
		bunny.position.y = 0.0
		bunny.hop(STEP, 0.0, true)
	_check("hop_settled", bunny.position.y == 0.0 and bunny.parts.head.rotation.x < -0.35)
	bunny.free()
	var fox := Pose.new()
	fox.assemble("red_fox", _recipes.red_fox, 0)
	var pounce := Motion.new()
	pounce.begin(&"hunt", 0.0, 0.0)
	pounce.speed = 2.0
	pounce.advance(0.215)
	fox.advance(0.2, 0.2, &"hunt")
	fox.fox_focus(pounce, Vector3.BACK, 0.0, 0.2)
	apex = fox.position.y
	pounce.cancel()
	fox.advance(STEP, 0.0, &"flee")
	fox.fox_focus(pounce, Vector3.ZERO, 0.0, STEP)
	_check("interrupted_bound", fox.position.y > 0.0 and fox.position.y < apex)
	fox.free()


func _actor(host: Node3D, id: String, point: Vector3) -> Animal:
	var animal := Animal.new()
	host.add_child(animal)
	animal.settle(id, _recipes, point, 5.0, func(_at, _radius): return 0.0)
	return animal


func _group_order() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var other := Node3D.new()
	host.add_child(other)
	other.position = Vector3.RIGHT * 80.0
	var first := _actor(host, "hen", Vector3.ZERO)
	var second := _actor(other, "rabbit", Vector3.LEFT * 10.0)
	var locations: Dictionary[String, Vector3] = {"hen": first.position, "rabbit": second.position}
	var updates := []
	first.brain.updated.connect(func(_status):
		updates.append("first")
		first.position = Vector3.BACK
		second._threat = second.position + Vector3.LEFT * 0.5
	)
	second.brain.updated.connect(func(_status):
		updates.append("second")
		_check("already_occupied", locations.hen == first.position)
	)
	var center := Vector3.RIGHT * 100.0
	Animal.step_group({"hen": first, "rabbit": second}, locations, center, RID(), STEP)
	_check("same_step_alarm", updates == ["first", "second"] and second.ai.current == &"flee"
			and second.lod.level == Animal.Schedule.Level.FULL)
	_check("per_parent_center", first._player_center == center and second._player_center == other.to_global(center))
	updates.clear()
	first.brain.updated.connect(func(_status): second.queue_free(), CONNECT_ONE_SHOT)
	Animal.step_group({"hen": first, "rabbit": second}, locations, center, RID(), STEP)
	_check("retired_before_turn", updates == ["first"] and not locations.has("rabbit"))
	host.free()


func _group_interruption() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var runtime := Animal.ActorLOD.Runtime.new()
	runtime.attach(host)
	var other := Node3D.new()
	host.add_child(other)
	var first := _actor(host, "hen", Vector3.LEFT * 8.0)
	var next := _actor(other, "rabbit", Vector3.RIGHT)
	var group := {"hen": first, "rabbit": next}
	var locations: Dictionary[String, Vector3] = {"hen": first.position, "rabbit": next.position}
	var calls := []
	first.brain.updated.connect(func(_status): calls.append("hen"))
	next.brain.updated.connect(func(_status): calls.append("rabbit"))
	# A behavior can request the same group before the current turn ends.
	var nested := func(_status):
		Animal.step_group(group, locations, Vector3.ZERO, RID(), STEP)
	first.brain.updated.connect(nested, CONNECT_ONE_SHOT)
	Animal.step_group(group, locations, Vector3.ZERO, RID(), STEP)
	_check("one_group_delivery", calls == ["hen", "rabbit"])
	calls.clear()
	var retired := next.lod._binding.entity
	first.brain.updated.connect(func(_status):
		other.remove_child(next)
		other.add_child(next)
		next.position = Vector3.BACK * 30.0
	, CONNECT_ONE_SHOT)
	Animal.step_group(group, locations, Vector3.ZERO, RID(), STEP)
	_check("new_attachment_waits", calls == ["hen"] and next.lod.last_tick == -1
			and not runtime.entities.alive(retired) and runtime.entities.alive(next.lod._binding.entity)
			and locations.rabbit == next.position)
	calls.clear()
	var center := Vector3.RIGHT * 4.0
	first.brain.updated.connect(func(_status): other.position = Vector3.RIGHT * 90.0, CONNECT_ONE_SHOT)
	Animal.step_group(group, locations, center, RID(), STEP)
	_check("transform_at_action", calls == ["hen", "rabbit"] and next._player_center == other.to_global(center)
			and next.lod.level == Animal.Schedule.Level.MEDIUM)
	var installed := Transform3D(Basis(Vector3.UP, 1.35), first.position)
	first.brain.updated.connect(func(_status):
		host.remove_child(first)
		host.add_child(first)
		first.transform = installed
	, CONNECT_ONE_SHOT)
	Animal.step_group(group, locations, first.position + Vector3.LEFT, RID(), STEP)
	_check("old_action_cannot_move_new_body", first.lod.last_tick == -1 and first.transform == installed
			and locations.hen == installed.origin)
	host.free()


func _retired_landing() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var first := _actor(host, "hen", Vector3.LEFT * 8.0)
	var gone := _actor(host, "rabbit", Vector3.RIGHT)
	var last := _actor(host, "sika_deer", Vector3.ZERO)
	last.hide()
	last._clearance.rabbit = 100.0
	var group := {"hen": first, "rabbit": gone, "sika_deer": last}
	var locations: Dictionary[String, Vector3] = {"hen": first.position, "rabbit": gone.position}
	first.brain.updated.connect(func(_status): gone.queue_free(), CONNECT_ONE_SHOT)
	Animal.step_group(group, locations, Vector3.ZERO, RID(), STEP)
	_check("released_landing", not locations.has("rabbit") and last.visible
			and locations.get("sika_deer") == last.position)
	host.free()


func _replacement_landing() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var first := _actor(host, "hen", Vector3.LEFT * 8.0)
	var previous := _actor(host, "rabbit", Vector3.RIGHT)
	var other := Node3D.new()
	host.add_child(other)
	var replacement := _actor(other, "rabbit", Vector3.LEFT)
	var group := {"hen": first, "rabbit": previous}
	var locations: Dictionary[String, Vector3] = {"hen": first.position, "rabbit": previous.position}
	first.brain.updated.connect(func(_status):
		previous.free()
		group.rabbit = replacement
	, CONNECT_ONE_SHOT)
	Animal.step_group(group, locations, Vector3.ZERO, RID(), STEP)
	_check("replacement_waits", locations.rabbit == replacement.position and replacement.lod.last_tick == -1)
	Animal.step_group(group, locations, Vector3.ZERO, RID(), STEP)
	_check("replacement_advances", replacement.lod.last_tick >= 0 and locations.rabbit == replacement.position)
	host.free()


func _warning_chain() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var first := _actor(host, "hen", Vector3.ZERO)
	var second := _actor(host, "rabbit", Vector3.RIGHT * 3.4)
	var last := _actor(host, "sika_deer", Vector3.RIGHT * 7.5)
	var group := {"hen": first, "rabbit": second, "sika_deer": last}
	var locations: Dictionary[String, Vector3] = {}
	Animal.step_group(group, locations, Vector3.LEFT * 0.8, RID(), STEP)
	_check("warning_one_hop", first._signal.is_finite() and second.ai.current == &"warned"
			and not second._signal.is_finite() and last.ai.current != &"warned")
	host.free()


func _hidden_placement() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var hen := _actor(host, "hen", Vector3.ZERO)
	hen.hide()
	hen.position = Vector3.RIGHT * 100.0
	hen._clearance.rabbit = 100.0
	var locations: Dictionary[String, Vector3] = {"rabbit": Vector3.ZERO}
	var members := {"hen": hen}
	var state := hen._rng.state
	for i in 12:
		hen._spot()
	var failed := hen._rng.state
	hen._rng.state = state
	Animal.step_group(members, locations, Vector3.ZERO, RID(), STEP)
	_check("blocked_placement", not hen.visible and not locations.has("hen") and hen.lod.last_tick == -1
			and hen._rng.state == failed)
	locations.clear()
	Animal.step_group(members, locations, Vector3.ZERO, RID(), STEP)
	_check("placed_before_lod", hen.visible and hen.lod.prefer_near and hen.lod.near and hen.lod.pose_due
			and locations.hen == hen.position and hen.position.length() < 6.0)
	host.free()


func _departure() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var hen := _actor(host, "hen", Vector3.ZERO)
	hen.rotation.y = 0.0
	hen._target = Vector3.RIGHT * 1.4
	var locations: Dictionary[String, Vector3] = {"hen": hen.position}
	var actors := {"hen": hen}
	Animal.step_group(actors, locations, Vector3.INF, RID(), STEP)
	_check("look_first", hen.pose._lead > hen.rotation.y and hen.rotation.y > 0.0
			and hen.locomotion.speed < 0.1)
	var top := 0.0
	var slowed := false
	for i in 210:
		Animal.step_group(actors, locations, Vector3.INF, RID(), STEP)
		if hen.ai.current != &"roam":
			break
		top = maxf(top, hen.locomotion.speed)
		if top > 0.6 and hen.locomotion.speed < 0.3:
			slowed = true
	_check("brake_before_rest", slowed and hen.ai.current == &"peck" and hen.position.distance_to(hen._target) <= 0.08)
	var stop := hen.position
	for i in 24:
		Animal.step_group(actors, locations, Vector3.INF, RID(), STEP)
	_check("planted", hen.position == stop and hen.locomotion.speed == 0.0 and hen.pose._settle == 0.0)
	hen._pause = 0.0
	hen._target = stop + Vector3.RIGHT
	var near := stop + Vector3.RIGHT * 12.0
	Animal.step_group(actors, locations, near, RID(), STEP)
	var roam := hen.ai.selected
	var score: float = roam.target.score
	roam.target.score = 0.0
	await physics_frame
	Animal.step_group(actors, locations, near, RID(), STEP)
	_check("roam_score_edit", hen.ai.current == &"")
	roam.target.score = score
	host.free()


func _pair(mode: String) -> void:
	var host := Node3D.new()
	root.add_child(host)
	var leader := _actor(host, "sika_deer", Vector3.ZERO)
	var follower := _actor(host, "rabbit", Vector3.FORWARD * 2.5)
	leader._target = Vector3.BACK * 4.0
	var actors := {"sika_deer": leader, "rabbit": follower}
	var locations: Dictionary[String, Vector3] = {"sika_deer": leader.position, "rabbit": follower.position}
	for i in 40:
		Animal.step_group(actors, locations, Vector3.INF, RID(), STEP)
	if mode == "interrupted":
		Animal.step_group(actors, locations, leader.position + Vector3.BACK, RID(), STEP)
	elif mode == "distracted":
		Animal.step_group(actors, locations, leader.position + Vector3.BACK * 3.7, RID(), STEP)
		_check("distracted", leader.ai.current == &"observe" and follower.ai.current == &"greet")
	for i in 55:
		Animal.step_group(actors, locations, Vector3.INF, RID(), STEP)
	if mode in ["interrupted", "distracted"]:
		_check("no_pair_" + mode, follower.ai.current != &"accompany")
	else:
		_check("roles_" + mode, follower.ai.current == &"accompany" and leader.ai.current == &"roam")
		var before := follower.position
		var left := follower._social_left
		var speed := follower.locomotion.speed
		_check("preview_" + mode, follower.ai.evaluate() == &"accompany" and follower._social_left == left
				and follower.position == before and follower.locomotion.speed == speed)
		if mode == "lost":
			actors.erase("sika_deer")
			locations.erase("sika_deer")
		var safe := true
		for i in 144:
			var threat := before + Vector3.RIGHT if mode == "danger" and i == 0 else Vector3.INF
			Animal.step_group(actors, locations, threat, RID(), STEP)
			if mode == "danger" and i == 0:
				_check("break_away", follower.ai.current == &"flee")
			if mode != "finish":
				safe = safe and follower.ai.current != &"accompany"
			else:
				safe = safe and leader.position.distance_to(follower.position) >= leader._radius + follower._radius
		_check("end_" + mode, safe and follower.ai.current != &"accompany")
		if mode == "finish":
			_check("travel_together", follower.position.z > before.z + 1.0)
	host.free()
