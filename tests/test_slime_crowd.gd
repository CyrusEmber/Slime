extends "res://tests/test_phase_one_stone.gd"

const Probe := preload("res://scripts/slime/ground_motion.gd")
const Motion := preload("res://scripts/ai/action_motion.gd")
const Sample := preload("res://scripts/slime/motion_input.gd")
const SEED := 301


func _run() -> void:
	var count := 48
	var spacing := 1.15
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("count="):
			count = arg.trim_prefix("count=").to_int()
		if arg.begins_with("spacing="):
			spacing = arg.trim_prefix("spacing=").to_float()
	if count < 1 or count > 10000 or not is_finite(spacing) or spacing < 1.0:
		quit(1)
		return
	var profile := Profiles.load_form("primitive")
	var probe := Probe.new(root.world_3d.direct_space_state, profile, 0.512)
	var radius := probe.radius
	var columns := ceili(sqrt(count))
	var pitch := radius * 2.0 * spacing + 0.01
	var half := columns * pitch + 10.0
	_add_box(Vector3.DOWN * 0.5, Vector3(half * 2, 1, half * 2))
	_add_box(Vector3(0, 1, -half + 2), Vector3(0.1, 2, 4))
	var ramp := _add_box(Vector3(0, 3, half - 2), Vector3(4, 0.2, 2))
	ramp.rotation.z = deg_to_rad(15)
	var steep := _add_box(Vector3(5, 3, half - 2), Vector3(4, 0.2, 2))
	steep.rotation.z = deg_to_rad(60)
	await physics_frame
	var index := probe.occupants
	var first := index.insert(null, Vector3(-3, radius, -half + 2), radius)
	var wall := not probe.move(first, Vector3.RIGHT * 6, index.positions[0] + Vector3.RIGHT * 6)
	var edge := not probe.move(first, Vector3.FORWARD * 3, index.positions[0] + Vector3.FORWARD * 3)
	index.remove(first)
	var a := index.insert(null, Vector3(-2, radius, 0), radius)
	var b := index.insert(null, Vector3(2, radius, 0), radius)
	var ordered := probe.move(a, Vector3.RIGHT * 2) and not probe.move(b, Vector3.LEFT * 4) \
			and not probe.move(b, Vector3.LEFT * 2) and not probe.move(first, Vector3.RIGHT)
	index.remove(a)
	index.remove(b)
	var slope := true
	for surface in [ramp, steep]:
		var origin: Vector3 = surface.position + Vector3.UP * ((radius + 0.1) / surface.basis.y.y)
		var id := index.insert(null, origin, radius)
		var moved := probe.move(id, Vector3.RIGHT * 0.1, origin + Vector3.RIGHT)
		slope = slope and (moved == (surface == ramp))
		index.remove(id)
	# Clear in the horizontal plane. The supported end rises into the second sphere.
	var lower := ramp.position + Vector3.UP * ((radius + 0.1) / ramp.basis.y.y)
	var climber := index.insert(null, lower, radius)
	var overhead := index.insert(null, lower + Vector3(0.1, radius * 2.0 + 0.013, 0), radius)
	var before := index.revision
	var clearance := not probe.move(climber, Vector3.RIGHT * 0.1, lower + Vector3.RIGHT) \
			and index.positions[index.slot(climber)] == lower and index.revision == before
	index.remove(climber)
	index.remove(overhead)
	print("PASS_ramp_final_clearance=", clearance)
	print("PASS_sweep_support_occupancy=", wall and edge and ordered and slope)
	var live := _live_occupancy(profile)
	print("PASS_live_occupancy=", live)
	var passing := _pass_opposite(probe)
	print("PASS_opposite_goals=", passing)
	var mixed := _pass_opposite(probe, 0.25, 0.6) and _mixed_clearance(probe, half)
	print("PASS_mixed_clearance=", mixed)

	var wet := _shore(probe, half)
	print("PASS_shore=", wet)
	var random := RandomNumberGenerator.new()
	random.seed = SEED
	var homes := PackedVector3Array()
	for i in count:
		var x := (i % columns - (columns - 1) * 0.5) * pitch
		var z := (floorf(float(i) / columns) - (columns - 1) * 0.5) * pitch
		var home := Vector3(x, radius, z) + Vector3.RIGHT * random.randf_range(-0.002, 0.002)
		homes.append(home)
	var straight := _replay(probe, homes, false)
	var steering := _replay(probe, homes, true)
	var passed: bool = wet and wall and edge and ordered and slope and clearance and live and passing and mixed and straight.valid and steering.valid
	if count == 1:
		passed = passed and straight == steering
	elif count in [48, 200] and spacing == 1.15:
		passed = passed and steering.blocked < straight.blocked and steering.progress > straight.progress \
				and steering.returned == count and steering.sweeps < straight.sweeps
	for varied in [false, true]:
		var trace: Array[PackedVector3Array] = []
		var individual := _ordered(probe, homes, varied, false, trace)
		var grouped := _ordered(probe, homes, varied, true, trace)
		passed = passed and individual == grouped and grouped > 0
	print("PASS_ground_crowd=", passed)
	quit(0 if passed else 1)


func _shore(probe: Probe, half: float) -> bool:
	var index := probe.occupants
	probe.over_water = func(at: Vector3) -> bool: return at.x >= half
	var ok := true
	for radius in [0.25, 0.55]:
		var start := Vector3(half - 0.15, radius, 0)
		var actor := index.insert(null, start, radius)
		var across := Vector3.RIGHT * 0.35
		probe.swim_height = -INF
		ok = ok and not probe.move(actor, across)
		probe.swim_height = radius
		ok = ok and probe.move(actor, across) and not probe.supported_center(actor).is_finite()
		ok = ok and probe.move(actor, -across) and probe.supported_center(actor).is_finite()
		index.remove(actor)
	probe.over_water = Callable()
	probe.swim_height = -INF
	return ok


func _live_occupancy(profile: Dictionary) -> bool:
	var store := SlimeECS.new()
	var foreign := SlimeECS.new()
	if not store.define(&"agent", null, 0) or not foreign.define(&"agent", null, 0):
		return false
	var probe := Probe.new(root.world_3d.direct_space_state, profile, 0.512, store)
	var grid := probe.occupants
	var radius := probe.radius
	var start := Vector3(-2, radius, 0)
	var landing := Vector3(0, radius, 0)
	var other := Vector3(2, radius, 0)
	var retired := store.spawn({&"agent": null})
	var follower := store.spawn({&"agent": null})
	if grid.insert(null, start, radius, retired) != retired or grid.insert(null, other, radius, follower) != follower:
		return false
	if grid.insert(null, landing, radius, foreign.spawn({&"agent": null})) != 0:
		return false
	if not probe.move(retired, landing - start):
		return false
	var before := grid.revision
	if probe.move(follower, landing - other) or grid.revision != before or grid.positions[1] != other:
		return false
	if not store.destroy(retired):
		return false
	var replacement := store.spawn({&"agent": null})
	if replacement == retired or grid.insert(null, start, radius, replacement) != replacement:
		return false
	# Delayed row removal must not let a retired generation move or block its successor.
	before = grid.revision
	grid.resize(retired, radius * 2.0)
	grid.relocate(retired, start)
	grid.relocate(follower, Vector3.INF)
	if grid.revision != before or probe.supported_center(retired).is_finite() or probe.move(retired, Vector3.BACK):
		return false
	if not probe.move(follower, landing - other) or not probe.supported_center(follower).is_finite():
		return false
	grid.remove(retired)
	return grid.slot(retired) == -1 and grid.slot(replacement) == 0 and grid.positions[0] == start \
			and not probe.move(replacement, landing - start) and grid.positions[0] == start


func _mixed_clearance(probe: Probe, half: float) -> bool:
	var index := probe.occupants
	# The other center is outside a small body's old two-radius query.
	var small := index.insert(null, Vector3(0.35, 0.25, 0), 0.25)
	var large := index.insert(null, Vector3(1.1, 0.6, 0), 0.6)
	var ok := not probe.supported_center(small).is_finite() and not probe.supported_center(large).is_finite()
	var steering := probe.steering_goal(large, Vector3.LEFT, 0.05)
	ok = ok and steering.is_finite() and steering.x > index.positions[index.slot(large)].x \
			and not probe.move(large, Vector3.RIGHT * 0.05)
	index.relocate(large, Vector3(1.2, 0.6, 0))
	ok = ok and probe.supported_center(small).is_finite() and not probe.move(small, Vector3.RIGHT * 0.1)
	# The same line past the end of the wall passes only at the smaller size.
	index.relocate(large, Vector3(-2, 0.6, -half + 4.45))
	index.relocate(small, Vector3(-2, 0.25, -half + 6.0))
	ok = ok and not probe.move(large, Vector3.RIGHT * 4)
	index.remove(large)
	index.relocate(small, Vector3(-2, 0.25, -half + 4.45))
	ok = ok and is_equal_approx(index.largest_radius, 0.25) and probe.move(small, Vector3.RIGHT * 4) \
			and is_equal_approx(index.positions[0].y, 0.25)
	index.remove(small)
	return ok


func _pass_opposite(probe: Probe, a := 0.4, b := 0.4) -> bool:
	var index := probe.occupants
	var offset := Vector3.RIGHT * (sqrt(a * b) + 0.0001)
	var left := index.insert(null, Vector3.UP * a - offset, a)
	var right := index.insert(null, Vector3.UP * b + offset, b)
	var budget := 5.2 / Engine.physics_ticks_per_second
	var valid := true
	for tick in 60:
		for i in 2:
			var goal := Vector3.UP * index.radii[i] + Vector3.RIGHT * (2.0 if i == 0 else -2.0)
			var at := index.positions[i]
			var step := (goal - at).limit_length(budget)
			probe.move(index.handles[i], step, goal)
			var next := index.positions[i]
			var neighbor := index.positions[1 - i]
			var nearest := Geometry3D.get_closest_point_to_segment(neighbor, at, next)
			valid = valid and at.distance_to(next) <= budget + 0.00001 \
					and nearest.distance_to(neighbor) >= a + b - 0.00001
	valid = valid and index.positions[0].is_equal_approx(Vector3(2, a, 0)) \
			and index.positions[1].is_equal_approx(Vector3(-2, b, 0))
	index.remove(left)
	index.remove(right)
	return valid


func _replay(probe: Probe, homes: PackedVector3Array, steer: bool) -> Dictionary:
	var index := probe.occupants
	var radius := probe.radius
	var count := homes.size()
	var strides: Array[Motion] = []
	var sample := Sample.new(Sample.Source.GOAL)
	for home in homes:
		index.insert(null, home, radius)
		strides.append(Motion.new())
	probe.sweeps = 0
	var accepted := 0
	var blocked := 0
	var retreat := 0
	var progress := 0.0
	var destination := Vector3(0, radius, 2)
	var delta := 1.0 / Engine.physics_ticks_per_second
	for tick in 120:
		for i in count:
			var at := index.positions[i]
			var goal := homes[i] if tick >= 60 else destination
			sample.follow(at, goal)
			var stride := strides[i]
			var drive := stride.travel(&"Follow", sample.strength > 0.0, 0.10, delta)
			var distance := stride.stride(at.distance_to(goal), 5.2 * drive, 52.0, delta)
			if distance <= 0.0:
				continue
			if probe.move(index.handles[i], sample.direction * distance, goal if steer else Vector3.INF):
				accepted += 1
				if tick >= 60:
					retreat += 1
			else:
				stride.cancel()
				blocked += 1
		if tick == 59:
			for i in count:
				progress += homes[i].distance_to(destination) - index.positions[i].distance_to(destination)
	var clear := true
	var returned := 0
	var nearby := PackedInt64Array()
	for i in count:
		var center := index.positions[i]
		if center.is_equal_approx(homes[i]):
			returned += 1
		index.collect(center, Vector3.ONE * (2 * radius), nearby)
		for handle in nearby:
			if handle != index.handles[i] and center.distance_to(index.positions[index.slot(handle)]) < 2 * radius - 0.00001:
				clear = false
	print("seed=%d count=%d steer=%s accepted=%d blocked=%d retreat=%d sweeps=%d approach=%.3f returned=%d" % [
			SEED, count, steer, accepted, blocked, retreat, probe.sweeps, progress, returned])
	while not index.handles.is_empty():
		index.remove(index.handles[-1])
	return {"valid": clear and accepted > retreat and retreat > 0, "blocked": blocked,
			"progress": progress, "returned": returned, "sweeps": probe.sweeps}

func _ordered(probe: Probe, homes: PackedVector3Array, varied: bool, batch: bool,
		trace: Array[PackedVector3Array]) -> int:
	var grid := probe.occupants
	var moves := Probe.Moves.new()
	var starts := homes.duplicate()
	var strides: Array[Motion] = []
	var indices := PackedInt32Array()
	var delta := 1.0 / Engine.physics_ticks_per_second
	var start := Time.get_ticks_usec()
	for i in starts.size():
		if varied:
			starts[i].y = 0.28 if i % 2 else 0.45
		grid.insert(null, starts[i], starts[i].y)
		strides.append(Motion.new())
	var setup := Time.get_ticks_usec() - start
	var elapsed := 0
	var accepted := 0
	var valid := true
	var samples := PackedInt64Array()
	for tick in 120:
		start = Time.get_ticks_usec()
		moves.clear()
		indices.clear()
		for i in starts.size():
			var at := grid.positions[i]
			var goal := starts[i] if tick >= 60 else Vector3(0, starts[i].y, 2)
			var offset := goal - at
			var stride := strides[i]
			var drive := stride.travel(&"Follow", not offset.is_zero_approx(), 0.10, delta)
			var distance := stride.stride(offset.length(), 5.2 * drive, 52.0, delta)
			if distance <= 0.0:
				continue
			var step := offset.normalized() * distance
			if batch:
				moves.append(grid.handles[i], step, goal)
				indices.append(i)
			elif probe.move(grid.handles[i], step, goal):
				accepted += 1
			else:
				stride.cancel()
		if batch:
			probe.move_batch(moves)
			for j in indices.size():
				if moves.accepted[j]:
					accepted += 1
				else:
					strides[indices[j]].cancel()
		var duration := Time.get_ticks_usec() - start
		elapsed += duration
		samples.append(duration)
		if batch:
			valid = valid and grid.positions == trace[tick]
		else:
			trace.append(grid.positions.duplicate())
	start = Time.get_ticks_usec()
	while not grid.handles.is_empty():
		grid.remove(grid.handles[-1])
	var release := Time.get_ticks_usec() - start
	samples.sort()
	print("ordered count=", starts.size(), " varied=", varied, " batch=", batch, " accepted=", accepted,
			" setup_us=", setup, " work_us=", elapsed, " release_us=", release, " total_us=", setup + elapsed + release,
			" p95_us=", samples[113], " p99_us=", samples[118], " equal=", valid)
	return accepted if valid else -1
