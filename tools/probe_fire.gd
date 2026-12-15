extends SceneTree

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_valid_filename() or args[0] in [".", ".."]:
		quit(1)
		return
	var folder := "res://screenshots/islet/" + args[0]
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_recursive_absolute(folder) != OK:
		quit(1)
		return
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	var course: Node3D = entry.get_node("Islet").course
	var player: Node3D = course.player_state
	var camera: Camera3D = course.camera
	var previous_camera: Transform3D
	for layer in entry.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	for i in 55:
		await RenderingServer.frame_post_draw
	var fire: bool = player.profiles.has("fire")
	if fire and not player.request_form("fire"):
		quit(1)
		return
	for i in 50:
		await RenderingServer.frame_post_draw
	var failed := false
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for level in [-1.0, 0.1, 0.4, 0.7, 1.0]:
		if level < 0:
			previous_camera = camera.global_transform
		if level >= 0.0:
			camera.set_process(false)
			camera.set_physics_process(false)
			var center: Vector3 = player.body.body_center()
			var aim := center + Vector3.UP * 0.22
			camera.look_at_from_position(aim + Vector3(0.08, 0.38, 1.84), aim)
			if fire:
				player.burn_intensity = level
		var times := PackedFloat32Array()
		for i in 35:
			await RenderingServer.frame_post_draw
			if i >= 20:
				times.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		times.sort()
		var image := root.get_texture().get_image()
		var label := "play" if level < 0 else "burn_%02d" % roundi(level * 10)
		failed = image.save_png(folder.path_join(label + ".png")) != OK or failed
		print(label, " size=", image.get_size(), " center=", player.body.body_center(), " gpu_ms=", times[7])
		if not fire and level >= 0.0:
			break
	if fire:
		var record := OS.get_environment("SLIME_RECORD_FIRE") == "1"
		for frame in (144 if record else 30):
			await RenderingServer.frame_post_draw
			if frame % (3 if record else 10) == 0:
				var path := folder.path_join("motion_%03d.png" % frame)
				var shot := root.get_texture().get_image()
				if record:
					var side := mini(shot.get_width(), shot.get_height())
					shot = shot.get_region(Rect2i((shot.get_width() - side) / 2, 0, side, side))
					shot.resize(480, 480, Image.INTERPOLATE_LANCZOS)
				failed = shot.save_png(path) != OK or failed
		var target: Vector3 = player.body.body_center()
		camera.look_at_from_position(target + Vector3(1.85, 0.36, 0.1), target)
		for frame in 10:
			await RenderingServer.frame_post_draw
		failed = root.get_texture().get_image().save_png(folder.path_join("side.png")) != OK or failed
		camera.global_transform = previous_camera
		for frame in 10:
			await RenderingServer.frame_post_draw
		failed = root.get_texture().get_image().save_png(folder.path_join("play_max.png")) != OK or failed
	quit(1 if failed else 0)
