extends SceneTree

## Run through tools/capture.py with --fixed-fps 60. Pass an empty scratch
## directory after -- to record the 30 fps crop of the live island renderer.
const Landscape := preload("res://scripts/environment/vegetation_contact.gd")

var land: Landscape
var palm: Landscape.Plant
var sheet: MultiMesh


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await process_frame
	await process_frame
	var args := OS.get_cmdline_user_args()
	var folder := "" if args.is_empty() else args[0]
	var entry := (load("res://scenes/play_test.tscn") as PackedScene).instantiate()
	root.add_child(entry)
	current_scene = entry
	var island: Node = entry.get_node("Islet")
	land = island.get_node("SurvivalLandscape")
	var course: Node3D = island.course
	var player: Node3D = course.player_state
	var camera: Camera3D = course.camera
	camera.set_process_input(false)
	camera.set_physics_process(false)
	camera.reset_orbit()
	for layer in entry.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	player.water_learned = true
	for frame in range(-42, 450):
		match frame:
			-42: player.spawn("primitive", Vector3(-8.63, 1.57, 4.18))
			22: player.spawn("fire", Vector3(-8.63, 1.57, 4.18))
			50: Input.action_press("move_right")
			86: Input.action_release("move_right")
		if not palm:
			for plant in land._burning:
				if plant.palm:
					palm = plant
					sheet = land._fire_view._surfaces[palm.batches[1].levels[0]].multimesh
					break
		var aim := Vector3(-9.55, 2.18, 4.42)
		if palm:
			aim = palm.zones[4].start - Vector3.UP * 0.58
		var turn := smoothstep(246.0, 342.0, float(frame))
		var offset := Vector3(3.5, 1.4, 2.4).rotated(Vector3.UP, turn * PI * 0.5)
		camera.look_at_from_position(aim + offset, aim)
		camera.fov = 44.0
		await RenderingServer.frame_post_draw
		if frame < 120 or frame >= 432 or frame % 2:
			continue
		if not sheet or sheet.visible_instance_count != 1 or not land._fire_view.visible:
			push_error("Palm is missing during the burn.")
			quit(1)
			return
		if frame in [132, 184, 222, 246, 280, 316, 340, 380, 412]:
			print("MATCH ", frame, " ", player.body.body_center(), " ", land._burning.size(),
					" ", land._clock, " ", land._fire_view.multimesh.visible_instance_count,
					" ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		if not folder.is_empty():
			var path := folder.path_join("%03d.png" % ((frame - 120) / 2))
			var pic := root.get_texture().get_image()
			if FileAccess.file_exists(path) or pic.get_size() != Vector2i(1920, 1080) \
					or pic.get_region(Rect2i(420, 0, 1080, 1080)).save_png(path) != OK:
				push_error("Could not record " + path)
				quit(1)
				return
	if sheet.visible_instance_count != 0 or palm.state != Landscape.State.CHARRED:
		push_error("Fire survived burnout.")
		quit(1)
		return
	# Release the held batches before the rendering server shuts down.
	sheet = null
	palm = null
	entry.queue_free()
	await process_frame
	await process_frame
	print("DONE")
	quit(0)
