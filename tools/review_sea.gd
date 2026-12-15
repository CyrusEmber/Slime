extends SceneTree

## Run with --fixed-fps 60 and a fresh capture label. Measures the whole viewport.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_valid_filename() or args[0] in [".", ".."]:
		quit(1)
		return
	var folder := ProjectSettings.globalize_path("res://screenshots/islet/" + args[0])
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_recursive_absolute(folder) != OK:
		quit(1)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	var sea = entry.get_node("Islet/Water/Sea")
	var menu := entry.get_node("Islet/WestTerrace/SlimePhysics")
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for i in 45:
		await RenderingServer.frame_post_draw
	var report := {}
	var native: bool = sea.profile != null
	if not native and OS.get_environment("SLIME_BASELINE_FFT") != "1":
		push_error("Native water did not initialize.")
		quit(1)
		return
	if native:
		menu.get_node("Overlay").show()
		menu.find_child("WaterPanel", true, false).pressed.emit()
		for i in 4:
			await RenderingServer.frame_post_draw
		if not menu._gm._water_window.visible or menu._gm._water_window.get_texture().get_image().save_png(folder.path_join("panel.png")) != OK:
			quit(1)
			return
		menu._gm._water_window.hide()
		menu.get_node("Overlay").hide()
	var island = entry.get_node("Islet")
	var camera: Camera3D = island.camera
	camera.set_as_top_level(true)
	camera.set_process(false)
	camera.set_physics_process(false)
	var paired := OS.get_environment("SLIME_PLAY_WATER_REVIEW") == "1"
	if paired:
		for layer in entry.find_children("*", "CanvasLayer", true, false):
			layer.visible = false
		sea.animate = false
	var profiles: Array = sea.profile.presets.keys() if native else ["Baseline"]
	if native and paired:
		profiles = ["Lagoon"]
	for id in profiles:
		if native:
			sea.profile.select(id, 0.0 if paired else 0.5, true)
		var samples := PackedFloat32Array()
		var peak := 0
		for i in (130 if paired else 110):
			if paired:
				sea.get_parent().material_override.set_shader_parameter("water_phase", 1.75 + i / 60.0)
			camera.look_at_from_position(Vector3(5.1, 1.35, -3.8), Vector3(4, 0, -7))
			await RenderingServer.frame_post_draw
			if paired and i >= 10 and i % 2 == 0:
				if root.get_texture().get_image().save_jpg(folder.path_join("view_%03d.jpg" % i), 0.97) != OK:
					quit(1)
					return
			if i >= (70 if paired else 50):
				samples.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
				peak = maxi(peak, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED))
		samples.sort()
		report[id] = {"viewport_gpu_ms": samples[30], "p95_ms": samples[56], "texture_bytes": peak}
		if root.get_texture().get_image().save_png(folder.path_join(id + ".png")) != OK:
			quit(1)
			return
	if native and not paired:
		sea.profile.select("Lagoon", 0.0, true)
		for i in 90:
			var y := lerpf(0.38, -0.48, float(i) / 89.0)
			camera.look_at_from_position(Vector3(5.1, y, -7), Vector3(4, 0.18, -9))
			await RenderingServer.frame_post_draw
			if i in [12, 38, 84]:
				if root.get_texture().get_image().save_png(folder.path_join("cross_%d.png" % i)) != OK:
					quit(1)
					return
		sea.animate = false
		sea.get_parent().material_override.set_shader_parameter("water_phase", 1.75)
		for variant in ["full", "mute_short", "swell", "no_chop", "turn"]:
			sea.profile.select("Ocean", 0.0, true)
			if variant == "mute_short":
				sea.profile.change("mute", true, 0)
			if variant in ["swell", "no_chop", "turn"]:
				for band in 14:
					sea.profile.change("mute", band != 6, band)
				sea.profile.change("spread", 0.0)
				sea.profile.change("direction", 90.0 if variant == "turn" else 0.0)
				sea.profile.change("chop", 0.0 if variant == "no_chop" else 1.5, 6)
			for i in 24:
				camera.look_at_from_position(Vector3(7, 4.5, -3.5), Vector3(8, 0, -8))
				await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(folder.path_join(variant + ".png")) != OK:
				quit(1)
				return
	var file := FileAccess.open(folder.path_join("review.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	print("SEA REVIEW ", report)
	quit(0)
