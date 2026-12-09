extends SceneTree

var _frames := 0
var _room: Node
var _slime: SoftBody3D
var _start_x := 0.0
var _moved := 0.0
var _cruise_x := 0.0
var _cruise_speed := 0.0
var _jump_peak := 0.0
var _phase := "settle"
var _phase_frames := 0

func _initialize() -> void:
	_room = load("res://scenes/test_room.tscn").instantiate()
	root.add_child(_room)
	_slime = _room.get_node("Slime")
	_slime.position = Vector3(0, 2.0, 0)
	print("=== TEST: movement + jump ===")

func _physics_process(_delta: float) -> bool:
	_frames += 1
	_phase_frames += 1
	var c := _center()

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
				_cruise_speed = (c.x - _cruise_x) / (30.0 / 60.0)
				_phase = "rest"
				_phase_frames = 0
		"rest":
			if _phase_frames >= 60:
				_phase = "jump"
				_phase_frames = 0
				_jump_peak = c.y
				Input.action_press("jump")
		"jump":
			_jump_peak = max(_jump_peak, c.y)
			if _phase_frames == 3:
				Input.action_release("jump")
			if _phase_frames >= 150:
				_finish(c.y)
				return true

	if _frames > 2000:
		_finish(c.y)
		quit(1)
		return true
	return false



func _finish(final_y: float) -> void:
	print("moved_dx=%.3f (start_x=%.3f) cruise=%.2fm/s" % [_moved, _start_x, _cruise_speed])
	print("jump_peak_y=%.3f rest_y=%.3f rise=%.3f" % [
		_jump_peak, final_y, _jump_peak - final_y
	])
	print("PASS_move=%s (dx>0.3)" % str(_moved > 0.3))
	print("PASS_cruise=%s (1.5-4.0m/s)" % str(_cruise_speed > 1.5 and _cruise_speed < 4.0))
	print("PASS_jump=%s (rise>0.15)" % str(_jump_peak - final_y > 0.15))
	quit(0)

func _center() -> Vector3:
	var n: int = _slime.point_count()
	var sum := Vector3.ZERO
	for i in n:
		sum += _slime.get_point_transform(i)
	return sum / n
