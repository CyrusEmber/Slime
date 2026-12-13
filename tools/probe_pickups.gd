extends "res://tests/test_phase_three.gd"

## Capture the real survival pickups at their existing anchors and in transit.
## Run with --fixed-fps 60 --script res://tools/probe_pickups.gd -- <fresh_label>
var _folder: String
var _metrics := {}


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_valid_filename():
		quit(1)
		return
	_folder = "res://screenshots/islet/" + args[0]
	if DirAccess.dir_exists_absolute(_folder) or DirAccess.make_dir_recursive_absolute(_folder) != OK:
		push_error("Use a fresh capture folder")
		quit(1)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	await _ticks(8)
	var route: Node3D = entry.get_node("Islet").course
	route.camera.set_process_input(false)
	route.camera.reset_orbit()
	await _gm_action("HUD")
	await _ticks(35)
	await _capture_view("follow")
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var family: Node3D = route.colony
	var bag: Node3D = route.resources
	var berry: Node3D = family.foraging.fruit
	var pickups := [berry]
	var aim := berry.global_position
	camera.look_at_from_position(aim + Vector3(0.38, 0.25, 0.89), aim)
	await _capture_view("berry")
	for plot in family.garden.crops.plots:
		aim = plot.at + Vector3.UP * 0.27
		camera.look_at_from_position(aim + Vector3(0.16, 0.68, 1.05), aim)
		await _capture_view(plot.id)
		pickups.append_array(plot.items)
	for item in pickups:
		_check("collect_" + item.kind, bag.collect_item(item))
	await _ticks(14)
	aim = route.player_state.body.body_center()
	camera.look_at_from_position(aim + Vector3(0.85, 0.31, 1.13), aim)
	await _capture_view("carried")
	if _passed:
		await _capture_home(camera, family, bag)
	var file := FileAccess.open(_folder.path_join("metrics.json"), FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_string(JSON.stringify(_metrics, "  "))
	file.close()
	quit(0 if _passed else 1)


func _capture_home(camera: Camera3D, family: Node3D, bag: Node3D) -> void:
	var clod: Node3D = bag.carried.back()
	await _press(&"cargo_release")
	_check("drop", bag.loose.has(clod) and clod.visible)
	if not _passed:
		return
	var garden: Node3D = family.garden
	for id in ["gel_nest", "storage_sac"]:
		_check(id, bag.collect_item(bag.add_item("gel", family._den)) and garden.build(id))
	for i in 3:
		_check("store", bag.store_last(garden.storage, 3))
	_check("shell", bag.collect_item(bag.add_item("fired_shell", family._den)))
	family._use_bowl()
	family._use_bowl()
	await _ticks(70)
	_check("meal", family._view._meal.is_visible_in_tree()
			and family._view._meal.mesh == bag.pickup_mesh("berry"))
	_check("sac", garden._view._contents.size() == 3)
	for i in garden._view._contents.size():
		_check("stored_mesh", garden._view._contents[i].mesh == bag.pickup_mesh(garden.storage[i].kind))
	var at := clod.global_position
	camera.look_at_from_position(at + Vector3(0.26, 0.23, 0.46), at)
	await _capture_view("drop")
	at = garden._view._sac.global_position + Vector3.UP * 0.39
	camera.look_at_from_position(at + Vector3(0.6, 0.56, 0.86), at)
	await _capture_view("sac")
	at = family._view._meal.global_position
	camera.look_at_from_position(at + Vector3(-0.4, 0.38, 0.71), at)
	await _capture_view("bowl")


func _capture_view(label: String) -> void:
	for frame in 6:
		await RenderingServer.frame_post_draw
	var start := Time.get_ticks_usec()
	for frame in 16:
		await RenderingServer.frame_post_draw
	var camera := root.get_camera_3d()
	_metrics[label] = {
		"frame_ms": (Time.get_ticks_usec() - start) / 16000.0,
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"camera": str(camera.global_transform), "fov": camera.fov, "resolution": str(root.size),
	}
	print("METRIC ", label, " ", _metrics[label])
	var image := root.get_texture().get_image()
	_check(label, image != null and image.save_png(_folder.path_join(label + ".png")) == OK)
