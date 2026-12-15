extends SceneTree

## Run with tools/capture.py --fixed-fps 60 --script res://tools/probe_space_slime.gd -- LABEL
var _folder: String
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_valid_filename() or args[0] in [".", ".."]:
		quit(1)
		return
	_folder = "res://screenshots/islet/" + args[0]
	if DirAccess.dir_exists_absolute(_folder) or DirAccess.make_dir_recursive_absolute(_folder) != OK:
		quit(1)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	var course: Node3D = entry.get_node("Islet").course
	if not is_instance_valid(course) or not course.has_node("SpaceSlime"):
		push_error("Space slime failed to load.")
		quit(1)
		return
	var camera: Camera3D = course.camera
	for layer in entry.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for i in 60:
		await RenderingServer.frame_post_draw
	_save("follow")
	camera.set_process(false)
	camera.set_physics_process(false)
	var player: Node3D = course.player_state
	var center: Vector3 = player.body.body_center()
	var aim := center + Vector3(0.34, 0.32, 0.18)
	camera.look_at_from_position(aim + Vector3(0.2, 0.42, 2.15), aim)
	var times := PackedFloat32Array()
	var companion := course.get_node_or_null("SpaceSlime")
	var extrema := Vector2(INF, 0.0)
	var record := OS.get_environment("SLIME_RECORD_FLIGHT") == "1"
	for i in 480:
		await RenderingServer.frame_post_draw
		if record and i % 2 == 0:
			_record(i / 2)
		if companion:
			var lens: MeshInstance3D = companion.get_child(0)
			var diameter: float = lens.mesh.size.x / companion.QUAD_MARGIN * lens.material_override.get_shader_parameter("breath")
			extrema = Vector2(minf(extrema.x, diameter), maxf(extrema.y, diameter))
		if i > 60:
			times.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		if i in [12, 20, 21, 22, 23, 24, 30, 60, 120, 180, 240, 300, 360, 420]:
			_save("idle_%d" % i)
	times.sort()
	print("VIEWPORT_GPU_MS=", times[times.size() / 2])
	if companion:
		print("DIAMETER_M=", extrema)
	camera.look_at_from_position(center + Vector3(1.8, 1.65, 1.0), center)
	for i in 5:
		await RenderingServer.frame_post_draw
	await _pair("overlap", companion)
	camera.look_at_from_position(center + Vector3(-1.6, 1.3, 0.5), center + Vector3.UP * 0.32)
	await _pair("grass", companion)
	if record:
		camera.set_process(true)
		camera.set_physics_process(true)
		camera.reset_orbit()
		for i in 300:
			if i == 25:
				Input.action_press("move_left")
			if i == 90:
				Input.action_release("move_left")
			if i == 140:
				Input.action_press("move_right")
			if i == 210:
				Input.action_release("move_right")
			await RenderingServer.frame_post_draw
			if i % 2 == 0:
				_record(240 + i / 2)
		camera.set_process(false)
		camera.set_physics_process(false)
	for point in [Vector3(12, -1.5, -11), Vector3(22, 0.35, -24), Vector3(22, -1.5, -24)]:
		player.spawn("water", point)
		for i in 8:
			var at: Vector3 = player.body.body_center()
			camera.look_at_from_position(at + Vector3(0.4, 0.55, 2.6), at + Vector3.UP * 0.32)
			await RenderingServer.frame_post_draw
		print("WATER_CENTER=", player.body.body_center())
		if companion:
			print("LENS_CENTER=", companion.global_position)
		await _pair("rock" if point.x == 12 else ("shore" if point.y > 0 else "dive"), companion)
	quit(1 if _failed else 0)


func _pair(label: String, companion: Node3D) -> void:
	paused = true
	for i in 3:
		await RenderingServer.frame_post_draw
	_save(label)
	if companion:
		companion.hide()
		for i in 3:
			await RenderingServer.frame_post_draw
		_save(label + "_background")
		companion.show()
	paused = false


func _record(index: int) -> void:
	var frame := root.get_texture().get_image()
	frame.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	if frame.save_jpg(_folder.path_join("frame_%04d.jpg" % index), 0.94) != OK:
		_failed = true


func _save(label: String) -> void:
	if root.get_texture().get_image().save_png(_folder.path_join(label + ".png")) != OK:
		_failed = true
