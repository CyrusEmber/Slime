extends SceneTree
## Run tools/capture.py --fixed-fps 60 --script res://tools/probe_slime_jump.gd -- OUTPUT_DIR


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not DirAccess.dir_exists_absolute(args[0]):
		quit(1)
		return
	seed(2485)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var entry := preload("res://scripts/gen/phase_one.gd").new()
	entry.slot_fixture = true
	root.add_child(entry)
	current_scene = entry
	for i in 60:
		await process_frame
	var body: Variant = entry.player.get_node("Slime")
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	camera.fov = 34
	var aim := Vector3(0, 0.98, 2)
	camera.look_at_from_position(aim + Vector3(1.35, 0.46, 3.5), aim)
	var start_y: float = body.body_center().y
	var rest_height := 0.0
	var min_height := 1.0
	var peak := 0.0
	var bounce := 0.0
	var landed := -1
	for i in 210:
		await physics_frame
		var tick := i - 78
		if tick == -60:
			Input.action_press("jump")
		if tick == 0:
			Input.action_release("jump")
		await process_frame
		var top := -INF
		for point in body._points:
			top = maxf(top, point.y)
		var height: float = top - body._lowest_point.y
		if i == 8:
			rest_height = height
		if tick >= -60 and tick < 0:
			min_height = minf(min_height, height / rest_height)
		var rise: float = body.body_center().y - start_y
		if tick > 32 and landed < 0 and body._lowest_point.y < 0.031:
			landed = i
		if landed < 0:
			peak = maxf(peak, rise)
		elif i > landed + 6:
			bounce = maxf(bounce, rise)
		await RenderingServer.frame_post_draw
		if i % 2 == 0 and root.get_texture().get_image().save_png(args[0].path_join("%03d.png" % (i / 2))) != OK:
			quit(1)
			return
	var metrics: Dictionary = body.get_metrics()
	print("XPBD height ", min_height, " rise ", peak, " impact ", landed,
			" bounce ", bounce, " cell ", metrics.min_volume, " volume ", metrics.min_total_volume)
	var stable: bool = landed > 0 and metrics.min_volume > 0.0 and metrics.min_total_volume > 0.85
	var expected := absf(min_height - 0.65) < 0.03 and peak > 0.60
	quit(0 if stable and expected else 1)
