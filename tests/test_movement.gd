extends "res://tests/batch_case.gd"

var _frames := 0
var _room: Node
var _slime: SoftBody3D
var _start_x := 0.0
var _moved := 0.0
var _cruise_x := 0.0
var _cruise_speed := 0.0
var _rest_y := 0.0
var _rest_height := 0.0
var _charged_height := 0.0
var _lowest_while_charging := INF
var _hold_peak := 0.0
var _tap_rest_y := 0.0
var _tap_peak := 0.0
var _jump_peak := 0.0
var _phase := "settle"
var _phase_frames := 0

func _initialize() -> void:
	_room = preload("res://scripts/gen/preset.gd").build("test_room")
	_slime = _room.get_node("Slime")
	root.add_child(_room)
	print("=== TEST: movement + jump ===")

func _physics_process(delta: float) -> bool:
	_frames += 1
	_phase_frames += 1
	var c: Vector3 = _slime.body_center()

	match _phase:
		"settle":
			if _phase_frames >= 120:
				_start_x = c.x
				_phase = "move"
				_phase_frames = 0
				Input.action_press("move_right")
		"move":
			if _phase_frames == 90:
				_cruise_x = c.x
			if _phase_frames == 120:
				Input.action_release("move_right")
				_moved = c.x - _start_x
				_cruise_speed = (c.x - _cruise_x) / (30.0 * delta)
				_slime.free()
				_slime = preload("res://tests/jump_body.gd").spawn(_room, c)
				_room.get_node("Camera3D").retarget(_slime, c)
				_phase = "rest"
				_phase_frames = 0
		"rest":
			if _phase_frames >= 60:
				_phase = "tap"
				_phase_frames = 0
				_tap_rest_y = c.y
				_tap_peak = c.y
				Input.action_press("jump")
		"tap":
			_tap_peak = maxf(_tap_peak, c.y)
			if _phase_frames == 3:
				Input.action_release("jump")
			if _phase_frames >= 150:
				_phase = "charge"
				_phase_frames = 0
				_rest_y = c.y
				_rest_height = _height()
				_hold_peak = c.y
				Input.action_press("jump")
		"charge":
			_hold_peak = maxf(_hold_peak, c.y)
			var bounds := _height_bounds()
			_lowest_while_charging = minf(_lowest_while_charging, bounds.x)
			if _phase_frames >= Engine.physics_ticks_per_second:
				_charged_height = bounds.y - bounds.x
				_jump_peak = c.y
				_phase = "charged_jump"
				_phase_frames = 0
				Input.action_release("jump")
		"charged_jump":
			_jump_peak = maxf(_jump_peak, c.y)
			if _phase_frames >= 150:
				_case_done(0 if _report_results() else 1)

	if _frames > 2000:
		_report_results()
		_case_done(1)
	return false

func _report_results() -> bool:
	var tap_rise := _tap_peak - _tap_rest_y
	var charged_rise := _jump_peak - _rest_y
	var moved := _moved > 0.3
	var cruised := _cruise_speed > 1.5 and _cruise_speed < 4.0
	var squeezed := _charged_height < _rest_height * 0.85
	var stayed_down := _hold_peak - _rest_y < 0.06
	var stayed_above_floor := _lowest_while_charging > 0.05
	var tapped := tap_rise > 0.15
	var launched := charged_rise > tap_rise + 0.35
	print("moved_dx=%.3f (start_x=%.3f) cruise=%.2fm/s" % [_moved, _start_x, _cruise_speed])
	print("rest_height=%.3f charged_height=%.3f tap_rise=%.3f charged_rise=%.3f" % [
		_rest_height, _charged_height, tap_rise, charged_rise
	])
	print("PASS_move=%s (dx>0.3)" % str(moved))
	print("PASS_cruise=%s (1.5-4.0m/s)" % str(cruised))
	print("PASS_charge_squeezes=%s (at least 15%% shorter)" % str(squeezed))
	print("PASS_hold_stays_down=%s" % str(stayed_down))
	print("PASS_charge_stays_above_floor=%s (lowest point %.3f m, floor top 0.1 m)" % [
		str(stayed_above_floor), _lowest_while_charging
	])
	print("PASS_tap_jump=%s (rise>0.15)" % str(tapped))
	print("PASS_charged_jump=%s (at least 0.35 m higher than tap)" % str(launched))
	return moved and cruised and squeezed and stayed_down and stayed_above_floor and tapped and launched

func _height() -> float:
	var bounds := _height_bounds()
	return bounds.y - bounds.x

func _height_bounds() -> Vector2:
	var low := INF
	var high := -INF
	for i in _slime.point_count():
		var y := _slime.get_point_transform(i).y
		low = minf(low, y)
		high = maxf(high, y)
	return Vector2(low, high)
