extends "res://tests/slime_physics_fixture.gd"

const ForceDebug := preload("res://scripts/slime/slime_force_debug.gd")

class Player extends Node3D:
	var body: Node3D


func _run() -> void:
	var player := Player.new()
	root.add_child(player)
	var panel := ForceDebug.new()
	panel.player = player
	root.add_child(panel)
	for degree in [0, 20, 25, 30]:
		var pitch := Basis(Vector3.RIGHT, deg_to_rad(degree))
		# Allow for unbraked acceleration in the frictionless control.
		var floor_body := _add_floor(-pitch.y * 0.5, Vector3(8, 1, 240))
		floor_body.basis = pitch
		if degree == 25:
			floor_body.physics_material_override = PhysicsMaterial.new()
			floor_body.physics_material_override.friction = 0.0
		var form := WaterForm.new()
		form.setup(Profiles.load_form("water"), pitch.y * 0.55, Vector3.ZERO, 1.0, {})
		player.body = form
		root.add_child(form)
		await _ticks(60)
		var settled := form.body_center()
		await _ticks(30)
		var start := form.body_center()
		if degree == 30:
			_check(absf((start - settled).dot(pitch.z)) < 0.05, "slope_hold_before_input")
		elif degree == 25:
			_check((start - settled).dot(pitch.z) > 0.1, "frictionless_slide_before_input")
		Input.action_press("move_forward")
		var samples := 0
		var valid := true
		var peak := 0.0
		var support := 0.0
		var push_ticks := 0
		var recovery_ticks := 0
		var furthest := 0.0
		var rollback := 0.0
		var steady_rollback := 0.0
		for tick in 300:
			await physics_frame
			var distance := (form.body_center() - start).dot(-pitch.z)
			furthest = maxf(furthest, distance)
			rollback = maxf(rollback, furthest - distance)
			if tick >= 100:
				steady_rollback = maxf(steady_rollback, furthest - distance)
			var s := panel._sample
			if not s.has("floor_grip"):
				continue
			var weight: float = s.mass * ProjectSettings.get_setting("physics/3d/default_gravity")
			valid = valid and absf(s.gravity_force.y + weight) < 0.001
			valid = valid and s.floor_usage <= s.floor_grip + 0.001
			valid = valid and s.floor_friction.length() <= s.floor_usage + 0.001
			peak = maxf(peak, s.floor_grip)
			support += s.floor_support.length()
			if s.floor_support.length() > 0.001:
				samples += 1
				valid = valid and absf(panel._down.length() - weight * sin(deg_to_rad(degree))) < 0.001
				var coefficient: float = s.floor_grip / s.floor_support.length()
				if degree == 0:
					valid = valid and is_equal_approx(coefficient, 1.0)
				elif degree == 20:
					if is_equal_approx(coefficient, 1.5):
						push_ticks += 1
					elif is_equal_approx(coefficient, 1.0):
						recovery_ticks += 1
		Input.action_release("move_forward")
		print("slope=", degree, " contacts=", samples, " grip_peak=", peak, " support_mean=", support / 300, " end=", form.body_center())
		_check(samples > 0 and valid, "force_bounds_%d" % degree)
		if degree == 30:
			var cage := form.get_node("Slime")
			_check(cage._belly_up.is_equal_approx(pitch.y), "slope_belly_frame")
			_check((form.body_center() - start).dot(-pitch.z) > 0.0, "steep_uphill_progress")
			print("rollback_m=", rollback, " steady_rollback_m=", steady_rollback)
			_check(rollback < 0.03 and steady_rollback < 0.01, "uphill_rollback")
			var release := form.body_center()
			await _ticks(30)
			var stop := form.body_center()
			var drift := 0.0
			var rest_force := Vector3.ZERO
			var rest_samples := 0
			for tick in 300:
				await physics_frame
				drift = maxf(drift, absf((form.body_center() - stop).dot(pitch.z)))
				# Exclude the posture transition and never repeat sleeping samples.
				if tick >= 30 and panel._sample.has("floor_grip"):
					var s := panel._sample
					rest_force += s.floor_support + s.floor_friction + s.gravity_force
					rest_samples += 1
			_check(rest_samples > 0 and rest_force.length() / rest_samples < 0.3, "rest_force_balance")
			var height := _span(cage.body_surface_points(), pitch.y)
			var width := _span(cage.body_surface_points(), pitch.x)
			print("rest_height_m=", height, " rest_width_m=", width, " samples=", rest_samples)
			_check(height > 0.70 and height < 0.85 and width > 1.05, "slope_rest_pose")
			print("release_m=", (stop - release).dot(pitch.z), " drift_m=", drift)
			_check(absf((stop - release).dot(pitch.z)) < 0.05 and drift < 0.01, "slope_hold")
			Input.action_press("move_back")
			await _ticks(60)
			Input.action_release("move_back")
			_check((form.body_center() - stop).dot(pitch.z) > 0.1, "intentional_descent")
			_check(is_zero_approx(cage._rest_blend), "rest_pose_released")
		if degree == 25:
			_check((form.body_center() - start).dot(pitch.z) > 0.1, "no_hold_without_grip")
		if degree == 20:
			print("push_ticks=", push_ticks, " recovery_ticks=", recovery_ticks)
			_check(push_ticks > 0 and recovery_ticks > 0, "uphill_stroke_grip")
		_check(peak == 0.0 if degree == 25 else peak > 0.0, "grip_%d" % degree)
		form.queue_free()
		floor_body.queue_free()
		await _ticks(3)
		_check(panel._history.is_empty(), "clear_history")
	_case_done(1 if _failed else 0)


func _span(points: PackedVector3Array, axis: Vector3) -> float:
	var low := INF
	var high := -INF
	for point in points:
		low = minf(low, point.dot(axis))
		high = maxf(high, point.dot(axis))
	return high - low
