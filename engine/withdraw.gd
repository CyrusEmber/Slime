extends "probe.gd"

const HALF_LENGTH := 1.0
const HALF_GAP := 0.35
const TRAVEL_TICKS := 100
const HOLD_TICKS := 240

var frames := ""
var camera: Camera3D


func _record(tick: int) -> void:
	if frames.is_empty() or tick % 2 != 0:
		return
	# Track the commanded travel, including during a failed run.
	camera.position.x = (mini(0, tick - TRAVEL_TICKS) - maxi(0, tick - TRAVEL_TICKS - HOLD_TICKS)) * SPEED / 60.0
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(frames.path_join("%03d.png" % (tick / 2))) != OK:
		quit(1)


func _run() -> void:
	PhysicsServer3D.area_set_param(root.world_3d.space, PhysicsServer3D.AREA_PARAM_GRAVITY, 0.0)
	for arg in args:
		if arg.begins_with("frames="):
			frames = arg.trim_prefix("frames=")
	for side in [-1, 1]:
		var plate := _barrier(Vector3.UP * side * (HALF_GAP + 0.05), Vector3(2 * HALF_LENGTH, 0.1, 3))
		plate.physics_material_override = PhysicsMaterial.new()
		plate.physics_material_override.friction = 0
		if not frames.is_empty():
			var view := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = plate.get_child(0).shape.size
			view.mesh = box
			plate.add_child(view)
	var body := _make_body(-1)
	body.position.x = -SPEED * TRAVEL_TICKS / 60.0
	if not frames.is_empty():
		camera = Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 1.75
		camera.position.z = 5
		root.add_child(camera)
		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-30, -35, 0)
		root.add_child(light)
	for tick in 12:
		await physics_frame
	body.call("set_stretch", 0.65, 1.0)
	for tick in 45:
		await physics_frame
	var valid := _height(body) < 0.65
	var confined := 0
	var held_height := 0.0
	var overlap := 0.0
	var exit_tick := -1
	var midpoint := 0.0
	var clear_x := 0.0
	var residual_speed := 0.0
	body.apply_central_impulse(Vector3.RIGHT * SPEED)
	for tick in 900:
		if tick == TRAVEL_TICKS:
			midpoint = _center(body).x
			body.apply_central_impulse(Vector3.LEFT * SPEED)
			body.call("set_stretch", 1.0, 1.0)
		if tick == TRAVEL_TICKS + HOLD_TICKS:
			body.apply_central_impulse(Vector3.LEFT * SPEED)
		await physics_frame
		var state: Dictionary = body.call("get_metrics")
		var right := -INF
		for i in points.size():
			var p := body.get_point_transform(i)
			valid = valid and p.is_finite()
			right = maxf(right, p.x)
			if absf(p.x) < HALF_LENGTH:
				overlap = maxf(overlap, absf(p.y) - HALF_GAP)
		if tick >= TRAVEL_TICKS and tick < TRAVEL_TICKS + HOLD_TICKS:
			held_height = maxf(held_height, _height(body))
			confined += int(state.confined)
			if tick >= TRAVEL_TICKS + 60:
				residual_speed = maxf(residual_speed, state.com_velocity.length())
		await _record(tick)
		if tick > TRAVEL_TICKS + HOLD_TICKS and right < -HALF_LENGTH:
			exit_tick = tick + 1
			clear_x = _center(body).x
			break
	for tick in 120:
		await physics_frame
		await _record(exit_tick + tick)
	var final: Dictionary = body.call("get_metrics")
	var recovered := _height(body)
	valid = valid and absf(midpoint) < 0.1 and confined > 0 and held_height < 0.71 and residual_speed <= 0.02
	valid = valid and exit_tick > 0 and exit_tick < 900 and clear_x < -HALF_LENGTH and overlap <= 0.06
	valid = valid and not final.confined and _valid_cage(final) and final.min_total_volume >= 0.85
	valid = valid and recovered > held_height + 0.15 and absf(recovered - 2 * RADIUS) < 0.02
	print("WITHDRAW valid ", valid, " midpoint ", midpoint, " confined ", confined, " hold ", held_height,
			" exit ", exit_tick, " x ", clear_x, " overlap ", overlap, " recovered ", recovered,
			" min cell ", final.min_volume, " min total ", final.min_total_volume, " hold speed ", residual_speed)
	if not frames.is_empty() and exit_tick > 0:
		for tick in range(exit_tick + 120, 540):
			await physics_frame
			await _record(tick)
	quit(0 if valid else 1)
