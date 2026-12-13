extends SceneTree

const WaterForm := preload("res://scripts/slime_forms/water.gd")
const PROFILE := "res://data/slime_forms/water.json"

var _failed := false
var _impact := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PROFILE))
	var radius := float(profile.body.radius_m)
	var base_shape := WaterForm.occupancy_shape(profile, 1.0) as SphereShape3D
	var small_shape := WaterForm.occupancy_shape(profile, 0.4) as SphereShape3D
	_check(is_equal_approx(base_shape.radius, radius), "water_occupancy_uses_profile")
	_check(absf(pow(small_shape.radius / radius, 3.0) - 0.4) < 0.0001, "water_resized_occupancy")

	var cold_water := WaterForm.new()
	var launch := Vector3(1.4, -0.2, 0.0)
	var start := Vector3(6.0, 1.0, 0.0)
	cold_water.setup(profile, start, launch, 0.4, {})
	_check(cold_water.body_center().is_equal_approx(start), "water_spawn_position")
	_check(cold_water.body_velocity().is_equal_approx(launch), "water_spawn_velocity")
	var mesh_size := cold_water.body_surface_mesh().get_aabb().get_longest_axis_size()
	_check(is_equal_approx(mesh_size, small_shape.radius * 2.0), "water_physical_mesh_resized")
	_check(cold_water.body_surface_material().shader.resource_path == profile.material.shader,
			"water_uses_data_shader")
	cold_water.landed.connect(func(speed: float) -> void: _impact = maxf(_impact, speed))
	_add_floor(Vector3(6.0, -0.5, 0.0), Vector3(8.0, 1.0, 8.0))
	root.add_child(cold_water)
	await _ticks(8)
	_check(cold_water.body_velocity().x > 0.8, "water_applies_handoff_velocity")
	await _ticks(100)
	_check(cold_water.body_is_grounded() and _impact > 1.0, "water_reports_ground_impact")
	cold_water.queue_free()

	var floating_water := WaterForm.new()
	floating_water.setup(profile, Vector3(0.0, 2.0, 0.0), Vector3.ZERO, 1.0,
			{"level": 1.0})
	root.add_child(floating_water)
	await _ticks(660)
	var depth := 1.0 - floating_water.body_center().y
	_check(depth >= 0.3 and depth <= 0.7, "water_lake_equilibrium")
	_check(absf(floating_water.body_velocity().y) < 0.08, "water_equilibrium_is_stable")
	print("water_depth_m=%.3f water_impact_mps=%.3f" % [depth, _impact])
	floating_water.queue_free()
	await process_frame
	await _check_floor_seam(profile)
	quit(1 if _failed else 0)


func _check_floor_seam(profile: Dictionary) -> void:
	# Drop astride a 3 cm seam, roll clear, then charge a jump on solid ground.
	for side in [-1, 1]:
		_add_floor(Vector3(0, -0.5, side * 5.015), Vector3(6, 1, 10))
	var water := WaterForm.new()
	water.setup(profile, Vector3(0, 1.5, 0), Vector3.ZERO, 1.0, {})
	root.add_child(water)
	await _ticks(60)
	var penetration := 0.0
	for tick in 60:
		await physics_frame
		for point in water.body_surface_points():
			penetration = maxf(penetration, -point.y)
	_check(penetration < 0.01, "water_bridges_floor_seam")
	Input.action_press("move_forward")
	await _ticks(60)
	Input.action_release("move_forward")
	_check(water.body_center().z < -1.0, "water_leaves_floor_seam")
	await _ticks(90)
	var rest := water.body_center().y
	Input.action_press("jump")
	await _ticks(45)
	Input.action_release("jump")
	var rise := 0.0
	for tick in 60:
		await physics_frame
		rise = maxf(rise, water.body_center().y - rest)
	_check(rise > 0.35, "water_jump_after_seam")
	print("seam_penetration_m=%.3f charged_rise_m=%.3f" % [penetration, rise])


func _add_floor(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = center
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	root.add_child(body)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _check(condition: bool, label: String) -> void:
	print("PASS_%s=%s" % [label, condition])
	_failed = _failed or not condition
