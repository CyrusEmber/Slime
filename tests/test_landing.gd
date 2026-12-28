extends "res://tests/batch_case.gd"

## Drops the slime from 4 m twice: once with the default landing_restitution
## and once with 1.0. Reports the first rebound height and settle time of each
## drop, so the parameter's effect is visible and regressions show up.

const DROP_HEIGHT := 4.0
const DROP_RESTITUTION := 0.15
const FREE_RESTITUTION := 1.0
const SETTLE_SPEED := 0.05
const SETTLE_FRAMES := 30
const STAGE_LIMIT := 600
const Island := preload("res://scripts/gen/islet.gd")

var _stage := 0
var _stage_frames := 0
var _slime: SoftBody3D
var _prev_c := Vector3.ZERO
var _falling := false
var _rebounding := false
var _low_y := INF
var _apex_y := -INF
var _calm_frames := 0
var _settle_frame := -1
var _rebound_rise := -1.0
var _worst_pen := 0.0
var _results: Array[Dictionary] = []

func _initialize() -> void:
	print("=== TEST: landing absorption ===")
	_spawn(0.0, DROP_RESTITUTION)

func _spawn(x: float, restitution: float) -> void:
	var room: Node = preload("res://scripts/gen/preset.gd").build("test_room")
	# Use the island's body for the island landing profile on level ground.
	var tunable_slime := room.get_node("Slime") as SoftBody3D
	# Release the unused material before freeing the body in headless mode.
	tunable_slime.set_surface_override_material(0, null)
	room.remove_child(tunable_slime)
	tunable_slime.queue_free()
	var slime := Island.create_player_slime()
	room.add_child(slime)
	slime.position = Vector3(x, DROP_HEIGHT, 0)
	slime.set("landing_restitution", restitution)
	root.add_child(room)
	_slime = slime
	_prev_c = Vector3(x, DROP_HEIGHT, 0)
	_falling = false
	_rebounding = false
	_low_y = _prev_c.y
	_apex_y = -INF
	_calm_frames = 0
	_settle_frame = -1
	_rebound_rise = -1.0
	_stage_frames = 0

func _physics_process(delta: float) -> bool:
	_stage_frames += 1
	var c := _center()
	var vy := (c.y - _prev_c.y) / delta
	_worst_pen = max(_worst_pen, 0.1 - _lowest())
	_low_y = min(_low_y, c.y)

	if vy < -0.1:
		_falling = true
	if _falling and vy > SETTLE_SPEED and not _rebounding:
		_rebounding = true
		_apex_y = c.y
	if _rebounding:
		_apex_y = max(_apex_y, c.y)
		if vy <= SETTLE_SPEED:
			_rebounding = false
			if _rebound_rise < 0.0:
				_rebound_rise = _apex_y - _low_y
	if _falling and absf(vy) < SETTLE_SPEED:
		_calm_frames += 1
		if _calm_frames >= SETTLE_FRAMES and _settle_frame < 0:
			_settle_frame = _stage_frames
	else:
		_calm_frames = 0

	_prev_c = c
	if _settle_frame > 0 or _stage_frames > STAGE_LIMIT:
		_record()
		return _advance()
	return false

func _record() -> void:
	_results.append({
		"restitution": _slime.get("landing_restitution"),
		"rebound_rise": _rebound_rise,
		"settle_frame": _settle_frame,
	})
	print("  restitution=%.2f rebound_rise=%.3f settle_frame=%d" % [
		_results[-1]["restitution"], _results[-1]["rebound_rise"], _results[-1]["settle_frame"]
	])

func _advance() -> bool:
	if _stage == 0:
		var room := _slime.get_parent()
		root.remove_child(room)
		room.queue_free()
		_stage = 1
		_spawn(0.0, FREE_RESTITUTION)
		return false
	var drop: Dictionary = _results[0]
	var free: Dictionary = _results[1]
	print("--- result ---")
	print("worst_penetration=%.4f" % _worst_pen)
	var absorbed: bool = drop["rebound_rise"] >= 0.0 and drop["rebound_rise"] < 0.30
	var settles: bool = drop["settle_frame"] > 0
	var param_matters: bool = free["rebound_rise"] > drop["rebound_rise"]
	var stable := _worst_pen < 0.05
	print("PASS_absorbed=%s (rebound_rise<0.30)" % absorbed)
	print("PASS_settles=%s (settle_frame>0)" % settles)
	print("PASS_param_matters=%s (free rebound>%.2f)" % [param_matters, drop["rebound_rise"]])
	print("PASS_no_explosion=%s (pen<0.05)" % stable)
	_case_done(0 if absorbed and settles and param_matters and stable else 1)
	return false

func _center() -> Vector3:
	var n: int = _slime.point_count()
	var sum := Vector3.ZERO
	for i in n:
		sum += _slime.get_point_transform(i)
	return sum / n

func _lowest() -> float:
	var n: int = _slime.point_count()
	var m := INF
	for i in n:
		m = min(m, _slime.get_point_transform(i).y)
	return m
