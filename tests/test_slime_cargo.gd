extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const STILL_WATER := Vector2(5.5, -4.7)
const LEVEL_GROUND := Vector3(22.0, 2.0, 16.0)

var _island: Node3D
var _cargo: Node3D
var _empty_mass: float
var _capture_directory := ""
var _captures_ok := true
var _passed := true
var _jump_requested := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_capture_directory = args[0]
	_run.call_deferred()


func _physics_process(_delta: float) -> bool:
	if _jump_requested:
		Input.action_press("jump")
		_jump_requested = false
	return false


func _run() -> void:
	var entry := MAIN.instantiate()
	root.add_child(entry)
	current_scene = entry
	_island = entry.get_node("Islet")
	_cargo = _island.get_node_or_null("SlimeCargo")
	if _cargo == null or _cargo.balls.size() != 3:
		_check("shoreline_entry", false)
		quit(1)
		return
	var wood: RigidBody3D = _cargo.balls[0]
	var stone: RigidBody3D = _cargo.balls[1]
	var elastic: RigidBody3D = _cargo.balls[2]
	_empty_mass = _island.player.total_mass
	await _ticks(42)
	await _capture("shore_empty")
	await _press(KEY_E)
	print("first_pickup=", _cargo.carried_ball.name if _cargo.carried_ball != null else "empty")
	_check("shoreline_entry", _cargo.carried_ball == stone)
	await _press(KEY_E)
	await _ticks(18)
	_check("single_ball", _cargo.carried_ball == stone and wood.collision_layer == 1
			and elastic.collision_layer == 1 and _cargo.balls.size() == 3)
	await _capture("shore_loaded")
	var start: Vector3 = _island.player.body_center()
	Input.action_press("move_back")
	await _ticks(15)
	Input.action_release("move_back")
	var jump_start: Vector3 = _island.player.body_center()
	var peak := jump_start.y
	_jump_requested = true
	await _ticks(2)
	Input.action_release("jump")
	var carry_gap := 0.0
	for frame in range(28):
		await physics_frame
		var center: Vector3 = _island.player.body_center()
		peak = maxf(peak, center.y)
		carry_gap = maxf(carry_gap, stone.global_position.distance_to(center))
	var movement := Vector2(jump_start.x - start.x, jump_start.z - start.z).length()
	print("move_jump_m=%.3f/%.3f/%.3f" % [movement, peak - jump_start.y, carry_gap])
	_check("loaded_move_jump", movement > 0.10 and peak - jump_start.y > 0.12 and carry_gap < 0.10)
	var spit_origin: Vector3 = _island.player.body_center()
	await _press(KEY_Q)
	_check("dry_release", _cargo.carried_ball == null and not stone.freeze
			and stone.collision_layer == 1 and stone.global_position.z < spit_origin.z - 0.30
			and is_equal_approx(_island.player.total_mass, _empty_mass))

	_add_level_ground()
	var empty_speed := await _measure_start()
	await _pickup(stone)
	var stone_speed := await _measure_start()
	_check("cargo_inertia", empty_speed > 0.15 and stone_speed < empty_speed - 0.1)
	print("inertia_mps=%.3f/%.3f" % [empty_speed, stone_speed])

	await _respawn_in_water()
	await _ticks(105)
	var stone_y: float = _island.player.body_center().y
	await _capture("water_loaded")
	await _press(KEY_Q)
	var release_y := stone.global_position.y
	await _ticks(23)
	await _capture("water_released")
	await _ticks(55)
	var recovered_y: float = _island.player.body_center().y
	_check("underwater_release", stone_y < -0.38 and _cargo.carried_ball == null
			and stone.global_position.y < release_y - 0.18 and is_equal_approx(_island.player.total_mass, _empty_mass))
	_check("empty_float_recovers", recovered_y > stone_y + 0.3 and absf(recovered_y + 0.12) < 0.13)

	await _pickup(wood)
	await _respawn_in_water()
	await _ticks(220)
	var wood_y: float = _island.player.body_center().y
	_check("wood_stone_flotation", wood_y > stone_y + 0.40)
	print("water_y_m=%.3f/%.3f/%.3f" % [wood_y, stone_y, recovered_y])
	await _press(KEY_1)
	await _ticks(30)
	await _press(KEY_Q)
	_check("wood_released", _cargo.carried_ball == null)

	var empty_rebound := await _measure_drop()
	await _pickup(elastic)
	var elastic_rebound := await _measure_drop()
	_check("elastic_drop", empty_rebound >= 0.0 and elastic_rebound >= 0.0 and _cargo.carried_ball == elastic)
	print("rebound_m=%.3f/%.3f" % [empty_rebound, elastic_rebound])
	_check("captures", _captures_ok)
	quit(0 if _passed else 1)


func _pickup(ball: RigidBody3D) -> void:
	await _press(KEY_1)
	await _ticks(34)
	var center: Vector3 = _island.player.body_center()
	ball.global_position = center + Vector3(0, 0.04, -0.72)
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	await _press(KEY_E)
	_check(ball.material_name.to_lower() + "_pickup", _cargo.carried_ball == ball)


func _measure_start() -> float:
	_island.camera.set_physics_process(false)
	_island.respawn_slime(LEVEL_GROUND + Vector3.UP * 0.65, 0.0, 0.0)
	await _ticks(70)
	var start: Vector3 = _island.player.body_center()
	Input.action_press("move_back")
	await _ticks(4)
	Input.action_release("move_back")
	var finish: Vector3 = _island.player.body_center()
	return (finish.z - start.z) * Engine.physics_ticks_per_second / 4.0


func _add_level_ground() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.position = LEVEL_GROUND - Vector3.UP * 0.25
	floor_body.physics_material_override = PhysicsMaterial.new()
	floor_body.physics_material_override.friction = 0.0
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6.0, 0.5, 6.0)
	floor_shape.shape = box
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)


func _respawn_in_water() -> void:
	_island.respawn_slime(Vector3(STILL_WATER.x, 0.68, STILL_WATER.y), 0.0, 0.0)
	_island.camera.set_physics_process(true)
	await _ticks(2)


func _measure_drop() -> float:
	await _press(KEY_8)
	await _ticks(2)
	var start: Vector3 = _island.player.body_center()
	var previous_y := start.y
	var bottom := start.y
	var rising := false
	for frame in range(90):
		await physics_frame
		var y: float = _island.player.body_center().y
		if not rising:
			bottom = minf(bottom, y)
			rising = y > bottom + 0.002 and start.y - bottom > 0.2
		elif y < previous_y:
			return previous_y - bottom
		previous_y = y
	return -1.0


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = key
	root.push_input(event, true)
	await _ticks(2)


func _ticks(count: int) -> void:
	for frame in range(count):
		await physics_frame


func _capture(label: String) -> void:
	if _capture_directory.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_captures_ok = _captures_ok and image != null and image.save_png(
			_capture_directory.path_join(label + ".png")) == OK


func _check(label: String, passed: bool) -> void:
	print("PASS_", label, "=", passed)
	_passed = _passed and passed
