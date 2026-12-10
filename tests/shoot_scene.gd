extends SceneTree

func _initialize() -> void:
	var svp := SubViewport.new()
	svp.size = Vector2i(1280, 720)
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svp.own_world_3d = true
	get_root().add_child(svp)

	var scene: PackedScene = load("res://scenes/meadow.tscn")
	if not scene:
		push_error("shoot_scene.gd: cannot load meadow.tscn")
		quit(1)
		return

	var meadow: Node = scene.instantiate()
	svp.add_child(meadow)

	_capture.call_deferred(svp)

func _capture(svp: SubViewport) -> void:
	var t0 := Time.get_ticks_usec()
	for _i in 30:
		await process_frame
	var frame_ms := (Time.get_ticks_usec() - t0) / 30000.0
	await RenderingServer.frame_post_draw

	var cam := svp.get_camera_3d()
	if cam:
		print("CAM pos=", cam.global_position, " fwd=", -cam.global_basis.z)
	else:
		print("CAM: none")

	var raw := {
		"frame_ms": frame_ms,
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"objects": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
	}
	var raw_file := FileAccess.open("res://screenshots/metrics_raw.json", FileAccess.WRITE)
	if raw_file:
		raw_file.store_string(JSON.stringify(raw))
		raw_file.close()

	var img := svp.get_texture().get_image()
	if not img:
		push_error("shoot_scene.gd: subviewport image is null")
		quit(1)
		return

	var out_dir  := ProjectSettings.globalize_path("res://screenshots")
	DirAccess.make_dir_absolute(out_dir)
	var out_path := out_dir + "/round_latest.png"
	var err      := img.save_png(out_path)
	if err != OK:
		push_error("shoot_scene.gd: save_png failed: " + str(err))
		quit(1)
		return

	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var snap  := out_dir + "/shot_" + stamp + ".png"
	img.save_png(snap)

	print("SCREENSHOT:" + out_path + " " + str(img.get_width()) + "x" + str(img.get_height()))
	print("SNAPSHOT:" + snap)
	quit(0)
