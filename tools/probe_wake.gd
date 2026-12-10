extends SceneTree

## Throwaway probe: drives a floating body across still water at 0.6 m/s and
## captures the wake. Each simulation step is separated by frame_post_draw so
## the SubViewport UPDATE_ONCE render completes before the next step reads it.
## Usage: godot --path . --script res://tools/probe_wake.gd -- <label>

const ISLET := preload("res://scenes/islet_graybox.tscn")
const Wake = preload("res://scripts/environment/ripple_wake.gd")
const FRAME := Vector2i(1280, 720)
const SPEED := 0.6
const STEP := 1.0 / 60.0
const START := Vector2(2.5, -1.9)
const RUN_M := 1.9

func _initialize() -> void:
	_capture.call_deferred()

func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	var label := args[0] if args.size() else "probe_wake"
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
	scene.set("force_ripples", true)
	viewport.add_child(scene)
	# Let _ready and build_environment run before accessing children.
	await process_frame
	await RenderingServer.frame_post_draw

	if viewport.get_camera_3d() == null:
		push_error("Graybox scene did not finish building its camera.")
		quit(1)
		return

	var field: Node = scene.get_node_or_null("Ripples")
	if field == null:
		push_error("Ripples node not found — ripple.enabled may be false in environment.json.")
		quit(1)
		return
	var binder: Node = scene.get_node_or_null("RippleBinder")

	var body := Node3D.new()
	body.position = Vector3(START.x, 0.0, START.y)
	scene.add_child(body)
	if binder != null:
		binder.set("target", body)

	var wake := Node.new()
	wake.set_script(Wake)
	scene.add_child(wake)
	var ripple: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/environment.json"))["water"]["ripple"]
	var ripple_boosted: Dictionary = ripple.duplicate()
	ripple_boosted["wake"] = { "interval_s": 0.1, "min_speed_mps": 0.0, "radius_m": 0.3, "amplitude": 2.0 }
	wake.call("attach", body, field, ripple_boosted)
	wake.set_process(false)
	# Keep field._process running so each process_frame triggers a step, OR
	# drive manually: use field._process=false and call step + frame_post_draw.
	# Manual path: one SubViewport render completes per await.
	field.set_process(false)

	# Prime: two blank steps so all three state textures have rendered once.
	for i in 2:
		field.call("step", STEP)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw

	# Move body and inject wake sources, one field step per rendered frame.
	var steps := int(round(RUN_M / SPEED / STEP))
	var settled := int(round(0.8 / STEP))
	for i in steps + settled:
		if i < steps:
			body.position.x += SPEED * STEP
		if binder != null:
			field.call("follow", Vector2(body.global_position.x, body.global_position.z))
		wake.call("step", STEP)
		field.call("step", STEP)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw

	print("PROBE_WAKE injections=%d steps=%d peak=%.5f" % [
		wake.get("injections"), steps, float(field.call("peak"))])

	var water: MeshInstance3D = scene.get_node("Water")
	var material: ShaderMaterial = water.material_override
	var shots: Array = scene.camera_settings["shots"]
	var seabed: Dictionary = shots.filter(func(s): return s["name"] == "seabed_detail")[0]

	await _shoot(scene, viewport, directory, "seabed_wake", seabed)
	material.set_shader_parameter("ripple_enabled", false)
	await _shoot(scene, viewport, directory, "seabed_control", seabed)
	material.set_shader_parameter("ripple_enabled", true)

	var top := Vector3(START.x + RUN_M * 0.5, 9.0, START.y)
	scene.camera.look_at_from_position(top, Vector3(top.x, 0.0, top.z), Vector3.FORWARD)
	await _settle(viewport)
	_save(viewport, directory, "top_wake")
	material.set_shader_parameter("ripple_enabled", false)
	await _settle(viewport)
	_save(viewport, directory, "top_control")
	quit(0)

func _shoot(scene, viewport: SubViewport, directory: String, name: String, shot: Dictionary) -> void:
	scene.aim_camera(shot)
	await _settle(viewport)
	_save(viewport, directory, name)

func _settle(viewport: SubViewport) -> void:
	for _i in 6:
		await process_frame
	await RenderingServer.frame_post_draw

func _save(viewport: SubViewport, directory: String, name: String) -> void:
	var image := viewport.get_texture().get_image()
	if image == null or image.save_png(directory.path_join(name + ".png")) != OK:
		push_error("Capture failed for " + name)
		quit(1)
		return
	print("PROBE ", name, " ", directory.path_join(name + ".png"))
