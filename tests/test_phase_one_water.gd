extends "res://tests/slime_physics_fixture.gd"

var _impact := 0.0


func _run() -> void:
	var profile := Profiles.load_form("water")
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
	var start_x := floating_water.body_center().x
	Input.action_press("move_right")
	await _ticks(6)
	_check(absf(floating_water.body_velocity().x) < 0.1, "water_reaches_before_kicking")
	await _ticks(98)
	var turn_x := floating_water.body_center().x
	_check(turn_x > start_x + 0.5, "water_swims_forward")
	Input.action_release("move_right")
	Input.action_press("move_left")
	await _ticks(98)
	Input.action_release("move_left")
	var release_x := floating_water.body_center().x
	_check(release_x < turn_x - 0.2, "water_reverses_stroke")
	await _ticks(24)
	_check(floating_water.body_center().x < release_x, "water_coasts_after_stroke")
	var cage := floating_water.get_node("Slime") as SoftBody3D
	_check(cage.get_metrics().min_volume > 0.0, "water_swim_no_inversion")
	Input.action_press("move_right")
	await _ticks(20)
	Input.action_press("jump")
	await _ticks(2)
	Input.action_release("jump")
	var continuous := true
	for tick in 55:
		await physics_frame
		if cage._swim_effort < 0.99 or cage._jump_queued or cage._push_time >= 0.0:
			continuous = false
	Input.action_release("move_right")
	_check(continuous, "jump_does_not_interrupt_swimming")
	floating_water.queue_free()
	await process_frame
	await _check_floor_seam(profile)
	await _check_forward_jump(profile)
	await _check_jump_rhythm(profile)
	await _check_ground_traversal(profile)
	await _check_small_obstacle(profile)
	await _check_uphill_shift(profile)
	await _check_contact_gait(profile)
	await _check_running_rhythm(profile)
	_case_done(1 if _failed else 0)


func _check_forward_jump(profile: Dictionary) -> void:
	var floor_body := _add_floor(Vector3(0, -0.5, 40), Vector3(6, 1, 16))
	for ticks in [2, 90]:
		var form := WaterForm.new()
		form.setup(profile, Vector3(0, 0.55, 40), Vector3.ZERO, 1.0, {})
		root.add_child(form)
		await _ticks(90)
		var rest := form.body_center().y
		Input.action_press("move_forward")
		Input.action_press("jump")
		await _ticks(ticks)
		Input.action_release("jump")
		var start := form.body_center().z
		var peak := rest
		var travel := 0.0
		for tick in 60:
			await physics_frame
			if form.body_center().y > peak:
				peak = form.body_center().y
				travel = start - form.body_center().z
			elif peak > rest + 0.1:
				break
		Input.action_release("move_forward")
		_check(form.get_node("Slime").get_metrics().min_volume > 0.0, "push_volume_%d" % ticks)
		print("jump_ticks=%d rise_m=%.3f forward_m=%.3f" % [ticks, peak - rest, travel])
		_check(peak - rest > 0.15 and travel > 0.25, "forward_jump_%d" % ticks)
		form.queue_free()
		await process_frame
	floor_body.queue_free()


func _check_ground_traversal(profile: Dictionary) -> void:
	# Cross a 10 cm slot without jump input at two sizes.
	_add_floor(Vector3(-1, -0.5, 60), Vector3(6, 1, 3))
	_add_floor(Vector3(7.1, -0.5, 60), Vector3(10, 1, 3))
	_add_floor(Vector3(2, -0.68, 60), Vector3(3, 1, 3))
	for ratio: float in [1.0, 0.4]:
		var form := WaterForm.new()
		form.setup(profile, Vector3(0, 0.55 * pow(ratio, 1.0 / 3.0), 60), Vector3.ZERO, ratio, {})
		root.add_child(form)
		await _ticks(90)
		Input.action_press("move_right")
		await _ticks(180)
		Input.action_release("move_right")
		var cage := form.get_node("Slime") as SoftBody3D
		_check(form.body_center().x > 3.0 and cage.get_metrics().min_volume > 0.0,
				"walk_across_slot_%.1f" % ratio)
		form.queue_free()

	# Same run-up, once walking and once with a tap.
	_add_floor(Vector3(0, -0.5, 68), Vector3(16, 1, 3))
	_add_floor(Vector3(5.25, -0.32, 68), Vector3(7, 1, 3))
	for jump in [false, true]:
		var form := WaterForm.new()
		form.setup(profile, Vector3(0, 0.55, 68), Vector3.ZERO, 1.0, {})
		root.add_child(form)
		await _ticks(90)
		Input.action_press("move_right")
		await _ticks(60)
		if jump:
			Input.action_press("jump")
		await _ticks(2)
		Input.action_release("jump")
		await _ticks(54)
		Input.action_release("move_right")
		await _ticks(90)
		var end := form.body_center()
		var cage := form.get_node("Slime") as SoftBody3D
		print("ledge_jump=", jump, " end=", end, " min_volume=", cage.get_metrics().min_volume)
		if jump:
			_check(end.x > 2.25 and end.y > 0.6 and form.body_is_grounded()
					and cage.get_metrics().min_volume > 0.0, "jump_onto_ledge")
		else:
			_check(end.x < 1.75 and end.y < 0.6, "no_auto_vault")
		form.queue_free()


func _check_jump_rhythm(profile: Dictionary) -> void:
	# A second press during the first hop must survive until the next landing.
	var floor_body := _add_floor(Vector3(0, -0.5, 76), Vector3(24, 1, 4))
	var form := WaterForm.new()
	form.setup(profile, Vector3(0, 0.55, 76), Vector3.ZERO, 1.0, {})
	root.add_child(form)
	await _ticks(90)
	var cage := form.get_node("Slime") as SoftBody3D
	Input.action_press("move_right")
	var launches := 0
	var tapped_in_air := false
	var was_pushing := false
	for tick in 170:
		if tick == 56:
			tapped_in_air = not cage.is_grounded()
		if tick in [12, 56, 100]:
			Input.action_press("jump")
		if tick in [14, 58, 102]:
			Input.action_release("jump")
		await physics_frame
		var pushing: bool = cage._push_time >= 0.0
		if pushing and not was_pushing:
			launches += 1
		was_pushing = pushing
	Input.action_release("jump")
	Input.action_release("move_right")
	print("rhythm_launches=%d end=%s min_volume=%.4f" % [launches, form.body_center(), cage.get_metrics().min_volume])
	_check(tapped_in_air and launches == 3 and cage.get_metrics().min_volume > 0.0, "rhythm_jump_buffer")
	form.queue_free()
	floor_body.queue_free()


func _check_small_obstacle(profile: Dictionary) -> void:
	# Shift the approach through a stride, including landings on the far edge.
	var walkers: Array[Node3D] = []
	var bodies: Array[StaticBody3D] = []
	for i in 25:
		var z := 84.0 + i * 4.0
		bodies.append(_add_floor(Vector3(1, -0.5, z), Vector3(20, 1, 3)))
		bodies.append(_add_floor(Vector3(2.5, 0.05, z), Vector3(0.5, 0.1, 3)))
		var form := WaterForm.new()
		form.setup(profile, Vector3(-1.0 - i * 0.025, 0.55, z), Vector3.ZERO, 1.0, {})
		root.add_child(form)
		walkers.append(form)
	await _ticks(90)
	Input.action_press("move_right")
	await _ticks(240)
	Input.action_release("move_right")
	for i in walkers.size():
		var walker := walkers[i]
		var sample: Dictionary = walker.get_node("Slime").get_metrics()
		print("obstacle_lane=%d end=%s min_volume=%.4f" % [i, walker.body_center(), sample.min_volume])
		_check(walker.body_center().x > 3.0 and sample.min_volume > 0.0, "walk_over_small_obstacle_%d" % i)
		walker.queue_free()
	for body in bodies:
		body.queue_free()
	await process_frame

	var high_floor := _add_floor(Vector3(0, -0.5, 88), Vector3(16, 1, 3))
	_add_floor(Vector3(2.5, 0.25, 88), Vector3(1.0, 0.5, 3))
	var blocked := WaterForm.new()
	blocked.setup(profile, Vector3(0, 0.55, 88), Vector3.ZERO, 1.0, {})
	root.add_child(blocked)
	await _ticks(90)
	Input.action_press("move_right")
	await _ticks(240)
	Input.action_release("move_right")
	var blocked_cage := blocked.get_node("Slime") as SoftBody3D
	_check(blocked.body_center().x < 2.0 and blocked_cage.get_metrics().min_volume > 0.0,
			"walk_stops_at_high_wall")
	blocked.queue_free()
	high_floor.queue_free()


func _check_uphill_shift(profile: Dictionary) -> void:
	# A loaded return stroke on a mild incline used to drive the slime
	# backwards for several strides despite continuous directional input.
	var ramp := _add_floor(Vector3(0, -0.5, -20), Vector3(30, 1, 4))
	ramp.rotation.z = deg_to_rad(3.0)
	var form := WaterForm.new()
	form.setup(profile, Vector3(0, 0.55, -20), Vector3.ZERO, 1.0, {})
	root.add_child(form)
	await _ticks(120)
	Input.action_press("move_right")
	var start := form.body_center().x
	var furthest := start
	var rollback := 0.0
	for tick in 300:
		if tick == 90 or tick == 250:
			Input.action_press("roll")
		elif tick == 210:
			Input.action_release("roll")
		await physics_frame
		var x := form.body_center().x
		furthest = maxf(furthest, x)
		if tick >= 30:
			rollback = maxf(rollback, furthest - x)
	Input.action_release("roll")
	Input.action_release("move_right")
	var travel := form.body_center().x - start
	print("uphill_m=%.3f rollback_m=%.3f" % [travel, rollback])
	_check(travel > 3.0 and rollback < 0.03, "uphill_shift_keeps_advancing")
	form.queue_free()
	ramp.queue_free()


func _check_contact_gait(profile: Dictionary) -> void:
	# Identical inputs on two lanes. Only the floor material differs.
	var lanes: Array[SoftBody3D] = []
	for z in [20.0, 25.0]:
		var floor_body := _add_floor(Vector3(0, -0.5, z), Vector3(40, 1, 4))
		if not lanes.is_empty():
			floor_body.physics_material_override = PhysicsMaterial.new()
			floor_body.physics_material_override.friction = 0.0
		var form := WaterForm.new()
		form.setup(profile, Vector3(0, 0.55, z), Vector3.ZERO, 1.0, {})
		root.add_child(form)
		lanes.append(form.get_node("Slime"))
	await _ticks(60)
	var walker := lanes[0]
	var rest_height: float = walker.body_extent(Vector3.UP) + walker.body_extent(Vector3.DOWN)
	var rest_width: float = walker.body_extent(Vector3.BACK) + walker.body_extent(Vector3.FORWARD)
	_check(rest_height < 0.93 and rest_width > 1.02, "gel_yields_under_weight")
	# Track the same skin particles throughout the stroke. A whole-body
	# shear displaces the crown relative to the equator in both directions.
	var rest: PackedVector3Array = walker.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var crown := PackedInt32Array()
	var equator := PackedInt32Array()
	for i in rest.size():
		if rest[i].y > 0.32:
			crown.append(i)
		elif absf(rest[i].y) < 0.055:
			equator.append(i)
	var lean := 0.0
	var start: float = walker.body_center().x
	var smooth_start: float = lanes[1].body_center().x
	var drift := 0.0
	var walk_gap := 0.0
	var walk_height := 0.0
	var run_gap := 0.0
	var midway := 0.0
	Input.action_press("move_right")
	for tick in 240:
		if tick == 120:
			midway = walker.body_center().x
			Input.action_press("roll")
		await physics_frame
		drift = maxf(drift, absf(lanes[1].body_center().x - smooth_start))
		var points: PackedVector3Array = walker._points
		lean = maxf(lean, absf(_mean_x(points, crown) - _mean_x(points, equator)))
		var gap: float = walker._lowest_point.y - walker.SKIN
		if tick < 120:
			walk_gap = maxf(walk_gap, gap)
			walk_height += walker.body_extent(Vector3.UP) + walker.body_extent(Vector3.DOWN)
		else:
			run_gap = maxf(run_gap, gap)
	Input.action_release("move_right")
	var run: float = walker.body_center().x - midway
	walk_height /= 120.0
	print("idle_height_m=%.4f width_m=%.4f walk_height_m=%.4f" % [rest_height, rest_width, walk_height])
	_check(walk_height > 0.8 and walk_height < 0.93, "walking_gel_stays_plump")
	_check(midway - start > 2.0 and run > midway - start, "contact_stride")
	_check(walk_gap < 0.03 and run_gap > 0.03, "run_lifts_belly")
	_check(drift < 0.01, "no_propulsion_without_friction")
	_check(lean < 0.05, "passive_upper_body")
	print("peak_upper_offset_m=%.4f" % lean)
	var turn_z: float = walker.body_center().z
	var lateral := 0.0
	var cross_stroke := 0.0
	var overshoot := 0.0
	var rebound := 0.0
	Input.action_press("move_left")
	for tick in 60:
		await physics_frame
		lateral = maxf(lateral, absf(walker.body_center().z - turn_z))
		cross_stroke = maxf(cross_stroke, absf(walker._side.x * walker._shear))
		var points: PackedVector3Array = walker._points
		var offset := _mean_x(points, crown) - _mean_x(points, equator)
		if offset > overshoot:
			overshoot = offset
			rebound = 0.0
		else:
			rebound = minf(rebound, offset)
	Input.action_release("move_left")
	Input.action_release("roll")
	print("reverse_lateral_m=%.5f cross_stroke=%.5f" % [lateral, cross_stroke])
	_check(cross_stroke < 0.001 and lateral < 0.01, "reverse_stays_in_lane")
	print("crown_overshoot_m=%.4f rebound_m=%.4f" % [overshoot, rebound])
	_check(overshoot > 0.05 and rebound < -0.015, "crown_lags_then_rebounds")
	var sample: Dictionary = walker.get_metrics()
	_check(walker.body_velocity().x < 0.0 and sample.min_volume > 0.0
			and sample.min_total_volume > 0.85, "reverse_loaded_stride")
	Input.action_press("move_left")
	Input.action_press("roll")
	for tick in 60:
		await physics_frame
		if walker._lowest_point.y > walker.SKIN + 0.01:
			break
	_check(walker._lowest_point.y > walker.SKIN + 0.01, "stride_in_air")
	Input.action_press("jump")
	await _ticks(50)
	var apex: float = 0.0
	Input.action_release("jump")
	for tick in 48:
		await physics_frame
		apex = maxf(apex, walker.body_center().y)
	Input.action_release("move_left")
	Input.action_release("roll")
	print("stride_apex=", apex, " volume=", walker.get_metrics().min_volume)
	_check(apex > 0.85 and walker.get_metrics().min_volume > 0.0, "charge_during_stride_hop")
	print("walk_m=%.3f run_m=%.3f gap_m=%.3f/%.3f frictionless_m=%.5f" % [
			midway - start, run, walk_gap, run_gap, drift])
	await _check_corner_sway(profile, crown, equator)


func _check_corner_sway(profile: Dictionary, crown: PackedInt32Array, equator: PackedInt32Array) -> void:
	var floor_body := _add_floor(Vector3(0, -0.5, -60), Vector3(12, 1, 24))
	var form := WaterForm.new()
	form.setup(profile, Vector3(0, 0.53, -60), Vector3.ZERO, 1.0, {})
	root.add_child(form)
	var body := form.get_node("Slime") as SoftBody3D
	await _ticks(60)
	Input.action_press("roll")
	Input.action_press("move_right")
	await _ticks(42)
	Input.action_release("move_right")
	Input.action_press("move_back")
	# After the right-angle turn, +X points out of the bend.
	var outward := 0.0
	var recoil := 0.0
	for tick in 54:
		await physics_frame
		var offset := _mean_x(body._points, crown) - _mean_x(body._points, equator)
		if tick < 30:
			outward = maxf(outward, offset)
		else:
			recoil = minf(recoil, offset)
	Input.action_release("move_back")
	Input.action_release("roll")
	var sample: Dictionary = body.get_metrics()
	print("corner_outward_m=%.4f recoil_m=%.4f" % [outward, recoil])
	_check(outward > 0.095 and recoil < -0.03, "corner_sway_and_recoil")
	_check(sample.min_volume > 0.0 and sample.min_total_volume > 0.85, "corner_volume")
	form.queue_free()
	floor_body.queue_free()


func _mean_x(points: PackedVector3Array, indices: PackedInt32Array) -> float:
	var sum := 0.0
	for i in indices:
		sum += points[i].x
	return sum / indices.size()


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
	var slime := water.get_node("Slime") as SoftBody3D
	var height: float = slime.body_extent(Vector3.UP) + slime.body_extent(Vector3.DOWN)
	Input.action_press("jump")
	await _ticks(45)
	var loaded: float = (slime.body_extent(Vector3.UP) + slime.body_extent(Vector3.DOWN)) / height
	_check(loaded > 0.60 and loaded < 0.71, "water_belly_charge_height")
	Input.action_release("jump")
	var rise := 0.0
	for tick in 60:
		await physics_frame
		rise = maxf(rise, water.body_center().y - rest)
		if tick == 1:
			_check(slime.body_velocity().y < 2.0, "water_no_instant_launch_impulse")
	_check(rise > 0.35, "water_jump_after_seam")
	await _ticks(60)
	Input.action_press("jump")
	await _ticks(1)
	Input.action_release("jump")
	var tap := 0.0
	for tick in 40:
		await physics_frame
		tap = maxf(tap, water.body_center().y - rest)
	_check(tap > 0.15 and tap < rise, "water_tap_jump")
	_check(slime.get_metrics().min_volume > 0.0, "water_jump_no_inversion")
	print("seam_penetration_m=%.3f charged_rise_m=%.3f tap_m=%.3f" % [penetration, rise, tap])


func _check_running_rhythm(profile: Dictionary) -> void:
	var floor_body := _add_floor(Vector3(0, -0.5, -40), Vector3(40, 1, 4))
	var form := WaterForm.new()
	form.setup(profile, Vector3(0, 0.55, -40), Vector3.ZERO, 1.0, {})
	root.add_child(form)
	await _ticks(60)
	var cage := form.get_node("Slime") as SoftBody3D
	Input.action_press("move_right")
	Input.action_press("roll")
	await _ticks(60)
	# Measure every complete hop after the first landing, including short rebounds.
	var peaks: Array[float] = []
	var peak := 0.0
	var landed_once := false
	for tick in 180:
		await physics_frame
		var gap: float = cage._lowest_point.y - cage.SKIN
		if gap > 0.001:
			peak = maxf(peak, gap)
		else:
			if landed_once and peak > 0.0:
				peaks.append(peak)
			landed_once = true
			peak = 0.0
	Input.action_release("roll")
	Input.action_release("move_right")
	print("running_hops_m=", peaks)
	_check(peaks.size() >= 4 and peaks.min() > 0.10, "run_without_short_rebounds")
	form.queue_free()
	floor_body.queue_free()
