extends SceneTree

const Ripples := preload("res://scripts/environment/water_ripples.gd")
const SpinFan := preload("res://scripts/environment/water_spin.gd")
const Island := preload("res://scripts/gen/islet.gd")
const SLIME_WATER_SHADER := preload("res://assets/shaders/slime_jelly_water.gdshader")
const DROPS := [0.02, 1.00, 1.00]
const STEP := 1.0 / 60.0

var _level := 0.0
var _index := 0
var _elapsed := 0.0
var _counts: Array[int] = [0, 0, 0]
var _slime: SoftBody3D
var _field: Node
var _rings: Array[int] = [0, 0, 0]
var _color_buffer_ok := true
var _size_ok := false
var _vertical_bias := 0.0
var _impacts_ok := true
var _entered_at_skin := true
var _launched := false

func _initialize() -> void:
	print("=== TEST: entry splash threshold ===")
	var environment: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/environment.json"))
	_level = float(environment["water"]["level"])
	_spawn()

func _spawn() -> void:
	_slime = Island.create_player_slime()
	_slime.position = Vector3(0.0, _level + DROPS[_index], 0.0)
	_slime.water_surface_crossed.connect(_on_crossing.bind(_index))
	root.add_child(_slime)
	_field = Ripples.new()
	_field.configure({})
	root.add_child(_field)
	_field.set_process(false)
	_field.set_physics_process(false)
	_field.track_player(_slime, _level)
	_elapsed = 0.0
	_launched = false

func _on_crossing(_at: Vector2, velocity: Vector3, index: int) -> void:
	if velocity.y < 0.0:
		_counts[index] += 1
		_entered_at_skin = _entered_at_skin and _slime.body_center().y > _level + 0.20

func _physics_process(_delta: float) -> bool:
	if _index == DROPS.size():
		return false
	_elapsed += _delta
	if _index == 2 and not _launched and _elapsed >= 0.10:
		_slime.apply_central_impulse(Vector3.RIGHT * 2.4 * _slime.total_mass)
		_launched = true
	if _elapsed < 1.5:
		return false
	var material := _slime.get_surface_override_material(0) as ShaderMaterial
	_color_buffer_ok = _color_buffer_ok and material != null and material.shader == SLIME_WATER_SHADER
	_rings[_index] = _field._waves.size()
	_impacts_ok = _check_impact() and _impacts_ok
	_field.queue_free()
	_slime.queue_free()
	_index += 1
	if _index < DROPS.size():
		_spawn()
		return false
	var slow := _counts[0]
	var fast := _counts[1]
	print("slow_drop_splashes=%d fast_drop_splashes=%d oblique=%d" % [slow, fast, _counts[2]])
	print("PASS_slow_silent=%s (count==0)" % str(slow == 0))
	var fires_once := fast == 1 and _counts[2] == 1
	print("PASS_fast_fires=", fires_once)
	var ring_ok := _rings[0] == 0 and _rings[1] == 1 and _rings[2] == 1
	print("slow_rings=%d fast_rings=%d" % [_rings[0], _rings[1]])
	print("PASS_entry_rings=", ring_ok)
	print("PASS_entry_at_skin=", _entered_at_skin)
	print("PASS_slime_in_color_buffer=", _color_buffer_ok)
	print("PASS_slime_ring_size=", _size_ok)
	var wade_ok := _check_wading()
	var rim_ok := _check_rim()
	var jet_ok := _check_jet_release()
	print("PASS_jet_release=", jet_ok)
	var front_ok := _check_moving_front()
	var spin_ok := _check_spin()
	print("PASS_swimming_spin=", spin_ok)
	var reuse_ok := _check_spray_redraw()
	print("PASS_spray_redraw=", reuse_ok)
	print("PASS_independent_front=", front_ok)
	print("PASS_impact_spray=", _impacts_ok)
	print("PASS_wade_spray=", wade_ok)
	print("PASS_water_rim=", rim_ok)
	var entry_ok := (
			slow == 0 and fires_once and ring_ok and _color_buffer_ok
			and _size_ok and _entered_at_skin)
	_check_exit_and_return.call_deferred(
			entry_ok and _impacts_ok and wade_ok and rim_ok and jet_ok and front_ok and spin_ok and reuse_ok)
	return false


func _check_spray_redraw() -> bool:
	var host := Node3D.new()
	var water := ShaderMaterial.new()
	water.shader = preload("res://assets/shaders/environment/islet_water.gdshader")
	var spray := preload("res://scripts/environment/water_spray.gd").new()
	spray.bind(host, water)
	spray.update_push(STEP, Vector2.ZERO, 0.42, Vector2.RIGHT * 2.2, 0.0)
	spray.draw()
	var first := spray._crown_mesh.mesh
	# A second render of the same simulation state still follows the water.
	water.set_shader_parameter("water_phase", 2.25)
	spray.draw()
	var reused := first != null and spray._crown_mesh.mesh == first
	var synced: bool = spray._sheet.get_shader_parameter("water_phase") == 2.25
	spray.advance(STEP)
	spray.draw()
	var rebuilt := spray._crown_mesh.mesh != null and spray._crown_mesh.mesh != first
	# Clearing or launching a splash can happen before the next fixed step.
	spray.clear_push()
	spray.draw()
	var cleared := spray._crown_mesh.mesh == null
	spray.spin_water(0.1, Vector2.ZERO, 0.42, Vector2.ZERO, Vector3.UP * 2.2, 0.0)
	spray.draw()
	var emitted := spray._crown_mesh.mesh != null
	host.free()
	return reused and synced and rebuilt and cleared and emitted


func _check_impact() -> bool:
	var spray = _field._spray
	if _index == 0:
		return spray.active_count() == 0 and spray._crowns.is_empty()
	if _field._waves.is_empty() or spray._crowns.size() != 1:
		return false
	var ring = _field._waves[0]
	var crown = spray._crowns[0]
	if _index == 1:
		var body_radius := pow(float(_slime.volume()) * 3.0 / (4.0 * PI), 1.0 / 3.0)
		_size_ok = ring.radius * 0.6 >= body_radius * 0.95 and ring.amplitude >= 0.007
	print("impact_start_radius_m=%.3f impact_amplitude_mm=%.2f" % [
		ring.radius * 0.6, ring.amplitude * 1000.0,
	])
	var stages_ok: bool = ring.kind == Ripples.Kind.SLIME_SPLASH and spray.active_count() == 0
	_field.step(5 * STEP)
	stages_ok = stages_ok and spray.active_count() == 0
	_field.step(2 * STEP)
	var large: int = spray.active_count()
	_field.step(3 * STEP)
	var forward: Vector3 = crown.point(0, 0.0, 1.0)
	var rear: Vector3 = crown.point(4, 0.0, 1.0)
	var height_bias := forward.y - rear.y
	var reach_bias: float = (forward.x - crown.center.x) - (crown.center.x - rear.x)
	var small: int = spray.active_count() - large
	stages_ok = stages_ok and large >= 2 and large <= 6 and small >= 8 and small <= 32
	var attached := 0
	var released := 0
	var satellites := 0
	var filament := 0.0
	for thread in crown.lip_threads:
		attached += int(thread.attached(crown.age))
		released += int(thread.release_age <= crown.age)
		satellites += int(thread.satellite and thread.attached(crown.age))
		filament = maxf(filament, thread.length_m * thread.extension(crown.age))
	stages_ok = stages_ok and crown.lip_threads.size() >= 8
	stages_ok = stages_ok and attached >= 3 and released >= 2
	stages_ok = stages_ok and satellites >= 2 and filament >= 0.09
	print("lip_beads_attached=%d released=%d satellites=%d filament_m=%.3f" % [
		attached, released, satellites, filament,
	])
	if _index == 1:
		_vertical_bias = height_bias
		stages_ok = stages_ok and ring.splash_bias.length() < 0.05
	else:
		var mean_drop_x := 0.0
		for drop in spray._drops:
			mean_drop_x += drop.velocity.x
		mean_drop_x /= maxf(spray.active_count(), 1.0)
		stages_ok = stages_ok and height_bias > _vertical_bias and mean_drop_x > 0.25
		stages_ok = stages_ok and reach_bias >= 0.08
		stages_ok = stages_ok and ring.splash_bias.x > 0.30 and ring.splash_bias.length() <= 0.751
	var clearance := 33 * STEP - 10 * STEP
	_field.step(6 * STEP)
	var wash := 0
	var wash_size := 0.0
	for drop in spray._drops:
		if drop.near_body:
			wash += 1
			wash_size = maxf(wash_size, drop.diameter)
	stages_ok = stages_ok and wash >= 6 and wash_size >= 0.035
	print("impact_wash=%d wash_max=%.3f" % [wash, wash_size])
	clearance -= 6 * STEP
	_field.step(clearance)
	print("impact_large=%d impact_small=%d crown_front_minus_rear_m=%.3f reach_bias_m=%.3f" % [
		large, small, height_bias, reach_bias,
	])
	return (
		stages_ok and spray._crowns.is_empty()
		and spray.active_count() == 0 and not _field._waves.is_empty()
	)


func _check_exit_and_return(other_checks_passed: bool) -> void:
	var slime := Island.create_player_slime()
	slime.position.y = _level
	root.add_child(slime)
	var field := Ripples.new()
	field.configure({})
	root.add_child(field)
	field.set_process(false)
	field.set_physics_process(false)
	field.track_player(slime, _level)
	for tick in 300:
		await physics_frame
	var resting_quiet: bool = field._waves.is_empty()
	slime.apply_central_impulse(Vector3.UP * 4.2 * slime.total_mass)
	for tick in 24:
		await physics_frame
		if not field._waves.is_empty():
			break
	var exit_at_skin: bool = slime.body_center().y > _level + 0.32
	var spray = field._spray
	var exit_once: bool = (
			field._waves.size() == 1 and field._waves[0].kind == Ripples.Kind.SLIME_EXIT
			and spray._crowns.size() == 1 and spray._crowns[0].leaving)
	field.step(8 * STEP)
	var drops: int = spray.active_count()
	field.step(25 * STEP)
	var cleared: bool = (
			spray._crowns.is_empty() and spray.active_count() == 0
			and not field._waves.is_empty())
	for tick in 85:
		await physics_frame
	var returned: bool = (
			field._waves.size() == 2 and field._waves[1].kind == Ripples.Kind.SLIME_SPLASH)
	print("exit_drops=%d" % drops)
	print("PASS_resting_water_quiet=", resting_quiet)
	print("PASS_exit_splash=", exit_at_skin and exit_once and drops == 5 and cleared)
	print("PASS_return_rearmed=", returned)
	var exit_ok := resting_quiet and exit_at_skin and exit_once and drops == 5 and cleared and returned
	var dense_ok := await _check_dense_swim(slime, field)
	print("PASS_dense_swim=", dense_ok)
	quit(0 if other_checks_passed and exit_ok and dense_ok else 1)


func _check_dense_swim(slime: SoftBody3D, field: Ripples) -> bool:
	slime.relative_density = 0.90
	for tick in 300:
		await physics_frame
	field.step(5.0)
	var height := 0.0
	var reach := 0.0
	var sprayed := false
	Input.action_press("move_right")
	for tick in 90:
		await physics_frame
		field._sample_player(STEP)
		field.step(STEP)
		sprayed = sprayed or not field._spray._drops.is_empty()
		var bow = field._spray._bow
		if bow == null:
			continue
		for point: Vector3 in bow.rim.positions:
			height = maxf(height, point.y)
			reach = maxf(reach, bow.radius + point.x)
	Input.action_release("move_right")
	print("dense_swim_height=%.3f reach=%.3f" % [height, reach])
	var wake := field._waves.any(func(w): return w.kind == Ripples.Kind.WAKE)
	return wake and not sprayed and height < 0.18 and reach > 0.0 and reach < 0.60


func _check_wading() -> bool:
	var field := Ripples.new()
	field.configure({}, Callable(), func(at: Vector2) -> float: return at.y)
	field._player_radius = 0.5
	var shallow := Vector2(0.0, 0.25)
	field._step_wade_spray(0.05, shallow, Vector2(0.55, 0.0), true)
	field._step_wade_spray(0.05, Vector2(0.0, 0.01), Vector2(2.0, 0.0), true)
	field._step_wade_spray(0.05, shallow, Vector2(2.0, 0.0), false)
	var quiet := field._spray.active_count() == 0
	field._step_wade_spray(0.05, shallow, Vector2(2.0, 0.0), true)
	field._step_wade_spray(0.05, shallow, Vector2(2.0, 0.0), true)
	var fast_count := field._spray.active_count()
	field.step(0.55)
	field._step_wade_spray(0.25, shallow, Vector2(1.0, 0.0), true)
	field._step_wade_spray(0.05, shallow, Vector2(0.0, 1.0), true)
	var turn_count := field._spray.active_count()
	# Bed depth no longer gates a half-submerged body's forward sheet.
	var deep := Vector2(0.0, 0.8)
	field._step_wade_spray(0.25, deep, Vector2.LEFT * 2.0, true)
	var bow = field._spray._bow
	var bow_ok: bool = bow != null and bow.center == deep
	if bow_ok:
		bow_ok = bow.bow_point(Vector2.LEFT, 1.0).y > 0.10 and bow.bow_point(Vector2.RIGHT, 1.0).y < 0.0
	field._step_wade_spray(0.25, deep, Vector2.ZERO, true)
	bow_ok = bow_ok and field._spray._bow == null
	bow_ok = bow_ok and field._spray._released_bows.has(bow)
	if bow_ok:
		var old_center: Vector2 = bow.center
		var old_strength: float = bow.strength
		var shoulder: Vector2 = bow.bias.rotated(bow.shoulder_angle(1.0))
		var old_lip: Vector3 = bow.bow_point(shoulder, 1.0)
		field._step_wade_spray(0.12, deep, Vector2.UP * 2.0, true)
		field.step(0.12)
		# The edge must keep travelling even as the pressure at its foot drops.
		var lip: Vector3 = bow.bow_point(shoulder, 1.0)
		bow_ok = bow.bias.dot(Vector2.LEFT) > 0.99 and bow.center.x < old_center.x
		bow_ok = bow_ok and lip.x < old_lip.x and lip.y < old_lip.y
		bow_ok = bow_ok and bow.strength < old_strength and field._spray._bow.bias.dot(Vector2.UP) > 0.99
		field.step(0.5)
		bow_ok = bow_ok and not field._spray._released_bows.has(bow)
	print("spray_fast_wade=%d spray_turn=%d" % [fast_count, turn_count])
	field.free()
	return quiet and fast_count == 6 and turn_count == 6 and bow_ok


func _check_spin() -> bool:
	var field := Ripples.new()
	field.configure({})
	field._player_radius = 0.5
	var ok := _spin_contact(field)
	field.free()
	return ok


func _spin_contact(field: Node) -> bool:
	# An unevenly sampled belt translates, heaves, then spins while swimming.
	var points := PackedVector3Array()
	for i in 24:
		var angle := TAU * i / 24.0
		points.append(Vector3(0.46 * cos(angle), 0.04 * cos(angle), 0.5 * sin(angle)))
	points.append(points[3])
	var spray = field._spray
	for axis: Vector3 in [Vector3.ZERO, Vector3.UP, Vector3.DOWN, Vector3.BACK,
			Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT]:
		spray.clear_push()
		field._skin_spin = Vector3.ZERO
		var prior := PackedVector3Array()
		for point in points:
			prior.append(point - (Vector3(2.0, 0.35, 0.0) + (axis * 4.0).cross(point)) * STEP)
		var start := Vector2.ZERO
		var impact: SpinFan
		var peel: SpinFan
		var opened := false
		for tick in 28:
			var patch: Vector4 = field._waterline_contact(
					Vector2.ZERO, Vector2.RIGHT * 2.0, STEP, points, prior)
			start.x += 2.0 * STEP
			field._step_wade_spray(STEP, start, Vector2.RIGHT * patch.w, true, patch.z)
			spray.advance(STEP)
			spray.returns.clear()
			for sheet: SpinFan in spray._fans:
				var bank := Vector2(axis.z, -axis.x)
				if sheet.kind == SpinFan.Kind.IMPACT:
					if sheet.normal.dot(bank) >= 0.0 or axis.y != 0.0:
						return false
					if impact == null:
						impact = sheet
				elif sheet.kind == SpinFan.Kind.PEEL:
					if impact == null or sheet.normal.dot(bank) <= 0.0:
						return false
					peel = sheet
					for i in SpinFan.COLUMNS:
						var u := 2.0 * i / (SpinFan.COLUMNS - 1) - 1.0
						opened = opened or sheet.strain(u) > 0.8
		if spray._bow == null or field._skin_spin.distance_to(axis * 4.0) > 0.02:
			return false
		if axis == Vector3.ZERO:
			if not spray._fans.is_empty():
				return false
			continue
		if spray._fans.is_empty() or not spray._drops.any(func(d): return d.from_spin):
			return false
		var fan = spray._fans.back()
		if axis.y != 0.0 and fan.swirl * axis.y <= 0.0:
			return false
		if axis.y == 0.0:
			if impact == null or peel == null or not opened or impact.lift >= peel.lift:
				return false
			var v := impact.launch(0.0)
			if (Vector2(v.x, v.z) - impact.carry).dot(impact.normal) <= 0.0 or not impact.sprayed:
				return false
	field._step_wade_spray(STEP, Vector2.ZERO, Vector2.ZERO, false)
	field.step(1.5)
	return spray._fans.is_empty() and spray._drops.is_empty()


func _check_rim() -> bool:
	# Only the positive-angle shoulder encounters a steep incoming wave.
	var spray := preload("res://scripts/environment/water_spray.gd").new()
	spray.crest.resize(4 * Ripples.WaterFlow.SECTORS)
	for i in range(18, 22):
		spray.crest[i * 4] = 0.045
		spray.crest[i * 4 + 3] = 0.65
	var at := Vector2(1.0, 2.0)
	for tick in 23:
		spray.update_push(STEP, at, 0.42, Vector2.RIGHT * 2.2, 0.0)
		spray.advance(STEP)
	var bow := spray._bow
	if bow == null:
		return false
	var raised := bow.rim.offset(bow.shoulder_angle(1.0))
	var low := bow.rim.offset(bow.shoulder_angle(-1.0))
	var shed := not spray._drops.is_empty()
	spray.update_push(STEP, at, 0.42, Vector2.ZERO, 0.0)
	var landings := PackedInt32Array()
	var drop_hits := 0
	var splashed_back := false
	for tick in 60:
		spray.returns.clear()
		var airborne := bow.rim.falling_tips.size()
		spray.advance(STEP)
		var landed := airborne - bow.rim.falling_tips.size()
		if spray.returns.size() < landed:
			return false
		for i in landed:
			landings.append(tick)
		if landed > 0:
			for drop in spray._drops:
				if drop.from_bow and drop.age <= STEP and drop.velocity.y > 0.0:
					splashed_back = true
		drop_hits += spray.returns.size() - landed
	return (raised.y > low.y and shed and landings.size() == 2 and landings[0] < landings[1]
			and drop_hits > 0 and splashed_back and spray._released_bows.is_empty()
			and spray._drops.is_empty() and spray.returns.is_empty())


func _check_jet_release() -> bool:
	var spray := preload("res://scripts/environment/water_spray.gd").new()
	var motion := Vector2.RIGHT * 2.2
	var at := Vector2.ZERO
	for tick in 25:
		at += motion * STEP
		spray.update_push(STEP, at, 0.46, motion, 0.0)
		spray.advance(STEP)
	var bow := spray._bow
	if bow == null or bow.jets.size() != 4:
		return false
	# The two shoulders fill independently. Braking detaches the visible
	# end bead, retaining its size and its position at the tip of the neck.
	var jet := bow.jets[0]
	if is_equal_approx(jet.fill, bow.jets[2].fill) or jet.diameter < 0.012:
		return false
	var tip := jet.point(1.0)
	var diameter := jet.diameter
	var radial := (Vector2(jet.root.x, jet.root.z) - bow.center).normalized()
	if tip.y <= jet.root.y or bow.bow_point(radial, 1.0).distance_to(jet.root) > 0.025:
		return false
	spray.update_push(STEP, at, 0.46, Vector2.ZERO, 0.0)
	if not bow.jets.is_empty():
		return false
	for drop in spray._drops:
		if drop.position.distance_to(tip) < 0.001 and is_equal_approx(drop.diameter, diameter):
			return drop.velocity.x > 0.0 and drop.from_bow
	return false


func _check_moving_front() -> bool:
	var spray := preload("res://scripts/environment/water_spray.gd").new()
	var at := Vector2.ZERO
	# A wading push can sustain a low ridge without repeated breaking.
	for tick in 100:
		at.x += 1.30 * STEP
		if spray.update_push(STEP, at, 0.42, Vector2.RIGHT * 1.30, 0.0) != null:
			return false
		spray.advance(STEP)
	if spray._bow == null or spray._bow.rim.offset(0.0).y > 0.16:
		return false
	spray.clear_push()
	# An arc must leave a crest behind even when no individual step is a sharp turn.
	for tick in 24:
		at.x += 2.20 * STEP
		spray.update_push(STEP, at, 0.42, Vector2.RIGHT * 2.20, 0.0)
		spray.advance(STEP)
	var old := spray._bow
	if old == null:
		return false
	var heading := old.bias
	var released := false
	var start := Vector2.ZERO
	for tick in range(1, 22):
		var motion := Vector2.RIGHT.rotated(0.04 * tick) * 2.20
		at += motion * STEP
		if spray.update_push(STEP, at, 0.42, motion, 0.0) == old:
			start = old.center
			released = true
		spray.advance(STEP)
		if old.bias.dot(heading) < 0.99:
			return false
	if not released or old.center.x <= start.x or spray._bow == null or spray._bow == old:
		return false
	spray.clear_push()
	var breaks := 0
	for tick in 120:
		at.x += 2.20 * STEP
		if spray.update_push(STEP, at, 0.42, Vector2.RIGHT * 2.20, 0.0) != null:
			breaks += 1
		spray.advance(STEP)
	return breaks >= 2
