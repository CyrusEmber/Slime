extends SceneTree

const ShoreFixture := preload("res://tests/shore_fixture.gd")
const CargoMotion := preload("res://scripts/slime/slime_cargo_motion.gd")
const STILL_WATER := Vector2(5.5, -4.7)
const LEVEL_GROUND := Vector3(22.0, 2.0, 16.0)

var _island: Node3D
var _cargo: Node3D
var _empty_mass: float
var _capture_directory := ""
var _captures_ok := true
var _passed := true


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_capture_directory = args[0]
	_run.call_deferred()


func _run() -> void:
	_check_surface_motion()
	_island = ShoreFixture.new()
	root.add_child(_island)
	current_scene = _island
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
	_check("single_ball", _cargo.carried_ball == stone and stone.collision_layer == PhysicsLayers.NONE
			and wood.collision_layer == PhysicsLayers.SOLID_WORLD and elastic.collision_layer == PhysicsLayers.SOLID_WORLD
			and _cargo.balls.size() == 3)
	await _capture("shore_loaded")
	var start: Vector3 = _island.player.body_center()
	var rest_offset := stone.global_position - start
	Input.action_press("move_back")
	await _ticks(15)
	Input.action_release("move_back")
	var jump_start: Vector3 = _island.player.body_center()
	_island.player.free()
	_island.player = preload("res://tests/jump_body.gd").spawn(_island, jump_start)
	_island.camera.retarget(_island.player, jump_start)
	_cargo.attach_player(_island.player, jump_start)
	await _ticks(60)
	var peak := jump_start.y
	Input.action_press("jump")
	await _ticks(45)
	Input.action_release("jump")
	var cargo_travel := 0.0
	for frame in range(28):
		await physics_frame
		var center: Vector3 = _island.player.body_center()
		peak = maxf(peak, center.y)
		cargo_travel = maxf(cargo_travel, (stone.global_position - center).distance_to(rest_offset))
	var movement := Vector2(jump_start.x - start.x, jump_start.z - start.z).length()
	print("move_jump_m=%.3f/%.3f/%.3f" % [movement, peak - jump_start.y, cargo_travel])
	_check("loaded_move_jump", movement > 0.10 and peak - jump_start.y > 0.12 and _cargo.carried_ball == stone)
	_check("cargo_moves_inside", cargo_travel > 0.06 and not stone.visible)
	var spit_origin: Vector3 = _island.player.body_center()
	await _press(KEY_Q)
	_check("dry_release", _cargo.carried_ball == null and not stone.freeze
			and stone.collision_layer == PhysicsLayers.SOLID_WORLD and stone.collision_mask == PhysicsLayers.WORLD
			and stone.global_position.z < spit_origin.z - 0.30
			and is_equal_approx(_island.player.total_mass, _empty_mass))
	_island.player.get_parent().free()

	_add_level_ground()
	var empty_speed := await _measure_start()
	await _pickup(stone)
	var stone_speed := await _measure_start()
	_check("cargo_inertia", empty_speed > 0.15 and stone_speed < empty_speed - 0.1)
	print("inertia_mps=%.3f/%.3f" % [empty_speed, stone_speed])
	var stone_bulge := await _measure_cargo_impact()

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
	var wood_bulge := await _measure_cargo_impact()
	print("cargo_wall_bulge_m=%.3f/%.3f" % [stone_bulge, wood_bulge])
	_check("stone_impact_stronger", stone_bulge > 0.035 and stone_bulge > wood_bulge + 0.02)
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


func _check_surface_motion() -> void:
	var shell := BoxMesh.new()
	shell.size = Vector3(1.2, 1.0, 1.0)
	var motion := CargoMotion.new()
	motion.configure(shell)
	var vertices: PackedVector3Array = shell.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	const RADIUS := 0.23
	const DELTA := 1.0 / 60.0
	motion.reset(Vector3.ZERO, Vector3.RIGHT * 3.8, RADIUS)
	var farthest := 0.0
	var rebound_speed := 0.0
	var reaction_speed := 0.0
	var strike_x := 0.0
	for frame in 20:
		motion.step(vertices, vertices, Vector3.ZERO, Vector3.ZERO, RADIUS, 0.65, DELTA)
		farthest = maxf(farthest, motion.position.x)
		rebound_speed = maxf(rebound_speed, -motion.velocity.x)
		if motion.reaction_velocity.x > reaction_speed:
			reaction_speed = motion.reaction_velocity.x
			strike_x = motion.impact_point.x
	_check("cargo_wall_bounce", farthest > 0.30 and farthest <= 0.372 and rebound_speed > 0.8)
	_check("cargo_wall_reaction", reaction_speed > 1.0 and absf(strike_x - 0.6) < 0.001)
	motion.reset(Vector3.RIGHT * 0.37, Vector3.RIGHT * 0.2, RADIUS)
	motion.step(vertices, vertices, Vector3.ZERO, Vector3.ZERO, RADIUS, 0.65, DELTA)
	_check("cargo_rest_no_reaction", motion.reaction_velocity.is_zero_approx())

	var deformed := vertices.duplicate()
	for i in deformed.size():
		if deformed[i].x > 0.0:
			deformed[i].x = 0.32
	motion.reset(Vector3.RIGHT * 0.24, Vector3.ZERO, RADIUS)
	motion.step(deformed, vertices, Vector3.ZERO, Vector3.ZERO, RADIUS, 0.65, DELTA)
	_check("cargo_wall_follows_deformation", absf(motion.position.x - 0.09) < 0.002
			and is_equal_approx(motion.visible_radius, RADIUS))
	print("cargo_wall_m_mps=%.3f/%.3f/%.3f" % [farthest, rebound_speed, motion.position.x])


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
	await _ticks(2)
	var initial: Vector3 = _island.player.body_velocity()
	var free_fall := 2.0 * float(ProjectSettings.get_setting("physics/3d/default_gravity")) / Engine.physics_ticks_per_second
	_check("spawn_velocity", initial.is_finite() and initial.length() <= free_fall + 0.02)
	await _ticks(68)
	var start: Vector3 = _island.player.body_center()
	_check("inertia_grounded", _island.player.is_grounded() and start.y >= LEVEL_GROUND.y)
	Input.action_press("move_back")
	await _ticks(4)
	Input.action_release("move_back")
	var finish: Vector3 = _island.player.body_center()
	return (finish.z - start.z) * Engine.physics_ticks_per_second / 4.0


func _add_level_ground() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = PhysicsLayers.SOLID_WORLD
	floor_body.position = LEVEL_GROUND - Vector3.UP * 0.25
	floor_body.physics_material_override = PhysicsMaterial.new()
	floor_body.physics_material_override.friction = 0.0
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6.0, 0.5, 6.0)
	floor_shape.shape = box
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)


func _measure_cargo_impact() -> float:
	_island.respawn_slime(LEVEL_GROUND + Vector3.UP * 2.0, 0.0, 0.0)
	await _ticks(6)
	var player: SoftBody3D = _island.player
	var width: float = player.body_extent(Vector3.RIGHT)
	var center: Vector3 = player.body_center()
	_cargo._motion.reset(center + Vector3.RIGHT * 0.25, Vector3.RIGHT * 2.9, 0.23)
	var bulge := 0.0
	for frame in 12:
		await physics_frame
		bulge = maxf(bulge, player.body_extent(Vector3.RIGHT) - width)
	return bulge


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
