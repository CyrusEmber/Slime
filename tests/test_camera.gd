extends "res://tests/batch_case.gd"

var _frames := 0
var _room: Node
var _slime: SoftBody3D
var _cam: Camera3D
var _out_of_view := 0
var _max_jump := 0.0
var _prev_cam := Vector3.ZERO

func _initialize() -> void:
	_room = preload("res://scripts/gen/preset.gd").build("test_room")
	root.add_child(_room)
	_slime = _room.get_node("Slime")
	_cam = _room.get_node("Camera3D")
	_slime.position = Vector3(0, 2.0, 0)
	print("=== TEST: camera follow ===")

func _physics_process(delta: float) -> bool:
	_frames += 1
	if _frames == 2:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		var startup_free := Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
		_cam._input(click)
		if not _cam.current or not startup_free or Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
			push_error("Automated camera must leave the mouse free at startup and after a click")
			_case_done(1)
			return false
		print("PASS_mouse_free=true")
		Input.action_press("move_right")
	if _frames == 200:
		Input.action_release("move_right")
		Input.action_press("move_forward")
	if _frames == 320:
		Input.action_release("move_forward")
	if _frames > 30 and _frames < 320:
		var c: Vector3 = _slime.body_center()
		if not _cam.is_position_in_frustum(c):
			_out_of_view += 1
		var d := _cam.global_position.distance_to(_prev_cam)
		_max_jump = max(_max_jump, d)
	_prev_cam = _cam.global_position
	if _frames == 380:
		_finish()
		_case_done(0)
		return false
	if _frames > 1000:
		_finish()
		_case_done(1)
		return false
	return false

func _finish() -> void:
	var c: Vector3 = _slime.body_center()
	print("slime_center=%s cam_pos=%s" % [c, _cam.global_position])
	print("out_of_view_frames=%d max_cam_step=%.4f (%.1f m/s)" % [
		_out_of_view, _max_jump, _max_jump * 60.0
	])
	print("PASS_in_view=%s" % str(_out_of_view == 0))
	print("PASS_no_jitter=%s (max step < 0.3m)" % str(_max_jump < 0.3))
	print("PASS_distance=%s (4.0-9.0m)" % str(
		_cam.global_position.distance_to(c) > 4.0 and _cam.global_position.distance_to(c) < 9.0
	))
