extends SceneTree

var _frames := 0
var _room: Node
var _slime: SoftBody3D
var _interaction: Node
var _hit := Vector3.ZERO
var _indent_before := 0.0
var _indent_after := 0.0
var _max_extent := 0.0
var _phase := "settle"
var _phase_frames := 0
var _center := Vector3.ZERO

func _initialize() -> void:
	_room = preload("res://scripts/gen/preset.gd").build("test_room")
	root.add_child(_room)
	_slime = _room.get_node("Slime")
	_interaction = _room.get_node("Slime/Interaction")
	_slime.position = Vector3(0, 2.0, 0)
	print("=== TEST: poke ===")

func _physics_process(_delta: float) -> bool:
	_frames += 1
	_phase_frames += 1
	if _slime == null or not _slime.is_inside_tree():
		return false
	_center = _slime.body_center()

	match _phase:
		"settle":
			if _phase_frames >= 120:
				_hit = _rightmost()
				_indent_before = _hit.x
				_phase = "poke"
				_phase_frames = 0
				_interaction.call("_apply_poke", _hit, Vector3.LEFT)
				print("poke at %s, points=%d" % [_hit, _slime.point_count()])
		"poke":
			_max_extent = max(_max_extent, _max_distance())
			if _phase_frames == 6:
				_indent_after = _rightmost().x
			if _phase_frames >= 90:
				_finish()
				return true
	if _frames > 1000:
		quit(1)
	return false

func _finish() -> void:
	var recovered := _rightmost().x
	print("hit_x=%.3f indent6_x=%.3f recovered_x=%.3f" % [
		_indent_before, _indent_after, recovered
	])
	print("max_point_distance_from_center=%.3f" % _max_extent)
	print("PASS_dent=%s (inward>0.02m)" % str(_indent_before - _indent_after > 0.02))
	print("PASS_recover=%s (back within 0.05m)" % str(absf(recovered - _indent_before) < 0.05))
	print("PASS_no_explosion=%s (max_extent<2.0)" % str(_max_extent < 2.0))
	quit(0)

func _rightmost() -> Vector3:
	var n: int = _slime.point_count()
	var best := Vector3.ZERO
	var bx := -INF
	for i in n:
		var p: Vector3 = _slime.get_point_transform(i)
		if p.x > bx:
			bx = p.x
			best = p
	return best

func _max_distance() -> float:
	var n: int = _slime.point_count()
	var m := 0.0
	for i in n:
		m = max(m, _slime.get_point_transform(i).distance_to(_center))
	return m
