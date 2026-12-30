extends "res://tests/test_phase_one_stone.gd"

const Budget := preload("res://scripts/slime_forms/physics_lod.gd")
const Runtime := preload("res://scripts/activity/runtime.gd")
const Objects := preload("res://scripts/world/world_object.gd")
const Player := preload("res://scripts/slime_forms/player.gd")
const Handoff := preload("res://scripts/slime_forms/control_transfer.gd")

var _world := Runtime.new()
var _player := Player.new()
var _budget: Budget
var _passed := true
var _members: Array[Budget.Member] = []
var _delta := 1.0 / Engine.physics_ticks_per_second


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	_passed = _passed and ok


func _steps(count: int, target := 0) -> void:
	for i in count:
		await physics_frame
		if not _budget.step(_delta, target):
			_check("world_step", false)
			return


func _add(at: Vector3, order: int, load_kg := 0.0) -> Budget.Member:
	var actor: Objects = Objects.logical_actor(_world.entities, ["companion", order])
	var member := _budget.add(actor, order, at, load_kg)
	_members.append(member)
	return member


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if "topology" in args:
		_player.free()
		_compare_topology()
		quit(0 if _passed else 1)
		return
	_add_box(Vector3.DOWN * 0.5, Vector3(100, 1, 100))
	var island := Node3D.new()
	root.add_child(island)
	_world.attach(island)
	island.add_child(_player)
	if not _player.setup(["primitive", "stone"], {}, {"support_clearance_m": 0.025}):
		quit(1)
		return
	_player.spawn("primitive", Vector3(0, 1, 0))
	await _wait_ticks(45)
	if "crowd" in args or "contact" in args:
		await _crowd("contact" in args)
		island.free()
		quit(0 if _passed else 1)
		return
	if "full" in args or "mixed" in args:
		await _compare("full" in args)
		island.free()
		quit(0 if _passed else 1)
		return
	var player_cage: SoftBody3D = _player.body._slime
	var precision := player_cage.simulation_precision
	var original: Objects = Objects.lookup(_player.body)
	_budget = Budget.new(_player, _player.profiles.primitive, 1.0, 3, 30.0, 1)
	var radius := _budget.ground.radius
	var center: Vector3 = _player.body.body_center()
	# Deliberately reverse insertion order at equal distance.
	var second := _add(Vector3(center.x - 3, radius, 0), 2)
	var first := _add(Vector3(center.x + 3, radius, 0), 1, 0.1)
	var target := _add(Vector3(6, radius, 0), 3, 0.15)
	for i in 197:
		var at := Vector3(i % 16 * 1.5 - 11.25, radius, 4 + floorf(i / 16.0) * 1.5)
		var member := _add(at, i + 4)
		member.goal = at + Vector3.BACK * 0.35
	var start := _budget.center(_members[-1])
	_check("stable_tie_and_one_switch", _budget.step(_delta) and first.score == second.score
			and first.body != null and second.body == null
			and _budget.full_count == 2 and _budget.switches == 1 and not _budget.step(_delta))
	await _steps(40)
	_check("dense_cap", _budget.full_count == 3 and first.ready() and second.ready() and target.body == null
			and _world.schedulers().size() == 2 and _budget.center(_members[-1]).z > start.z)
	if not _passed:
		quit(1)
		return
	var old_view := first.view
	var old_cage: WeakRef = weakref(first.body._slime)
	var old_id := first.handle
	_check("live_solver", first.body._slime.get_metrics().steps > 0 and first.body._slime._cargo_mass > 0.0)
	_budget.full_body_distance = 2.6
	await _steps(2)
	_check("exit_band", first.view == old_view and _budget.full_count == 3)
	var hit_start := _budget.center(target)
	for i in range(2, _members.size()):
		_members[i].pending_impulse = Vector3.RIGHT * 0.05
	await _steps(1)
	_check("shared_hit_stays_light", _budget.full_count == 3 and _budget.peak_overrun == 0
			and target.pending_impulse.is_zero_approx() and _budget.center(target).x > hit_start.x)
	first.require_full = &"rider"
	_budget.full_body_distance = 0.5
	await _steps(2)
	_check("rider_retained", first.view == old_view and second.body == null and _budget.full_count == 2)
	first.require_full = &""
	first.body._slime.absorb_strike(Vector3.RIGHT)
	await _steps(2)
	_check("impact_retained", first.view == old_view and _budget.full_count == 2)
	await _steps(14)
	_check("released_solver", first.body == null and old_cage.get_ref() == null and not old_view.entity
			and _world.entities.alive(old_id) and not _world.entities.has_component(old_id, &"view")
			and _world.schedulers().is_empty() and _budget.full_count == 1)
	if not _passed:
		quit(1)
		return
	# A blocked preparation never acquires the device or consumes state.
	var before := _budget.center(target)
	var wall := _add_box(before + Vector3.RIGHT * radius, Vector3(0.4, 2.0, 1.0))
	await _steps(1, target.handle)
	_check("blocked_preparation", _budget.failed_preparations == 1 and target.body == null
			and _budget.center(target) == before and player_cage.motion_input.uses_device())
	wall.free()
	target.goal = before + Vector3.BACK * 3.0
	await _steps(8)
	var velocity := target.velocity
	var position := _budget.center(target)
	var heading := target.heading
	await _steps(1, target.handle)
	_check("promote_in_motion", target.body != null and not target.ready() and not velocity.is_zero_approx()
			and not Handoff.transfer(_world, original, target.view)
			and target.body.body_center().is_equal_approx(position) and target.body.body_velocity().is_equal_approx(velocity)
			and is_equal_approx(target.body._slime.face_yaw, heading) and is_equal_approx(target.body._slime._cargo_mass, 0.15))
	if not _passed:
		quit(1)
		return
	await _steps(3, target.handle)
	var prepared := target.view
	var cage: SoftBody3D = target.body._slime
	_check("takeover", target.ready() and Handoff.transfer(_world, original, prepared))
	await _steps(30)
	_check("pinned_driver", target.controlled() and target.body._slime == cage and _budget.full_count == 2
			and not target.goal.is_finite())
	_check("return_control", Handoff.transfer(_world, prepared, original))
	await _steps(50)
	_check("back_to_ground", target.body == null and not Handoff.transfer(_world, original, prepared)
			and player_cage.motion_input.uses_device() and _player.body._slime == player_cage
			and player_cage.simulation_precision == precision)
	_budget.full_body_distance = 30.0
	await _steps(40)
	await _steps(1, target.handle)
	_check("make_room_first", _budget.full_count == 2 and _budget.switches == 1 and target.body == null)
	await _steps(1, target.handle)
	_check("reserve_takeover", _budget.full_count == 3 and _budget.switches == 1 and target.body != null)
	_budget.full_body_distance = 0.5
	await _steps(50)
	# Forced exact contacts can exceed the soft limit. No ordinary neighbor may join them.
	_budget.max_full_soft_bodies = 2
	first.require_full = &"squeeze"
	second.require_full = &"rider"
	first.pending_impulse = Vector3.RIGHT * 0.2
	var expected := first.velocity + first.pending_impulse / (float(_player.profiles.primitive.body.mass_kg) + 0.1)
	await _steps(1)
	_check("protected_overrun", _budget.full_count == 3 and _budget.peak_overrun == 1
			and _budget.protected_reasons.has(&"squeeze") and _budget.protected_reasons.has(&"rider"))
	_check("one_impulse", first.pending_impulse.is_zero_approx() and first.body != null
			and first.body.body_velocity().is_equal_approx(expected) and first.view != old_view
			and first.handle == old_id and not Handoff.transfer(_world, original, old_view))
	await _steps(5)
	_check("solver_restarted", first.body != null and first.body._slime.get_metrics().steps > 0)
	_check("retire_view", _budget.remove(first) and first.logical.valid()
			and _budget.ground.occupants.slot(old_id) == -1 and first.logical.release())
	var launch := _add(Vector3(3, radius, -6), 201)
	launch.pending_impulse = Vector3.UP * 3.0 * float(_player.profiles.primitive.body.mass_kg)
	await _steps(5)
	_check("launch_survives_attachment", launch.body != null and launch.pending_impulse.is_zero_approx()
			and launch.body.body_center().y > radius + 0.05 and launch.body.body_velocity().y > 0.0)
	await _check_cages(island)
	for member in _members:
		if member.logical.valid() and (not _budget.remove(member) or not member.logical.release()):
			_check("release_before_resize", false)
			break
	_members.clear()
	await _check_sizes()
	await _forecasts()
	await _ordered_landings()
	await _live_steering()
	island.free()
	quit(0 if _passed else 1)


func _ordered_landings() -> void:
	# Late registers first. Each has room to advance once, but not both.
	var profile: Dictionary = _player.profiles.primitive
	_budget = Budget.new(_player, profile, 0.512, 1, 0.0, 0)
	var radius := _budget.ground.radius
	var start := Vector3(-7.0, radius, 5.0)
	var end := start + Vector3.RIGHT * (2.0 * radius + 0.11)
	var late := _add(end, 402)
	var early := _add(start, 401)
	var impulse := Vector3.RIGHT * (0.1 * float(profile.body.mass_kg) * early.volume / _delta)
	early.pending_impulse = impulse
	late.pending_impulse = -impulse
	await _steps(1)
	_check("ordered_occupied_landing", _budget.center(early).is_equal_approx(start + Vector3.RIGHT * 0.1)
			and _budget.center(late) == end and late.velocity == Vector3.ZERO and late.recoil == Vector3.ZERO
			and early.pending_impulse == Vector3.ZERO and late.pending_impulse == Vector3.ZERO)
	for member in [early, late]:
		_check("ordered_retire", _budget.remove(member) and member.logical.release())
	_members.clear()


func _live_steering() -> void:
	_budget = Budget.new(_player, _player.profiles.primitive, 0.512, 1, 0.0, 0)
	var radius := _budget.ground.radius
	var at := Vector3(4.0, radius, -3.0)
	var goal := at + Vector3.RIGHT * 2.0
	var walker := _add(at, 501)
	var obstacle := _add(at + Vector3.RIGHT * (radius * 2.0 + 0.001), 502)
	var grid := _budget.ground.occupants
	var before := grid.revision
	var candidate := _budget.ground.steering_goal(walker.handle, goal, 0.10)
	_check("steering_is_read_only", candidate.is_finite() and candidate.z != at.z
			and candidate.distance_to(at) <= 0.10001 and grid.revision == before and _budget.center(walker) == at)
	await physics_frame
	_check("steer_single_action", _budget.submit_goal(walker, goal, &"Travel")
			and not _budget.submit_goal(walker, at, &"Escape") and _budget.interrupt(walker)
			and _budget.submit_goal(walker, goal, &"Escape") and _budget.step(_delta)
			and not _budget.submit_goal(walker, at, &"Travel"))
	var passed := _budget.center(walker)
	_check("steer_around_neighbor", passed.z != at.z and walker.stride.action == &"Escape"
			and passed.distance_to(_budget.center(obstacle)) >= 2.0 * radius)
	await _steps(1)
	_check("no_stale_step", _budget.center(walker) == passed and walker.velocity.is_zero_approx()
			and not walker.goal.is_finite() and walker.stride.speed == 0.0)
	_check("steer_retire_neighbor", _budget.remove(obstacle) and obstacle.logical.release()
			and not _budget.submit_goal(obstacle, at, &"Travel") and not _budget.interrupt(obstacle))
	await physics_frame
	_check("steer_freed_landing", _budget.submit_goal(walker, goal, &"Travel") and _budget.step(_delta)
			and _budget.center(walker).x > passed.x)
	_budget.max_full_soft_bodies = 2
	_budget.max_transitions_per_tick = 1
	await _steps(4, walker.handle)
	_check("steer_prepared", walker.ready())
	if not walker.ready():
		return
	await physics_frame
	var motor: Budget.MotionInput = walker.body._slime.motion_input
	var old := _budget.center(walker)
	_check("steer_before_solver", _budget.submit_goal(walker, goal, &"Travel") and _budget.step(_delta)
			and motor.strength > 0.0 and _budget.center(walker) == walker.body.body_center())
	_check("steer_cancel_before_solver", _budget.interrupt(walker) and motor.strength == 0.0
			and not walker.goal.is_finite() and old.distance_to(_budget.center(walker)) < 0.05)
	await physics_frame
	var original: Objects = Objects.lookup(_player.body)
	_check("no_stale_driver", _budget.submit_goal(walker, goal, &"Travel")
			and Handoff.transfer(_world, original, walker.view) and not _budget.interrupt(walker)
			and Handoff.transfer(_world, walker.view, original) and _budget.step(_delta)
			and not walker.goal.is_finite() and walker.body._slime.motion_input.strength == 0.0)
	_check("steer_release", _budget.remove(walker) and walker.logical.release())
	_members.clear()


func _check_sizes() -> void:
	var profile: Dictionary = _player.profiles.primitive
	_budget = Budget.new(_player, profile, 0.512, 3, 0.0, 2)
	var grid := _budget.ground.occupants
	var player_row := grid.slot(_player.entity)
	var small: Objects = Objects.logical_actor(_world.entities, ["companion", 301])
	var big: Objects = Objects.logical_actor(_world.entities, ["companion", 302])
	var at := Vector3(-6, 0.3, 0)
	_check("reject_invalid_volume", _budget.add(small, 301, at, 0.1, NAN) == null
			and _budget.add(small, 301, at, 0.1, 0.0) == null and grid.slot(small.entity) < 0)
	var a := _budget.add(small, 301, at, 0.1, 0.216)
	var b := _budget.add(big, 302, Vector3(6, 0.6, 0), 0.2, 1.728)
	_check("individual_sizes", is_equal_approx(grid.radii[player_row], 0.5)
			and is_equal_approx(grid.radii[grid.slot(a.handle)], 0.3)
			and is_equal_approx(grid.radii[grid.slot(b.handle)], 0.6))
	var mass_a := float(profile.body.mass_kg) * a.volume + a.load_kg
	var mass_b := float(profile.body.mass_kg) * b.volume + b.load_kg
	a.pending_impulse = Vector3.RIGHT * mass_a
	b.pending_impulse = Vector3.RIGHT * mass_b
	await _steps(1)
	_check("loaded_light_impulses", absf(a.velocity.x - 1.0) < 0.0001
			and absf(b.velocity.x - 1.0) < 0.0001 and a.pending_impulse == b.pending_impulse
			and a.pending_impulse == Vector3.ZERO)
	var velocity := a.velocity
	a.pending_impulse = Vector3.BACK * mass_a
	a.require_full = &"rider"
	b.require_full = &"squeeze"
	await _steps(1)
	_check("loaded_full_impulses", a.body != null and b.body != null
			and is_equal_approx(a.body._slime.total_mass, mass_a) and is_equal_approx(b.body._slime.total_mass, mass_b)
			and a.body.body_velocity().is_equal_approx(velocity + Vector3.BACK)
			and a.pending_impulse == Vector3.ZERO)
	if not _passed:
		return
	await _steps(3)
	var original: Objects = Objects.lookup(_player.body)
	var cage := a.body._slime
	_check("small_takeover", a.ready() and b.ready() and Handoff.transfer(_world, original, a.view)
			and Handoff.transfer(_world, a.view, original) and a.body._slime == cage)
	a.require_full = &""
	b.require_full = &""
	await _steps(65)
	_check("mixed_release", not a.body and not b.body and a.logical.valid() and b.logical.valid()
			and is_equal_approx(_budget.center(a).y, 0.3) and is_equal_approx(_budget.center(b).y, 0.6))
	var resized := _player.resize(0.512)
	await _steps(2)
	_check("player_rebuild_radius", resized and is_equal_approx(grid.radii[player_row], 0.4)
			and is_equal_approx(grid.largest_radius, 0.6))
	var handle := a.handle
	_check("resize_same_member", _budget.resize(a, 0.125) and a.handle == handle and a.load_kg == 0.1
			and is_equal_approx(grid.radii[grid.slot(handle)], 0.25) and is_equal_approx(_budget.center(a).y, 0.25))
	_check("mixed_retire", _budget.remove(a) and small.release() and _budget.remove(b) and big.release()
			and is_equal_approx(grid.largest_radius, 0.4))


func _forecasts() -> void:
	_budget = Budget.new(_player, _player.profiles.primitive, 0.512, 2, 0.0, 1)
	var first := _add(Vector3(-4, 0.4, 0), 310)
	var second := _add(Vector3(4, 0.4, 0), 311)
	var blocked := _add(Vector3(4, 0.4, -4), 312)
	var wall := _add_box(_budget.center(blocked) + Vector3.RIGHT * 0.3, Vector3(0.2, 1, 1))
	var at := _budget.center(first)
	var hit := Budget.ExactContact.new(at + Vector3.RIGHT, Vector3.LEFT * 12, 0.4)
	var other := Budget.ExactContact.new(_budget.center(second) + Vector3.RIGHT, Vector3.LEFT * 12, 0.4)
	var bad := Budget.ExactContact.new(_budget.center(blocked) + Vector3.RIGHT, Vector3.LEFT * 20, 0.4)
	_check("bounded_arrival", is_equal_approx(hit.arrival(at, Vector3.ZERO, 0.4, 2 * _delta), _delta)
			and hit.arrival(at, Vector3.ZERO, 0.4, _delta * 0.5) == INF
			and hit.arrival(at, Vector3.LEFT * 14, 0.4, _delta) == INF
			and hit.arrival(at + Vector3.BACK, Vector3.ZERO, 0.4, 1) == INF)
	var predictions: Dictionary[int, Budget.ExactContact] = {second.handle: other, first.handle: hit, blocked.handle: bad}
	await physics_frame
	_check("forecast_order", _budget.step(_delta, 0, predictions) and first.body != null and not second.body
			and not blocked.body and _budget.switches == 1 and _budget.full_count == 2)
	await _steps(24)
	_check("forecast_expired", not first.body and _budget.full_count == 1 and first.arrival == INF)
	await physics_frame
	_check("takeover_first", _budget.step(_delta, second.handle, predictions)
			and second.body != null and not first.body and _budget.full_count == 2)
	_budget.full_body_distance = 10.0
	await _steps(24)
	await physics_frame
	var original: Objects = Objects.lookup(_player.body)
	_check("blocked_no_eviction", _budget.step(_delta, blocked.handle, {blocked.handle: bad})
			and second.body != null and not blocked.body and _budget.switches == 0
			and not Handoff.transfer(_world, original, blocked.view) and _player.body._slime.motion_input.uses_device())
	wall.free()
	for member in _members:
		_check("forecast_release", _budget.remove(member) and member.logical.release())
	_members.clear()


func _check_cages(island: Node3D) -> void:
	# Equal meshes with different stiffness must replace the rest constraints.
	# Equal settings must still leave each solver with its own motion.
	var bodies: Array[Budget.Water] = []
	for i in 4:
		var body := Budget.Water.new()
		body.setup(_player.profiles.primitive, Vector3(3 * i, 10, -10), Vector3.ZERO, 1.0, {})
		if i == 2:
			body._slime.linear_stiffness *= 0.5
		island.add_child(body)
		bodies.append(body)
	await _wait_ticks(3)
	var moving := bodies[1]._slime
	var stationary := bodies[0]._slime
	var previous: Vector3 = stationary._bend_impulses[0]
	moving._bend_impulses[0] = Vector3.RIGHT
	_check("private_bending", stationary._bend_impulses[0] == previous
			and stationary._areas == moving._areas and stationary.volume() == moving.volume())
	moving._bend_impulses[0] = Vector3.ZERO
	moving.apply_central_impulse(Vector3.RIGHT * moving.total_mass)
	await _wait_ticks(5)
	var baseline: Dictionary = bodies[0]._slime.get_metrics()
	var softer: Dictionary = bodies[2]._slime.get_metrics()
	var restored: Dictionary = bodies[3]._slime.get_metrics()
	_check("rest_constraints", baseline.steps > 0 and softer.compliance > baseline.compliance
			and restored.compliance == baseline.compliance and restored.cells == baseline.cells)
	_check("independent_motion", bodies[1].body_center().x > 3.05
			and absf(bodies[0].body_center().x) < 0.01)


## Keep the player and eight AI solving. Only the contact stress case opts
## the four opposing pairs into mutual collisions. All other layers stay live.
func _crowd(contact: bool) -> void:
	_budget = Budget.new(_player, _player.profiles.primitive, 1.0, 9, 9.0, 1)
	var homes := PackedVector3Array()
	var radius := _budget.ground.radius
	for i in 200:
		var at := Vector3(-30 + i % 16 * 1.25, radius, floori(i / 16.0) * 1.25)
		if i < 8:
			at = Vector3(2 + i % 4 * 2, radius, -1.15 if i < 4 else 1.15)
		_add(at, i)
		homes.append(at)
	await _steps(45)
	var cages: Array[SoftBody3D] = [_player.body._slime]
	for i in 8:
		if not _members[i].ready():
			_check("crowd_ready", false)
			return
		var cage := _members[i].body._slime
		if contact:
			cage.collision_mask |= cage.collision_layer
		cages.append(cage)
	await _steps(5)
	var traced := OS.get_environment("SLIME_PROBE_TIMING") == "1"
	var intervals := PackedInt64Array()
	var motion_us := PackedInt64Array()
	var totals := {&"fem": 0, &"contact": 0, &"targets": 0, &"gradients": 0, &"query": 0}
	var trace := 0
	var approached := 0
	var hits := 0
	var valid := true
	await physics_frame
	for tick in 120:
		if tick == 0 or tick == 60:
			for i in _members.size():
				var home := homes[i]
				var offset := Vector3(0, 0, -2 * home.z) if i < 8 else Vector3.RIGHT * 1.8
				_members[i].goal = home + offset if tick == 0 else home
		var start := Time.get_ticks_usec()
		if not _budget.step(_delta) or _budget.full_count != 9 or _budget.switches:
			_check("crowd_budget", false)
			return
		motion_us.append(Time.get_ticks_usec() - start)
		await physics_frame
		intervals.append(Time.get_ticks_usec() - start)
		if tick == 59:
			for i in _members.size():
				if homes[i].distance_to(_budget.center(_members[i])) > 0.1:
					approached += 1
		trace = hash([trace, _budget.ground.occupants.positions])
		for cage in cages:
			var state: Dictionary = cage.get_metrics()
			valid = valid and state.steps > 0 and state.min_volume > 0.0
			trace = hash([trace, cage.body_surface_points(), cage.body_velocity(), state.contacts])
			if tick == 119:
				hits += state.contacts
			if traced:
				for key in totals:
					totals[key] += state.ns[key]
	intervals.sort()
	motion_us.sort()
	print("crowd contact=", contact, " p50_us=", intervals[59], " p95_us=", intervals[113],
			" p99_us=", intervals[118], " motion_p95_us=", motion_us[113],
			" contacts=", hits, " approached=", approached, " trace=", trace)
	if traced:
		print("solver_ns=", totals)
	_check("crowd_motion", valid and approached == 200 and (hits > 0) == contact)


## Time volume setup including the private mesh, before Jolt attachment.
func _compare_topology() -> void:
	for alternate in [false, true]:
		var samples := PackedInt64Array()
		var streams := PackedInt64Array()
		for i in range(-1, 64):
			var cage: SoftBody3D = ClassDB.instantiate("SlimeCage3D")
			cage.use_project_point_radius()
			var radius := 0.4 if alternate and i % 2 != 0 else 0.5
			var begin := Time.get_ticks_usec()
			var ok := Budget.Water._set_volume(cage, radius)
			var elapsed := Time.get_ticks_usec() - begin
			if not ok:
				cage.free()
				_check("topology", false)
				return
			if i >= 0:
				samples.append(elapsed)
				var mesh := cage.mesh.surface_get_arrays(0)
				streams.append(hash([mesh[Mesh.ARRAY_VERTEX], mesh[Mesh.ARRAY_NORMAL],
						mesh[Mesh.ARRAY_INDEX], cage.get_metrics().surface]))
			cage.free()
		samples.sort()
		print("alternate=", alternate, " p50_us=", samples[31], " p95_us=", samples[60],
				" max_us=", samples[-1], " geometry_hash=", hash(streams))
		_check("topology", streams.count(streams[0]) == (32 if alternate else 64))


## Optional fixed-FPS headless comparison. Time elapsed physics-frame intervals,
## including script and solver work. Keep setup separate from steady movement.
func _compare(full: bool) -> void:
	var limit := 9 if full else 3
	_budget = Budget.new(_player, _player.profiles.primitive, 1.0, limit, 30.0, 1)
	var homes := PackedVector3Array()
	for i in 8:
		var at := Vector3(3.0 + i % 4 * 3.0, _budget.ground.radius, -4.0 if i < 4 else 4.0)
		_add(at, i)
		homes.append(at)
	var activation_us := 0
	await physics_frame
	for i in 45:
		var begin := Time.get_ticks_usec()
		if not _budget.step(_delta):
			_check("setup", false)
			return
		await physics_frame
		if _budget.switches:
			activation_us = maxi(activation_us, Time.get_ticks_usec() - begin)
	var intervals := PackedInt64Array()
	var valid := _budget.full_count == limit and _world.schedulers().size() == limit - 1
	var approached := 0
	for tick in 120:
		var previous := Time.get_ticks_usec()
		for i in _members.size():
			var home := homes[i]
			_members[i].goal = Vector3(home.x, home.y, signf(home.z)) if tick < 60 else home
		if not _budget.step(_delta) or _budget.full_count != limit or _budget.switches:
			valid = false
		await physics_frame
		intervals.append(Time.get_ticks_usec() - previous)
		if tick == 59:
			for member in _members:
				if absf(_budget.center(member).z) < 3.9:
					approached += 1
	# Compare final physical state between fresh processes outside the timed loop.
	var state := [_player.body.body_surface_points(), _player.body.body_velocity()]
	for member in _members:
		state.append(_budget.center(member))
		if member.body:
			if member.body._slime.get_metrics().steps <= 0:
				valid = false
			state.append(member.body.body_surface_points())
			state.append(member.body.body_velocity())
		else:
			state.append(member.velocity)
	intervals.sort()
	print("mode=%s active=%d steps=%d p95_us=%d p99_us=%d activation_us=%d" % [
			"full" if full else "mixed", _budget.full_count, intervals.size(),
			intervals[ceili(0.95 * intervals.size()) - 1], intervals[ceili(0.99 * intervals.size()) - 1], activation_us])
	print("state_hash=", hash(state))
	_check("comparable_population", valid and approached == _members.size())
