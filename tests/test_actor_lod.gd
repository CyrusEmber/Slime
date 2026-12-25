extends SceneTree

const Lod := preload("res://scripts/ai/actor_lod.gd")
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


func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(100, 0, 0)
	var actor := Node3D.new()
	root.add_child(actor)
	var lod := Lod.new()
	actor.add_child(lod)
	var ai := Selector.new()
	ai.register(&"walk", _score, _walk)
	await physics_frame
	lod._rendered = true
	_check("player_boundary", lod.begin(STEP, Vector3(24, 0, 0), false) and lod.near and lod.pose_due)
	camera.position.x = 24.0
	_check("camera_boundary", lod.begin(STEP, Vector3(100, 0, 0), false) and lod.near and lod.pose_due)
	camera.position.x = 100.0
	lod.begin(STEP, Vector3(24.01, 0, 0), false)
	_check("offscreen", not lod.near and lod.sleeping and not lod.pose_due)
	var hidden_decisions := 0
	for tick in 60:
		await physics_frame
		hidden_decisions += int(lod.begin(STEP, Vector3(25, 0, 0), false))
	_check("offscreen_fallback", hidden_decisions == 1 and not lod.pose_due)
	_check("interrupt", lod.begin(STEP, Vector3.INF, true) and lod.pose_due)
	lod._rendered = false
	for meters: int in [24, 25, 64, 65]:
		var player := Vector3.RIGHT * meters
		_moves = 0
		_scores = 0
		var poses := 0
		for tick in 60:
			await physics_frame
			if lod.begin(STEP, player, false):
				lod.decide(ai, STEP)
			else:
				ai.execute(STEP)
			poses += int(lod.pose_due)
		_check("distance_%d" % meters, _scores == (60 if meters == 24 else 15 if meters <= 64 else 5)
				and poses == (60 if meters == 24 else 30 if meters <= 64 else 10) and _moves == 60)
	actor.free()
	_check("cleanup", get_nodes_in_group(Lod.GROUP).is_empty())
	quit(0 if _ok else 1)


func _score() -> float:
	_scores += 1
	return 1.0


func _walk(delta: float) -> void:
	_moves += int(is_equal_approx(delta, STEP))
