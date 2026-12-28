extends "res://tests/batch_case.gd"

const SPEED_CAP := 1.5
const TARGET_VX := 1.0
const IMPACT_FRAMES := 150
const PUSH_FRAMES := 400

var _phase := "impact"
var _frames := 0
var _room: Node
var _slime: SoftBody3D
var _box: RigidBody3D
var _box_start := Vector3.ZERO
var _boxes_peak_speed := 0.0
var _worst_overlap := 0.0
var _phase_frames := 0
var _prev_c := Vector3.ZERO
var _done := false
var _checks_passed := true

func _check(label: String, passed: bool) -> void:
	print("%s=%s" % [label, passed])
	_checks_passed = _checks_passed and passed

func _initialize() -> void:
	print("=== TEST 6: slime vs rigidbox (mass=1.0, target_vx=%.1f) ===" % TARGET_VX)
	_spawn(
		Vector3(0.55, 3.0, 0), Vector3(0, 0.5, 0)
	)

func _spawn(slime_pos: Vector3, box_pos: Vector3) -> void:
	_room = preload("res://scripts/gen/preset.gd").build("test_room")
	_slime = _room.get_node("Slime")
	_box = _room.get_node("Box")
	_slime.position = slime_pos
	_box.position = box_pos
	root.add_child(_room)
	_box_start = box_pos
	_phase_frames = 0
	_prev_c = slime_pos

func _physics_process(delta: float) -> bool:
	if _done:
		return false
	_frames += 1
	_phase_frames += 1
	_boxes_peak_speed = max(_boxes_peak_speed, _box.linear_velocity.length())
	_track_overlap()
	var c := _center()

	if _phase == "impact":
		if _phase_frames >= IMPACT_FRAMES:
			var d := _box.global_position - _box_start
			print("phase A impact: box_delta=(%.3f,%.3f,%.3f) peak_speed=%.2f" % [d.x, d.y, d.z, _boxes_peak_speed])
			_check("A_PASS_not_flung", _boxes_peak_speed < 3.0 and d.length() < 2.0)
			_phase = "push"
			_boxes_peak_speed = 0.0
			_spawn(Vector3(-1.2, 0.6, 0), Vector3(0.6, 0.5, 0))
			return false
		_prev_c = c
		return _frames > 3000

	if _phase_frames > 20 and _phase_frames < PUSH_FRAMES - 80 and c.x < _box.global_position.x - 0.78:
		var vel := (c - _prev_c) / delta
		var dv := Vector3(TARGET_VX, 0, 0) - vel
		dv.x = clampf(dv.x, -SPEED_CAP, SPEED_CAP)
		_slime.apply_central_impulse(dv * _slime.total_mass * 0.5)
	if _phase_frames >= PUSH_FRAMES:
		var d := _box.global_position - _box_start
		print("phase B push: box_delta=(%.3f,%.3f,%.3f) slime_x=%.3f peak_speed=%.2f" % [d.x, d.y, d.z, c.x, _boxes_peak_speed])
		print("worst_overlap=%.4f" % _worst_overlap)
		_check("B_PASS_moves", d.x > 0.05)
		_check("B_PASS_not_launched", _boxes_peak_speed < 3.0)
		_check("B_PASS_box_on_ground", absf(_box.global_position.y - 0.5) < 0.15)
		_check("PASS_no_penetration", _worst_overlap < 0.1)
		_done = true
		_case_done(0 if _checks_passed else 1)
		return false

	_prev_c = c
	if _frames > 3000:
		_case_done(1)
	return false

func _center() -> Vector3:
	var n: int = _slime.point_count()
	var sum := Vector3.ZERO
	for i in n:
		sum += _slime.get_point_transform(i)
	return sum / n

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
