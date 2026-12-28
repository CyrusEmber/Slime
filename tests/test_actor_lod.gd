extends SceneTree

const Lod := preload("res://scripts/ai/actor_lod.gd")
const Schedule := preload("res://scripts/activity/schedule.gd")
const Selector := preload("res://scripts/ai/utility_selector.gd")
const STEP := 1.0 / 60.0

var _ok := true
var _moves := 0
var _scores := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, passed: bool) -> void:
	print("PASS_", label, "=", passed)
	_ok = _ok and passed


func _compare_schedule(actor: Node3D) -> void:
	var backend := Lod.Queries.actors
	if not backend:
		_check("native_schedule_available", OS.get_environment("SLIME_REQUIRE_ACTIVITY_STEPS") != "1")
		return
	var reference := Lod.new()
	var native := Lod.new()
	for item in [reference, native]:
		item.identity = 13
		actor.add_child(item)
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
	_check("native_schedule_parity", equal)
	native.free()
	reference.free()


func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(100, 0, 0)
	var actor := Node3D.new()
	root.add_child(actor)
	_compare_schedule(actor)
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
	actor.free()
	_check("cleanup", get_nodes_in_group(Lod.GROUP).is_empty())
	quit(0 if _ok else 1)


func _score() -> float:
	_scores += 1
	return 1.0


func _walk(delta: float) -> void:
	_moves += int(is_equal_approx(delta, STEP))
