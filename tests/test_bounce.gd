extends "res://tests/batch_case.gd"

const LAUNCHES := 12
const LAUNCH_SPEED := 3.5
const SETTLE_FRAMES := 60

var _frames := 0
var _room: Node
var _slime: SoftBody3D
var _prev_c := Vector3(0, 2.0, 0)
var _prev_vy := 0.0
var _apexes: Array[float] = []
var _last_low := 0.0
var _worst_pen := 0.0
var _contact_frames := 0
var _wait_apex := false
var _done := false

func _initialize() -> void:
	print("=== TEST 4: 12 consecutive collisions ===")
	_room = preload("res://scripts/gen/preset.gd").build("test_room")
	_slime = _room.get_node("Slime")
	_slime.position = Vector3(0, 2.0, 0)
	root.add_child(_room)

func _physics_process(delta: float) -> bool:
	if _done:
		return false
	_frames += 1
	var c := _center()
	var vy := (c.y - _prev_c.y) / delta
	var low := _lowest()
	_worst_pen = max(_worst_pen, 0.1 - low)
	if low < 0.105:
		_contact_frames += 1
	else:
		_contact_frames = 0

	if _frames > 20:
		if _wait_apex:
			if _prev_vy > 0.05 and vy <= 0.05:
				_apexes.append(_prev_c.y)
				print("  bounce %2d apex_y=%.3f impact_low=%.3f" % [
					_apexes.size(), _prev_c.y, _last_low
				])
				_wait_apex = false
				if _apexes.size() >= LAUNCHES:
					_finish()
					return false
		elif _contact_frames >= SETTLE_FRAMES and absf(vy) < 0.15:
			_slime.apply_central_impulse(Vector3.UP * LAUNCH_SPEED)
			_contact_frames = 0
			_wait_apex = true
			_last_low = low

	_prev_c = c
	_prev_vy = vy
	if _frames > 3000:
		_case_done(1)
	return false

func _finish() -> void:
	_done = true
	var lo: float = _apexes.min()
	var hi: float = _apexes.max()
	var first := 0.0
	var last := 0.0
	for i in 4:
		first += _apexes[i]
		last += _apexes[_apexes.size() - 4 + i]
	first /= 4.0
	last /= 4.0
	var drift := last - first
	print("--- result ---")
	print("bounces=%d frames=%d (%.1fs)" % [_apexes.size(), _frames, _frames / 60.0])
	print("apex range=%.3f..%.3f spread=%.3f" % [lo, hi, hi - lo])
	print("first4_mean=%.3f last4_mean=%.3f drift=%.3f" % [first, last, drift])
	print("worst_penetration=%.4f" % _worst_pen)
	var enough_collisions := _apexes.size() >= 10
	var repeated := absf(drift) < 0.15
	var retained_energy := last > first * 0.6
	var stable := _worst_pen < 0.05
	print("PASS_10plus_collisions=%s" % enough_collisions)
	print("PASS_no_error_accumulation=%s" % repeated)
	print("PASS_no_energy_decay=%s" % retained_energy)
	print("PASS_no_explosion=%s" % stable)
	_case_done(0 if enough_collisions and repeated and retained_energy and stable else 1)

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
