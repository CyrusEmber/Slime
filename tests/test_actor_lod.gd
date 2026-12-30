extends SceneTree

const Lod := preload("res://scripts/ai/actor_lod.gd")
const Schedule := preload("res://scripts/activity/schedule.gd")
const Selector := preload("res://scripts/ai/utility_selector.gd")
const STEP := 1.0 / 60.0

var _ok := true
var _moves := 0
var _scores := 0


class Delivery:
	var calls := 0

	func step(_delta: float) -> void:
		calls += 1


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, passed: bool) -> void:
	print("PASS_", label, "=", passed)
	_ok = _ok and passed


func _compare_schedule(actor: Node3D, prefer_near := false, ecs := false) -> void:
	var backend := Lod.Queries.actors
	if not backend:
		_check("native_schedule_available", OS.get_environment("SLIME_REQUIRE_ACTIVITY_STEPS") != "1")
		return
	var reference := Lod.new()
	var native := Lod.new()
	native.prefer_near = prefer_near
	reference.identity = 13
	native.identity = 13
	actor.add_child(reference)
	if ecs:
		native.use_ecs_phase = true
		Lod.Runtime.attach_actor(actor, native, ["hen", 13])
		_check("schedule_uses_entity", native._binding != null and native._phase == -1)
	else:
		actor.add_child(native)
	var view := Schedule.View.new()
	view.draw = native._added_draw + 1
	var equal := true
	for i in 360:
		if i % 13 != 0:
			view.tick += 2 if i % 19 == 0 else 1
		view.eye = Vector3.RIGHT * [24.0, 60.0, 98.0][(i / 17) % 3]
		view.camera_id = int(i % 23 != 0)
		view.visibility_known = i % 29 < 12
		var point: Vector3 = Vector3.LEFT * [100.0, 64.0, 24.0, 24.01][(i / 27) % 4]
		var urgent := i % 37 == 1
		var mode := (i / 40) % 3
		Lod.Queries.actors = null
		var due := reference.begin(STEP, point, urgent, view, mode)
		Lod.Queries.actors = backend
		var actual := native.begin(STEP, point, urgent, view, mode)
		equal = equal and due == actual
		for key in ["near", "level", "visual_level", "sleeping", "pose_delta", "pose_interval",
				"pose_due", "_elapsed", "_pose_level", "_routine_hz", "_pose_hz", "last_tick"]:
			equal = equal and reference.get(key) == native.get(key)
		if due:
			native._last_decision = view.tick
			reference._last_decision = view.tick
	_check("ecs_schedule_parity" if ecs else ("near_schedule_parity" if prefer_near else "native_schedule_parity"), equal)
	native.free()
	reference.free()


func _check_entity_phase() -> void:
	var island := Node3D.new()
	root.add_child(island)
	var runtime := Lod.Runtime.new()
	runtime.use_actor_clocks = false
	runtime.attach(island)
	var sample := Node3D.new()
	island.add_child(sample)
	_compare_schedule(sample, true, true)
	sample.free()
	var first := Node3D.new()
	var actor := Node3D.new()
	island.add_child(first)
	island.add_child(actor)
	var a := Lod.new()
	var b := Lod.new()
	a.use_ecs_phase = true
	b.use_ecs_phase = true
	Lod.Runtime.attach_actor(first, a, ["hen", 1])
	Lod.Runtime.attach_actor(actor, b, ["hen", 2])
	var store := runtime.entities
	var id := b._binding.entity
	var phase := Schedule.phase(b.identity)
	_check("phase_on_actor", store.read(id, &"actor_phase") == phase and store.has_component(id, &"agent"))
	var view := Schedule.View.new()
	view.eye = Vector3.RIGHT * 100.0
	var query := runtime.actor_query
	var restricted := store.compile_query([&"view", &"scheduled"])
	var probe := func(q: int, handle: int) -> Vector4i:
		return store.step_actor(q, handle, b, view.eye, view.tick, false, false, view.eye, false, Lod.Mode.ACTIVE,
				view.tick - 1, -1, Schedule.Level.FAR, Schedule.Level.FAR)
	_check("phase_config_atomic", not store.configure_actors(restricted, Lod.NEAR_SQ, Lod.FAR_SQ, runtime.profile)
			and not store.configure_actors(query, Lod.NEAR_SQ, Lod.FAR_SQ, {}) and probe.call(query, id).x >= 0)
	_check("phase_spawn_rejected", not store.spawn_actor(restricted, b, 1) and not store.spawn_actor(query, b, 60)
			and not store.spawn_actor(query, actor, 1) and store.count(query) == 2)
	_check("phase_query_permissions", probe.call(restricted, id).x < 0 and probe.call(query, a._binding.entity).x < 0)
	first.free()
	var equal := true
	for tick in range(1, 121):
		view.tick = tick
		var flags: int = probe.call(query, id).w
		equal = equal and bool(flags & Lod.Step.DECIDE) == Schedule.due(tick, phase, Schedule.ROUTINE[Schedule.Level.FAR], 60)
		equal = equal and bool(flags & Lod.Step.POSE) == Schedule.due(tick, phase, Schedule.POSE[Schedule.Level.FAR], 60)
	_check("phase_after_row_swap", equal)
	_check("phase_stage_profile", runtime.request({"routine": [60, 12, 4, 1, 0], "pose": [60, 24, 8, 0, 0]}))
	await process_frame
	await physics_frame
	var decisions := 0
	var poses := 0
	for tick in range(121, 181):
		view.tick = tick
		var flags: int = probe.call(query, id).w
		decisions += int(bool(flags & Lod.Step.DECIDE))
		poses += int(bool(flags & Lod.Step.POSE))
	_check("phase_live_profile", decisions == 4 and poses == 8)
	var controller := Delivery.new()
	view.tick += 1
	_check("request_is_not_delivery", b.begin(STEP, view.eye, true, view, Lod.Mode.ACTIVE)
			and b.begin(STEP, view.eye, true, view, Lod.Mode.ACTIVE) and b._last_decision == -1)
	b.decide(controller, STEP)
	_check("delivered_once", not b.begin(STEP, view.eye, true, view, Lod.Mode.ACTIVE)
			and b._last_decision == view.tick and controller.calls == 1)
	var accumulated := 0.0
	var matched := true
	var forced := false
	for i in 19:
		view.tick += 1
		var delta := STEP * (0.5 if i % 2 else 1.5)
		var due := b.begin(delta, view.eye, false, view, Lod.Mode.ACTIVE)
		accumulated += delta
		if b.pose_due:
			matched = matched and b.pose_delta == accumulated
			accumulated = 0.0
		matched = matched and b._elapsed == accumulated
		if not due and not forced:
			b.decide(controller, delta)
			forced = true
			matched = matched and b._last_decision == view.tick
	_check("independent_pose_clock", matched and forced and controller.calls == 2)
	runtime.actor_query = restricted
	_check("phase_denied_fallback", b.begin(STEP, view.eye, true, view, Lod.Mode.ACTIVE)
			and b.pose_due and b.pose_delta == STEP and b._elapsed == 0.0)
	runtime.actor_query = query
	island.remove_child(actor)
	island.add_child(actor)
	_check("phase_after_reentry", probe.call(query, id).x < 0 and probe.call(query, b._binding.entity).x >= 0)
	_check_clock_owner(island, runtime)
	_check_family_phase(island, runtime)
	island.free()


func _check_family_phase(island: Node3D, runtime: Lod.Runtime) -> void:
	# Reattach the same roster to catch sticky switches and retired handles.
	var roster := Node3D.new()
	var families := [&"companion", &"resident", &"guard", &"depths"]
	var schedulers: Array[Lod] = []
	for family in families:
		var actor := Node3D.new()
		roster.add_child(actor)
		var lod := Lod.new()
		Lod.Runtime.attach_actor(actor, lod, [family, 7], family)
		schedulers.append(lod)
	runtime.use_actor_clocks = true
	var view := Schedule.View.new()
	view.eye = Vector3.RIGHT * 83
	for active: StringName in [&"", &"default", &"companion", &"resident", &"guard", &"depths"]:
		runtime.phase_family = active
		island.add_child(roster)
		view.tick += 1
		var handles := []
		for lod in schedulers:
			var enabled := lod.phase_family != &"guard" if active == &"default" else lod.phase_family == active
			var id: int = Lod.Runtime.Objects.lookup(lod.get_parent()).entity
			handles.append(id)
			_check("family_isolated", runtime.entities.has_component(id, &"actor_phase") == enabled
					and (lod._binding != null) == enabled and lod._clock_output == null)
			if enabled:
				_check("family_identity", runtime.entities.read(id, &"actor_phase") == Schedule.phase(lod.identity))
				var probe := runtime.entities.step_actor(runtime.actor_query, id, lod, view.eye, view.tick,
						false, false, view.eye, true, Lod.Mode.ACTIVE, -1, -1, lod.level, lod.visual_level)
				_check("family_native_dispatch", probe.x == Schedule.Level.FULL and bool(probe.w & Lod.Step.DECIDE))
			_check("family_interrupt", lod.begin(STEP, view.eye, true, view) and lod.pose_due)
		island.remove_child(roster)
		for id in handles:
			_check("family_retired", not runtime.entities.alive(id))
	# Keep the nodes and their identities. Resolve family selection in the new world.
	var host := Node3D.new()
	root.add_child(host)
	var other := Lod.Runtime.new()
	other.phase_family = &"companion"
	other.attach(host)
	host.add_child(roster)
	view.tick += 1
	for lod in schedulers:
		var id: int = Lod.Runtime.Objects.lookup(lod.get_parent()).entity
		var selected := lod.phase_family == &"companion"
		_check("family_world", lod._runtime == other and other.entities.alive(id)
				and other.entities.has_component(id, &"actor_phase") == selected
				and (lod._binding != null) == selected and lod.last_tick == -1)
		_check("family_first_wake", lod.begin(STEP, view.eye, true, view)
				and lod.pose_due and lod.pose_delta == STEP)
	host.free()
	_check("family_world_retired", other.schedulers().is_empty())


func _check_clock_owner(island: Node3D, runtime: Lod.Runtime) -> void:
	var store: RefCounted = runtime.entities
	if not store.has_method(&"step_actor_clocks") or not Lod.Queries.actors:
		_check("clock_backend_available", OS.get_environment("SLIME_REQUIRE_ACTIVITY_STEPS") != "1")
		return
	runtime.use_actor_clocks = true
	var host := Node3D.new()
	island.add_child(host)
	var control := Lod.new()
	var candidate := Lod.new()
	control.identity = 17
	candidate.identity = 17
	control.prefer_near = true
	candidate.prefer_near = true
	candidate.use_ecs_phase = true
	host.add_child(control)
	Lod.Runtime.attach_actor(host, candidate, ["hen", 17])
	var id := candidate._binding.entity
	var fields := [&"agent", &"view", &"scheduled", &"actor_phase", &"decision_tick", &"pose_elapsed"]
	var readonly: int = store.compile_query(fields)
	var count: int = store.count(readonly)
	_check("clock_final_layout", count == 1 and store.read(id, &"decision_tick") == -1
			and store.read(id, &"pose_elapsed") == 0.0 and not store.spawn_actor(readonly, candidate, 1, 42)
			and store.count(readonly) == count)
	_check("clock_near_denied", store.near_actor(readonly, id, candidate, 17, Vector3.ZERO) < 0
			and store.near_actor(runtime.clock_query, id, control, 17, Vector3.ZERO) < 0)
	_check("clock_near_boundary", store.write(id, &"pose_elapsed", 0.25)
			and store.near_actor(runtime.clock_query, id, candidate, 17, Vector3.RIGHT * 24.01) == 2
			and store.read(id, &"pose_elapsed") == 0.25
			and store.near_actor(runtime.clock_query, id, candidate, 17, Vector3.RIGHT * 24.0) == 1
			and store.read(id, &"pose_elapsed") == 0.0 and store.read(id, &"decision_tick") == -1)
	var view := Schedule.View.new()
	view.draw = candidate._added_draw + 1
	var controller := Delivery.new()
	var equal := true
	for i in 360:
		if i % 13 != 0:
			view.tick += 2 if i % 19 == 0 else 1
		view.eye = Vector3.RIGHT * [24.0, 60.0, 98.0][(i / 17) % 3]
		view.camera_id = int(i % 23 != 0)
		view.visibility_known = i % 29 < 12
		var player: Vector3 = Vector3.LEFT * [100.0, 64.0, 24.0, 24.01][(i / 27) % 4]
		var dt := STEP * (0.5 if i % 2 else 1.5)
		var expected := control.begin(dt, player, i % 37 == 1, view, (i / 40) % 3)
		var actual := candidate.begin(dt, player, i % 37 == 1, view, (i / 40) % 3)
		equal = equal and expected == actual and candidate._clock_output != null
		for key in ["near", "level", "visual_level", "sleeping", "pose_due", "pose_delta", "pose_interval"]:
			equal = equal and control.get(key) == candidate.get(key)
		equal = equal and store.read(id, &"pose_elapsed") == control._elapsed
		equal = equal and store.read(id, &"decision_tick") == control._last_decision
		if (expected and i % 5 != 0) or i % 7 == 0:
			control.decide(controller, dt)
			candidate.decide(controller, dt)
		equal = equal and store.read(id, &"decision_tick") == control._last_decision
	_check("clock_owner_parity", equal)
	view.tick += 1
	candidate.near = true
	control.near = true
	_check("clock_near_request", candidate.begin(STEP, Vector3.ZERO, false, view)
			and control.begin(STEP, Vector3.ZERO, false, view) and store.read(id, &"decision_tick") != view.tick
			and candidate.begin(STEP, Vector3.ZERO, false, view))
	candidate.decide(controller, STEP)
	control.decide(controller, STEP)
	_check("clock_near_delivered", not candidate.begin(STEP, Vector3.ZERO, false, view)
			and not control.begin(STEP, Vector3.ZERO, false, view) and candidate.pose_delta == STEP
			and store.read(id, &"decision_tick") == view.tick and store.read(id, &"pose_elapsed") == 0.0)
	_check("clock_pending_pose", store.write(id, &"pose_elapsed", 0.25))
	island.remove_child(host)
	_check("clock_exit", not store.alive(id) and candidate._last_decision == view.tick)
	island.add_child(host)
	id = candidate._binding.entity
	_check("clock_exit_handoff", store.read(id, &"decision_tick") == view.tick
			and store.read(id, &"pose_elapsed") == 0.0 and not candidate.begin(STEP, Vector3.ZERO, false, view))
	var old_query := runtime.clock_query
	runtime.clock_query = runtime.actor_query
	var last := control._last_decision
	_check("clock_denied_write", store.begin_actor_decision(runtime.clock_query, id, candidate, view.tick + 1) < 0
			and store.read(id, &"decision_tick") == last)
	view.tick += 1
	var expected_due := control.begin(STEP, view.eye, false, view)
	_check("clock_handoff", candidate.begin(STEP, view.eye, false, view) == expected_due
			and candidate._clock_output == null and not store.has_component(id, &"decision_tick")
			and candidate._last_decision == last and candidate._elapsed == control._elapsed)
	runtime.clock_query = old_query
	island.remove_child(host)
	island.add_child(host)
	var next_id := candidate._binding.entity
	_check("clock_reentry", next_id != id and not store.alive(id) and candidate._clock_output != null
			and store.read(next_id, &"decision_tick") == last and store.read(next_id, &"pose_elapsed") == 0.0)
	_check("clock_missing_pose", store.change(next_id, {}, [&"pose_elapsed"]))
	view.tick += 1
	candidate.begin(STEP, Vector3.ZERO, false, view)
	_check("clock_partial_handoff", candidate._clock_output == null and candidate._last_decision == last
			and not store.has_component(next_id, &"decision_tick") and candidate.pose_delta == STEP)
	island.remove_child(host)
	island.add_child(host)
	view.tick += 1
	candidate.begin(STEP, Vector3.ZERO, false, view)
	var before := controller.calls
	var began := Time.get_ticks_usec()
	var usec := candidate.decision_usec
	candidate.decide(controller, STEP)
	_check("clock_delivery_timing", controller.calls == before + 1 and candidate.decision_usec >= usec
			and candidate.decision_usec - usec <= Time.get_ticks_usec() - began
			and store.read(candidate._binding.entity, &"decision_tick") == view.tick)
	view.tick += 1
	candidate.begin(STEP, Vector3.ZERO, false, view)
	runtime.clock_query = runtime.actor_query
	candidate.decide(controller, STEP)
	_check("clock_delivery_denied_after_begin", controller.calls == before + 2 and candidate._clock_output == null
			and candidate._last_decision == view.tick and not candidate.begin(STEP, Vector3.ZERO, false, view))
	runtime.clock_query = old_query
	host.free()


func _next_due(tick: int, phase: int, rate: int) -> int:
	var next := tick + 1
	while not Schedule.due(next, phase, rate, Engine.physics_ticks_per_second):
		next += 1
	return next


## Replay the existing phase rule against live ActorLOD at a fixed far level.
## Only reschedule work when delivered. Urgency can arrive after a quiet query.
func _compare_chunk_filters(actor: Node3D) -> void:
	var store := SlimeECS.new()
	store.configure(65)
	store.define(&"decide", 0, 0)
	store.define(&"pose", 0, 0)
	var query := store.compile_query([&"decide", &"pose"])
	var ids := store.spawn_many(70, {&"decide": 0, &"pose": 0})
	var members: Array[Lod] = []
	for i in ids.size():
		var item := Lod.new()
		item.identity = i + 1
		actor.add_child(item)
		members.append(item)
	var view := Schedule.View.new()
	view.eye = Vector3.RIGHT * 90.0
	var equal := true
	for tick in range(1, 121):
		view.tick = tick
		var urgent := 65 if tick == 31 else -1
		if urgent >= 0:
			store.select_due(query, &"decide", tick)
			store.write(ids[urgent], &"decide", tick)
			store.write(ids[urgent], &"pose", tick)
		var decisions := PackedInt64Array()
		var poses := PackedInt64Array()
		for i in ids.size():
			var item := members[i]
			if item.begin(STEP, view.eye, i == urgent, view):
				decisions.append(ids[i])
				item._last_decision = tick
			if item.pose_due:
				poses.append(ids[i])
		for mode in 4:
			store.set_chunk_filter(mode)
			equal = equal and store.select_due(query, &"decide", tick) == decisions
			equal = equal and store.select_due(query, &"pose", tick) == poses
		for i in ids.size():
			if ids[i] in decisions:
				store.write(ids[i], &"decide", _next_due(tick, members[i]._phase, Schedule.ROUTINE[Schedule.Level.FAR]))
			if ids[i] in poses:
				store.write(ids[i], &"pose", _next_due(tick, members[i]._phase, Schedule.POSE[Schedule.Level.FAR]))
	for item in members:
		item.free()
	_check("chunk_filter_phase_replay", equal)


func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(100, 0, 0)
	var actor := Node3D.new()
	root.add_child(actor)
	_compare_schedule(actor)
	_compare_schedule(actor, true)
	await _check_entity_phase()
	_compare_chunk_filters(actor)
	var lod := Lod.new()
	lod.attach(actor, ["rabbit", Vector3(11, 2, 8)])
	_check("attached_identity", lod.get_parent() == actor and lod.identity == hash(["rabbit", Vector3(11, 2, 8)]))
	var other := Lod.new()
	other.identity = hash(["hen", Vector3(9, 2, 3)])
	actor.add_child(other)
	var repeat := Lod.new()
	repeat.attach(actor, ["rabbit", Vector3(11, 2, 8)])
	_check("stable_phase", lod._phase == repeat._phase and lod._phase == lod.identity % 60)
	other.free()
	repeat.free()
	var ai := Selector.new()
	ai.register(&"walk", _score, _walk)
	await physics_frame
	_check("player_boundary", lod.begin(STEP, Vector3(24, 0, 0), false) and lod.near and lod.pose_due)
	camera.position.x = 24.0
	_check("camera_boundary", lod.begin(STEP, Vector3(100, 0, 0), false) and lod.near and lod.pose_due)
	camera.position.x = 100.0
	lod.begin(STEP, Vector3(24.01, 0, 0), false)
	_check("cut_not_offscreen", not lod.near and not lod.sleeping)
	# Supply one completed draw explicitly so the same offscreen path
	# can be exercised by the headless suite.
	var view := Schedule.View.new()
	view.eye = camera.global_position
	view.camera_id = camera.get_instance_id()
	view.visibility_known = true
	view.tick = Engine.get_physics_frames()
	view.draw = lod._added_draw
	lod.begin(STEP, Vector3(24.01, 0, 0), false, view)
	_check("new_notifier", not lod.sleeping)
	view.draw += 1
	lod.begin(STEP, Vector3(24.01, 0, 0), false, view)
	_check("offscreen", not lod.near and lod.sleeping and not lod.pose_due)
	var hidden_decisions := 0
	for tick in 60:
		await physics_frame
		view.tick = Engine.get_physics_frames()
		hidden_decisions += int(lod.begin(STEP, Vector3(25, 0, 0), false, view))
	_check("offscreen_fallback", hidden_decisions == 1 and not lod.pose_due)
	lod.begin(STEP, Vector3.RIGHT * 65, false, view)
	_check("hidden_far_rate", lod.sleeping and is_equal_approx(lod.pose_interval, 1.0 / 10.0))
	lod.begin(STEP, Vector3.RIGHT * 25, false, view)
	_check("hidden_medium_rate", lod.sleeping and is_equal_approx(lod.pose_interval, 1.0 / 30.0))
	view.visibility_known = false
	_check("cut_wakes", lod.begin(STEP, Vector3(25, 0, 0), false, view)
			and lod.pose_due and not lod.sleeping)
	_check("interrupt", lod.begin(STEP, Vector3.INF, true) and lod.pose_due)
	for meters: int in [24, 25, 64, 65]:
		var player := Vector3.RIGHT * meters
		_moves = 0
		_scores = 0
		var poses := 0
		for tick in 60:
			await physics_frame
			view.tick = Engine.get_physics_frames()
			if lod.begin(STEP, player, false, view):
				lod.decide(ai, STEP)
			else:
				ai.execute(STEP)
			poses += int(lod.pose_due)
		_check("distance_%d" % meters, _scores == (60 if meters == 24 else 15 if meters <= 64 else 5)
				and poses == (60 if meters == 24 else 30 if meters <= 64 else 10) and _moves == 60)
	await physics_frame
	view.tick = Engine.get_physics_frames()
	_check("promotion", lod.begin(STEP, Vector3.RIGHT * 50, false, view) and lod.pose_due)
	if RenderingServer.get_rendering_device():
		await RenderingServer.frame_post_draw
		await physics_frame
		lod.begin(STEP, Vector3.RIGHT * 50, false)
		_check("rendered_offscreen", lod.sleeping)
		camera.look_at(actor.global_position)
		_check("turn_wakes", lod.begin(STEP, Vector3.RIGHT * 50, false) and lod.pose_due)
		for i in 3:
			await RenderingServer.frame_post_draw
			await physics_frame
			lod.begin(STEP, Vector3.RIGHT * 50, false)
		_check("remains_visible", lod.is_on_screen() and not lod.sleeping)
	var runtime := preload("res://scripts/activity/runtime.gd").new()
	runtime.attach(actor)
	var live := Lod.new()
	live.prefer_near = true
	actor.add_child(live)
	view.visibility_known = false
	live.begin(STEP, Vector3.INF, false, view)
	_check("stage_rates", runtime.request({"routine": [60, 12, 4, 1, 0], "pose": [60, 24, 8, 0, 0]}))
	await process_frame
	await physics_frame
	var choices := 0
	var updates := 0
	for i in 60:
		view.tick += 1
		choices += int(live.begin(STEP, Vector3.INF, false, view))
		updates += int(live.pose_due)
	_check("live_rates", choices == 4 and updates == 8 and is_equal_approx(live.pose_interval, 0.125))
	runtime.watch(&"split", true)
	view.tick += 1
	view.eye = Vector3.RIGHT * 40
	live.begin(STEP, Vector3.RIGHT * 100, false, view, Lod.Mode.PAUSABLE)
	_check("far_sim_medium_pose", live.level == Schedule.Level.FAR and live.visual_level == Schedule.Level.MEDIUM)
	_check("separate_audit", runtime.audit.routine.levels[Schedule.Level.FAR] == 1
			and runtime.audit.pose.levels[Schedule.Level.MEDIUM] == 1)
	for i in 2:
		view.tick += 1
		live.begin(STEP, Vector3.ZERO, false, view, Lod.Mode.ACTIVE)
	_check("near_still_audited", runtime.audit.routine.levels[Schedule.Level.FULL] == 2)
	runtime.watch(&"split", false)
	view.eye = Vector3.RIGHT * 100
	view.tick += 1
	live.begin(STEP, Vector3.RIGHT * 40, false, view, Lod.Mode.ACTIVE)
	_check("medium_sim_far_pose", live.level == Schedule.Level.MEDIUM and live.visual_level == Schedule.Level.FAR)
	view.visibility_known = true
	view.draw = live._added_draw + 1
	view.tick += 1
	live.begin(STEP, Vector3.RIGHT * 64, false, view, Lod.Mode.PAUSABLE)
	_check("hidden_active_boundary", live.sleeping and live.level == Schedule.Level.BACKGROUND)
	view.tick += 1
	_check("dormant", not live.begin(STEP, Vector3.RIGHT * 65, false, view, Lod.Mode.PAUSABLE)
			and live.level == Schedule.Level.DORMANT and not live.pose_due)
	view.tick += 1
	_check("urgent_hidden", live.begin(STEP, Vector3.RIGHT * 65, true, view, Lod.Mode.PAUSABLE)
			and live.level == Schedule.Level.FULL and live.pose_due and live.pose_interval == 0.0)
	view.tick += 1
	live.begin(STEP, Vector3.RIGHT * 65, false, view, Lod.Mode.PAUSABLE)
	view.tick += 1
	view.visibility_known = false
	_check("resume_once", live.begin(STEP, Vector3.RIGHT * 65, false, view, Lod.Mode.PAUSABLE)
			and live.pose_due and live.pose_delta == STEP)
	view.tick += 1
	view.visibility_known = true
	view.eye = Vector3.RIGHT * 24
	_check("close_camera", live.begin(STEP, Vector3.RIGHT * 100, false, view, Lod.Mode.PAUSABLE)
			and live.near and live.pose_due and live.pose_interval == 0.0)
	var phase := live._phase
	live._last_decision = view.tick
	live._added_draw = -20
	live._elapsed = 2.0
	actor.remove_child(live)
	actor.add_child(live)
	view.eye = Vector3.RIGHT * 100
	view.draw = Engine.get_frames_drawn()
	_check("rebind_before_draw", not live.begin(STEP, Vector3.RIGHT * 100, false, view, Lod.Mode.PAUSABLE)
			and live._phase == phase and not live.sleeping and live.pose_due and live.pose_delta == STEP)
	view.tick += 1
	view.draw += 1
	_check("new_draw_may_suspend", not live.begin(STEP, Vector3.RIGHT * 100, false, view, Lod.Mode.PAUSABLE)
			and live.level == Schedule.Level.DORMANT)
	actor.free()
	_check("cleanup", get_nodes_in_group(Lod.GROUP).is_empty())
	quit(0 if _ok else 1)


func _score() -> float:
	_scores += 1
	return 1.0


func _walk(delta: float) -> void:
	_moves += int(is_equal_approx(delta, STEP))
