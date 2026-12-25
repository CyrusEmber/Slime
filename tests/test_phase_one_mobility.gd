extends SceneTree

const Player := preload("res://scripts/slime_forms/player.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ground := StaticBody3D.new()
	ground.collision_layer = PhysicsLayers.SOLID_WORLD
	ground.position.y = -0.25
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(20.0, 0.5, 100.0)
	var collision := CollisionShape3D.new()
	collision.shape = floor_shape
	ground.add_child(collision)
	root.add_child(ground)
	var player := Player.new()
	if not player.setup(["water", "stone"], {}, {"support_clearance_m": 0.025}):
		quit(1)
		return
	root.add_child(player)
	var water := await _measure(player, "water")
	var stone := await _measure(player, "stone")
	var passed := stone.x >= water.x * 1.8 and stone.y - water.y >= 1.0 and water.z == 3.0 and stone.z < 3.0
	print("PASS_phase_one_mobility=", passed)
	print("water_top_mps=%.3f water_rise_s=%.3f water_reversals=%d stone_top_mps=%.3f stone_rise_s=%.3f stone_reversals=%d"
			% [water.x, water.y, int(water.z), stone.x, stone.y, int(stone.z)])
	quit(0 if passed else 1)


func _measure(player: Node3D, form: String) -> Vector3:
	var tick_rate := Engine.physics_ticks_per_second
	player.spawn(form, Vector3(0.0, 0.55, 11.0))
	await _ticks(tick_rate)
	Input.action_press("move_forward")
	var speed_samples := PackedFloat32Array()
	for tick in int(tick_rate * 3.5):
		await physics_frame
		speed_samples.append(-player.body.body_velocity().z)
	Input.action_release("move_forward")
	var top := 0.0
	for speed in speed_samples:
		top = maxf(top, speed)
	var rise := 0.0
	for tick in speed_samples.size():
		if speed_samples[tick] >= top * 0.90:
			rise = float(tick + 1) / tick_rate
			break
	var reversals := 0
	for action in ["move_back", "move_forward", "move_back"]:
		Input.action_press(action)
		await _ticks(tick_rate)
		Input.action_release(action)
		var target_sign := 1.0 if action == "move_back" else -1.0
		var speed: float = player.body.body_velocity().z
		if speed * target_sign > 0.2:
			reversals += 1
	return Vector3(top, rise, reversals)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
