extends SceneTree

## Capture the real player while charging and landing. Pass a fresh output
## directory, scratch frame directory and 0 or 1 through tools/capture.py.
const SHOTS := [0, 31, 45, 62, 80, 96, 115]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or args[2] not in ["0", "1"] or not DirAccess.dir_exists_absolute(args[1]):
		push_error("Expected <output> <scratch> <0|1>")
		quit(1)
		return
	var enabled := args[2] == "1"
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	seed(2485)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.weather_preset = "sunset"
	island.weather_seed_override = 421
	vp.add_child(entry)
	var rig := island.get_node("WeatherRig")
	rig.set_shadows(preload("res://scripts/render/islet_sunset.gd").Shadows.BALANCED)
	rig.set_ray_shadows(false)
	rig.set_ray_reflections(false)
	rig.set_indirect_light(false)
	var clock: Node = island.weather
	clock.set_physics_process(false)
	island.set_weather("sunset")
	clock.set_review_hour(18.0)
	var state: Node = island.course.player_state
	for layer in entry.find_children("*", "CanvasLayer", true, false):
		if layer.layer >= 0:
			layer.hide()
	var camera: Camera3D = island.camera
	camera.set_process(false)
	camera.set_physics_process(false)
	camera.fov = 46.0
	rig.set_slime_ssr(enabled)
	for i in 55:
		await RenderingServer.frame_post_draw
	var frame := 0
	for kind in ["primitive", "water"]:
		if kind == "water":
			state.water_learned = true
			state.spawn("water", state.checkpoint)
			clock.set_review_hour(0.0)
		clock.inspect("wetness", 1.0)
		if state.form_id != kind:
			push_error("Unexpected form " + state.form_id)
			quit(1)
			return
		for i in 50:
			await RenderingServer.frame_post_draw
		var mat: ShaderMaterial = state.body.body_surface_material()
		if mat.get_shader_parameter("slime_ssr_enabled") != float(enabled):
			push_error("Stale gel material")
			quit(1)
			return
		for i in range(-10, 120):
			if i == 9:
				Input.action_press("jump")
			if i == 33:
				Input.action_release("jump")
			var center: Vector3 = state.body.body_center()
			var yaw := 0.32 * sin(float(i) * TAU / 120.0)
			camera.look_at_from_position(center + Vector3(0, 0.54, 2.02).rotated(Vector3.UP, yaw), center)
			await RenderingServer.frame_post_draw
			if i < 0 or (i % 2 == 1 and i not in SHOTS):
				continue
			var image := vp.get_texture().get_image()
			if i % 2 == 0:
				if image.save_png(args[1].path_join("%04d.png" % frame)) != OK:
					quit(1)
					return
				frame += 1
			if i in SHOTS:
				print("SHOT ", kind, i, " ", center, " ", mat.get_shader_parameter("face_extent"))
				if image.save_png(args[0].path_join("%s_%03d.png" % [kind, i])) != OK:
					quit(1)
					return
	print("SSR_DONE")
	quit()
