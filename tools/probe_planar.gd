extends SceneTree

## Capture the same reef sightline with the planar tier off, automatic and forced.
const ISLET := preload("res://scenes/islet_graybox.tscn")
const OUTPUT := "res://screenshots/islet/"
var viewport: SubViewport
var directory: String
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_valid_filename() or args[0] in [".", ".."]:
		quit(1)
		return
	directory = OUTPUT.path_join(args[0])
	if DirAccess.dir_exists_absolute(directory) or DirAccess.make_dir_recursive_absolute(directory) != OK:
		push_error("Use a fresh capture label.")
		quit(1)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var scene := ISLET.instantiate()
	viewport.add_child(scene)
	var tier = scene.get_node("WaterReflection")
	var threshold: float = tier.min_fresnel
	var metrics := {}
	for pitch in [35, 50]:
		var shot: Dictionary = scene.camera_settings["shots"].filter(func(s): return s["name"] == "reef")[0].duplicate()
		shot["pitch_deg"] = pitch
		shot["yaw_deg"] = 145.0
		scene.aim_camera(shot)
		for mode in ["off", "auto", "on"]:
			tier.enabled = mode != "off"
			tier.min_fresnel = 0.0 if mode == "on" else threshold
			for i in 30:
				await RenderingServer.frame_post_draw
			var batches := PackedFloat64Array()
			for batch in 5:
				var start := Time.get_ticks_usec()
				for frame in 30:
					await RenderingServer.frame_post_draw
				batches.append((Time.get_ticks_usec() - start) / 30000.0)
			batches.sort()
			var key := "%d_%s" % [pitch, mode]
			var image := viewport.get_texture().get_image()
			var expected: bool = mode == "on" or (pitch == 35 and mode == "auto")
			failed = failed or tier.active != expected
			failed = image.save_png(directory.path_join(key + ".png")) != OK or failed
			if tier.active:
				failed = failed or tier.viewport.size != viewport.size / 2
				var raw: Image = tier.viewport.get_texture().get_image()
				raw.convert(Image.FORMAT_RGB8)
				raw.linear_to_srgb()
				failed = raw.save_png(directory.path_join(key + "_mirror.png")) != OK or failed
			metrics[key] = {"frame_ms": batches[2], "planar": tier.active}
			print("METRIC ", key, " ", metrics[key])
	var file := FileAccess.open(directory.path_join("metrics.json"), FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_string(JSON.stringify(metrics, "  "))
	print("PASS_planar=", not failed)
	quit(1 if failed else 0)
