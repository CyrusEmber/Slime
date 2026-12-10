extends SceneTree

const Ripples := preload("res://scripts/environment/water_ripples.gd")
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
	print("PASS_impact_spray=", _impacts_ok)
	print("PASS_wade_spray=", wade_ok)
	var entry_ok := (
			slow == 0 and fires_once and ring_ok and _color_buffer_ok
			and _size_ok and _entered_at_skin)
	_check_exit_and_return.call_deferred(entry_ok and _impacts_ok and wade_ok)
	return false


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
	var large: int = spray.active_count()
	_field.step(3 * STEP)
	var small: int = spray.active_count() - large
	stages_ok = stages_ok and large >= 2 and large <= 6 and small >= 8 and small <= 20
	var forward: Vector3 = crown.point(0, 0.0, 0.66)
	var rear: Vector3 = crown.point(4, 0.0, 0.66)
	var height_bias := forward.y - rear.y
	if _index == 1:
		_vertical_bias = height_bias
		stages_ok = stages_ok and ring.splash_bias.length() < 0.05
	else:
		var mean_drop_x := 0.0
		for drop in spray._drops:
			mean_drop_x += drop.velocity.x
		mean_drop_x /= maxf(spray.active_count(), 1.0)
		stages_ok = stages_ok and height_bias > _vertical_bias + 0.045 and mean_drop_x > 0.25
		stages_ok = stages_ok and ring.splash_bias.x > 0.30 and ring.splash_bias.length() <= 0.751
	var clearance := 33 * STEP - 8 * STEP
	_field.step(clearance)
	print("impact_large=%d impact_small=%d crown_front_minus_rear_m=%.3f" % [
		large, small, height_bias,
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
	print("PASS_exit_splash=", exit_at_skin and exit_once and drops > 0 and cleared)
	print("PASS_return_rearmed=", returned)
	var exit_ok := resting_quiet and exit_at_skin and exit_once and drops > 0 and cleared and returned
	quit(0 if other_checks_passed and exit_ok else 1)


func _check_wading() -> bool:
	var field := Ripples.new()
	field.configure({}, Callable(), func(at: Vector2) -> float: return at.y)
	field._player_radius = 0.5
	var shallow := Vector2(0.0, 0.25)
	field._step_wade_spray(0.05, shallow, Vector2(0.55, 0.0), true)
	field._step_wade_spray(0.05, Vector2(0.0, 0.8), Vector2(2.0, 0.0), true)
	field._step_wade_spray(0.05, shallow, Vector2(2.0, 0.0), false)
	var quiet := field._spray.active_count() == 0
	field._step_wade_spray(0.05, shallow, Vector2(2.0, 0.0), true)
	field._step_wade_spray(0.05, shallow, Vector2(2.0, 0.0), true)
	var fast_count := field._spray.active_count()
	field.step(0.55)
	field._step_wade_spray(0.25, shallow, Vector2(1.0, 0.0), true)
	field._step_wade_spray(0.05, shallow, Vector2(0.0, 1.0), true)
	var turn_count := field._spray.active_count()
	print("spray_fast_wade=%d spray_turn=%d" % [fast_count, turn_count])
	field.free()
	return quiet and fast_count == 6 and turn_count == 6
