extends "res://tests/batch_case.gd"

## Flat-water rigid-body entry regression without a rendering device.
const LOG := preload("res://scripts/environment/driftwood.gd")
const WATER_BODY := preload("res://scripts/environment/rigid_water_body.gd")
const CLEARANCE := 0.55
const STEP := 1.0 / 60.0
const AT := Vector2(5.5, -4.7)

var _host: Node3D
var _water: Dictionary
var _log_settings: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var cfg: Dictionary = JSON.parse_string(
			FileAccess.get_file_as_string("res://data/environment.json"))
	_water = cfg["water"]
	_log_settings = cfg["driftwood"]
	_host = Node3D.new()
	root.add_child(_host)

	var tip := await _drop(PI * 0.5)
	var side := await _drop(0.0)
	var light := await _box_at_density(0.32)
	var dense := await _box_at_density(0.72)
	var heavy := await _box_at_density(1.20)
	var matched: bool = absf(tip["entry_mps"] - side["entry_mps"]) < 0.10
	var motion_ok: bool = (
			tip["lowest_m"] < side["lowest_m"] - 0.10
			and tip["center_travel_m"] > side["center_travel_m"] + 0.05
			and tip["down_mps_at_0_08s"] > side["down_mps_at_0_08s"] + 0.25
			and side["rise_time_s"] > 0.0 and tip["rise_time_s"] > side["rise_time_s"] + 0.06)
	var density_ok := (
			absf(light.x - 0.32) < 0.04 and absf(dense.x - 0.72) < 0.04
			and dense.y < light.y - 0.06 and heavy.x > 0.99 and heavy.y < -1.0)
	var result := {"end_first": tip, "broadside": side, "drop_clearance_m": CLEARANCE,
		"box_light": [light.x, light.y], "box_dense": [dense.x, dense.y],
		"box_heavier_than_water": [heavy.x, heavy.y]}
	print("WATER_ENTRY ", JSON.stringify(result))
	print("PASS_matched_speed=", matched)
	print("PASS_orientation=", motion_ok)
	print("PASS_density=", density_ok)
	_case_done(0 if matched and motion_ok and density_ok else 1)


func _drop(pitch: float) -> Dictionary:
	var level := float(_water["level"])
	var body := LOG.new()
	_host.add_child(body)
	body.setup(AT, _water, null, _log_settings)
	body.rotation = Vector3(pitch, 0.0, 0.0) if pitch != 0.0 else Vector3(0.0, PI * 0.5, 0.0)
	body.position.y += level + CLEARANCE - body.water_body.lowest_height()
	var result := {"entry_mps": 0.0, "lowest_m": 0.0, "center_travel_m": 0.0,
		"down_mps_at_0_08s": 0.0, "rise_time_s": -1.0}
	var first := -1
	var contact_y := 0.0
	var min_y := INF
	for tick in 125:
		await physics_frame
		var y := body.global_position.y - level
		var lowest := body.water_body.lowest_height() - level
		if first < 0 and lowest <= 0.0:
			first = tick
			contact_y = y
			result["entry_mps"] = -body.linear_velocity.y
		if first < 0:
			continue
		var age := tick - first
		min_y = minf(min_y, y)
		result["lowest_m"] = minf(result["lowest_m"], lowest)
		result["center_travel_m"] = contact_y - min_y
		if age == 5:
			result["down_mps_at_0_08s"] = -body.linear_velocity.y
		if result["rise_time_s"] < 0.0 and y > min_y + 0.02:
			result["rise_time_s"] = age * STEP
	body.free()
	return result


func _box_at_density(relative_density: float) -> Vector2:
	var body := RigidBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.4, 0.20, 0.4)
	collider.shape = box
	body.add_child(collider)
	body.collision_mask = 0
	body.collision_layer = 0
	_host.add_child(body)
	var level := float(_water["level"])
	body.position = Vector3(0.0, level + 0.30, 0.0)
	var buoyancy := WATER_BODY.new()
	buoyancy.configure(body, collider, _water, relative_density, 6.0, null)
	for tick in 240:
		await physics_frame
		buoyancy.step(STEP)
	var result := Vector2(buoyancy.submerged_fraction(), body.position.y - level)
	body.free()
	return result
