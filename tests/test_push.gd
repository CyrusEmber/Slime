extends "res://tests/batch_case.gd"

var _frames := 0
var _room: Node
var _slime: SoftBody3D
var _box: RigidBody3D
var _box_start := Vector3.ZERO
var _box_peak := 0.0
var _worst_overlap := 0.0
var _phase := "settle"
var _phase_frames := 0
var _slime_start_x := 0.0

func _initialize() -> void:
	_room = preload("res://scripts/gen/preset.gd").build("test_room")
	root.add_child(_room)
	_slime = _room.get_node("Slime")
	_box = _room.get_node("Box")
	_slime.position = Vector3(-1.6, 0.6, 0)
	_box.position = Vector3(0.6, 0.5, 0)
	_box_start = Vector3(0.6, 0.5, 0)
	print("=== TEST: push box via controller input ===")

func _physics_process(_delta: float) -> bool:
	_frames += 1
	_phase_frames += 1
	if _slime == null or not _slime.is_inside_tree():
		return false
	_box_peak = max(_box_peak, _box.linear_velocity.length())
	_track_overlap()

	match _phase:
		"settle":
			if _phase_frames == 90:
				_slime_start_x = _slime.body_center().x
			if _phase_frames >= 120:
				_phase = "push"
				_phase_frames = 0
				Input.action_press("move_right")
		"push":
			if _phase_frames >= 180:
				Input.action_release("move_right")
				_finish()
				return false
	if _frames > 1200:
		_case_done(1)
	return false

func _finish() -> void:
	var d := _box.global_position - _box_start
	var sc: Vector3 = _slime.body_center()
	print("slime_moved=%.2f box_delta=(%.3f,%.3f,%.3f) peak=%.2f" % [
		sc.x - _slime_start_x, d.x, d.y, d.z, _box_peak
	])
	print("worst_overlap=%.4f" % _worst_overlap)
	print("PASS_pushed=%s (dx>0.1)" % str(d.x > 0.1))
	print("PASS_not_launched=%s (peak<3.5m/s)" % str(_box_peak < 3.5))
	print("PASS_stays_on_ground=%s" % str(absf(_box.global_position.y - 0.5) < 0.15))
	print("PASS_contact_clean=%s (overlap<0.05)" % str(_worst_overlap < 0.05))
	_case_done(0)

func _track_overlap() -> void:
	var half := 0.5
	var c := _box.global_position
	var n: int = _slime.point_count()
	for i in n:
		var p: Vector3 = _slime.get_point_transform(i)
		var d := p - c
		if absf(d.x) < half and absf(d.y) < half and absf(d.z) < half:
			var depth := minf(half - absf(d.x), minf(half - absf(d.y), half - absf(d.z)))
			_worst_overlap = max(_worst_overlap, depth)
