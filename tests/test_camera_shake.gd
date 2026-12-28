extends "res://tests/slime_physics_fixture.gd"


func _run() -> void:
	# Preview cameras may be discarded before entering the scene tree.
	var preview := preload("res://scripts/camera/camera_follow.gd").new()
	var component := preview.shake
	preview.free()
	_check(not is_instance_valid(component), "unmounted_camera_cleanup")
	var tuning := preload("res://scripts/camera/slime_camera.gd").new()
	var camera := preload("res://scripts/camera/camera_follow.gd").new(tuning)
	root.add_child(camera)
	camera.make_current()
	var shake := camera.shake
	var heading := camera.movement_basis()
	var pose := camera.global_transform
	var fov := camera.fov
	shake.on_hit(&"pounce", null, null, Vector3.ZERO, Vector3.RIGHT, 0.5)
	var light := camera.h_offset
	shake.clear()
	shake.on_hit(&"pounce", null, null, Vector3.ZERO, Vector3.RIGHT, 2.0)
	_check(light < 0.0 and is_equal_approx(camera.h_offset, light * 2.0), "energy_response")
	shake.clear()
	shake.on_hit(&"pounce", null, null, Vector3.ZERO, Vector3.LEFT, 2.0)
	_check(is_equal_approx(camera.h_offset, -light * 2.0), "opposite_direction")
	shake.clear()
	tuning.pounce_shake_percent = 50
	shake.on_hit(&"pounce", null, null, Vector3.ZERO, Vector3.RIGHT, 2.0)
	_check(is_equal_approx(camera.h_offset, light), "custom_pounce_shake")
	shake.clear()
	tuning.pounce_shake_percent = 0
	shake.on_hit(&"pounce", null, null, Vector3.ZERO, Vector3.RIGHT, 2.0)
	_check(camera.h_offset == 0.0 and not shake.is_processing(), "pounce_shake_off")
	shake.on_hit(&"counter", null, null, Vector3.ZERO, Vector3.RIGHT, 1.0)
	var melee := camera.h_offset
	shake.clear()
	shake.on_hit(&"arrow_counter", null, null, Vector3.ZERO, Vector3.RIGHT, 1.0)
	_check(melee < 0.0 and is_equal_approx(camera.h_offset, melee * 0.5), "arrow_counter_kick")
	shake.clear()
	shake.on_hit(&"arrow_counter", null, null, Vector3.ZERO, Vector3.LEFT, 0.5)
	_check(is_equal_approx(camera.h_offset, -melee * 0.25), "arrow_counter_charge_and_direction")
	_check(heading == camera.movement_basis() and pose == camera.global_transform, "stable_aim")
	shake.clear()
	shake.shake(Vector3.FORWARD, 1.0)
	_check(camera.v_offset < 0.0 and camera.h_offset == 0.0 and camera.fov == fov, "depth")
	camera.reset_orbit()
	_check(camera.v_offset == 0.0 and not shake.is_processing(), "travel_reset")
	camera.rotate_y(PI * 0.5)
	shake.shake(Vector3.FORWARD, 1.0)
	_check(camera.h_offset < -0.08 and is_zero_approx(camera.v_offset), "view_relative")
	for i in 10:
		shake.shake(Vector3.UP, 1.0)
	_check(Vector2(camera.h_offset, camera.v_offset).length() <= shake.MAX_OFFSET + 0.00001, "bounded")
	shake.clear()
	shake.on_hit(&"counter", null, null, Vector3.ZERO, Vector3.UP, 0.5)
	var peak := camera.v_offset
	shake._process(0.05)
	shake._process(0.05)
	_check(peak < 0.0 and camera.v_offset > 0.0 and camera.v_offset < -peak, "damped_reversal")
	for i in 10:
		shake._process(0.02)
	_check(camera.h_offset == 0.0 and camera.v_offset == 0.0 and not shake.is_processing(), "settled")
	shake.shake(Vector3.UP, 1.0)
	var other := Camera3D.new()
	root.add_child(other)
	other.make_current()
	await process_frame
	await process_frame
	_check(camera.v_offset == 0.0 and not shake.is_processing(), "takeover")
	_case_done(1 if _failed else 0)
