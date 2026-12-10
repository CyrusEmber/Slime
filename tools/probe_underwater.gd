extends SceneTree

## Throwaway probe: captures the same XZ from above and below the surface.
## Usage: godot --path . --script res://tools/probe_underwater.gd -- <label>

const ISLET := preload("res://scenes/islet_graybox.tscn")
const FRAME := Vector2i(1280, 720)
const XZ := Vector2(4.0, -6.0)

func _initialize() -> void:
	_capture.call_deferred()

func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	var label := args[0] if args.size() else "probe_underwater"
	var directory := ProjectSettings.globalize_path("res://screenshots/islet/" + label)
	DirAccess.make_dir_recursive_absolute(directory)

	var viewport := SubViewport.new()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	viewport.size = FRAME
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var scene := ISLET.instantiate()
	viewport.add_child(scene)
	if viewport.get_camera_3d() == null:
		push_error("Graybox scene did not finish building its camera.")
		quit(1)
		return

	for case in [["below", -0.4, 0.0], ["below_up", -0.4, 50.0], ["above", 0.5, 0.0]]:
		var name: String = case[0]
		var y: float = case[1]
		var pitch := deg_to_rad(float(case[2]))
		var eye := Vector3(XZ.x, y, XZ.y)
		var aim := eye + Vector3(0.0, sin(pitch), -cos(pitch)) * 6.0
		scene.camera.look_at_from_position(eye, aim, Vector3.UP)
		for frame in 30:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		if image == null or image.save_png(directory.path_join(name + ".png")) != OK:
			push_error("Capture failed for " + name)
			quit(1)
			return
		print("PROBE ", name, " eye=", eye, " pitch=", case[2], " fov=", scene.camera.fov)
	quit(0)
