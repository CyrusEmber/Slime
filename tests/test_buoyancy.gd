extends SceneTree

const SETTLE_TIME := 5.0
const Slime = preload("res://scenes/slime.tscn")

var _elapsed := 0.0
var _slime: SoftBody3D
var _light: SoftBody3D
var _dense: SoftBody3D
var _level := 0.0
var _prev := Vector3.ZERO
var _speed := 0.0

func _initialize() -> void:
	print("=== TEST: buoyancy ===")
	if OS.has_environment("SLIME_DOUBLE_TICKS"):
		Engine.physics_ticks_per_second = Engine.physics_ticks_per_second * 2
	var environment: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/environment.json"))
	_level = float(environment["water"]["level"])
	_slime = Slime.instantiate() as SoftBody3D
	_slime.position = Vector3(0.0, _level + 1.2, 0.0)
	root.add_child(_slime)
	_light = _spawn_with_density(-2.0, 0.35)
	_dense = _spawn_with_density(2.0, 0.78)


func _spawn_with_density(x: float, density: float) -> SoftBody3D:
	var body := Slime.instantiate() as SoftBody3D
	body.relative_density = density
	body.position = Vector3(x, _level + 1.2, 0.0)
	root.add_child(body)
	return body

func _physics_process(_delta: float) -> bool:
	_elapsed += _delta
	var c: Vector3 = _slime.body_center()
	if _prev != Vector3.ZERO:
		_speed = (c - _prev).length() / _delta
	_prev = c
	if _elapsed < SETTLE_TIME:
		return false
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/environment.json"))["water"]
	var expected := float(cfg["density"])
	var fraction := _submerged_fraction(_slime)
	var rel_err := absf(fraction - expected) / expected
	print("volume=%.5f surface_area=%.5f mass_over_volume=%.4f" % [
		float(_slime.call("volume")), float(_slime.call("surface_area")),
		float(_slime.total_mass) / float(_slime.call("volume"))
	])
	print("submerged_fraction=%.4f expected=%.4f rel_err=%.3f center_y=%.3f speed=%.4f" % [
		fraction, expected, rel_err, c.y, _speed
	])
	var still := _speed < 0.05
	print("PASS_float=%s (rel_err<0.10)" % str(rel_err < 0.10))
	print("PASS_settled=%s (speed<0.05m/s)" % str(still))
	var light_y: float = _light.body_center().y
	var dense_y: float = _dense.body_center().y
	var density_ok := dense_y < light_y - 0.20 and _dense.total_mass == _light.total_mass
	print("light_center_y=%.3f dense_center_y=%.3f" % [light_y, dense_y])
	print("PASS_density_order=", density_ok)
	quit(0 if rel_err < 0.10 and still and density_ok else 1)
	return true

func _submerged_fraction(body: SoftBody3D) -> float:
	var n: int = body.point_count()
	var under := 0.0
	for i in n:
		if body.get_point_transform(i).y < _level:
			under += 1.0
	return under / n if n > 0 else 0.0
