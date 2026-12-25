extends SceneTree

## Review one existing PCG pose at LOD0. Pass an empty output folder after --
## and optionally "baseline" for the unmodified recipe, or "mtree" followed
## by an absolute path to the JSON exported by tools/mtree_oak.py.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not DirAccess.dir_exists_absolute(args[0]) or not DirAccess.get_files_at(args[0]).is_empty():
		push_error("Supply an empty output directory for the oak review.")
		quit(1)
		return
	if args.size() > 1 and args[1] == "mtree" and (args.size() != 3 or not FileAccess.file_exists(args[2])):
		quit(1)
		return
	run.call_deferred(args[0], args.has("baseline"), args[2] if args.has("mtree") else "")


func run(directory: String, baseline: bool, mtree_path: String) -> void:
	var out = FileAccess.open(directory.path_join("mesh.txt"), FileAccess.WRITE)
	if not out:
		quit(1)
		return
	create_timer(300.0, true, false, true).timeout.connect(func(): quit(2))
	seed(2485)
	var entry = load("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	var island = entry.get_node("Islet")
	var valley = island.valley_region
	var at = Vector3(-48.0, 1.375987, 10.6)
	island.course.player_state.spawn("water", at)
	island.weather.set_day_minute(840)
	island.weather.day_paused = true
	island.camera.arrive(at, at + Vector3(-3, 0, 4))
	for i in 45:
		await process_frame
	var cam = root.get_camera_3d()
	cam.process_mode = Node.PROCESS_MODE_DISABLED
	var recipes = valley.cover._library.get_meta("mainland_trees")
	var target = Vector3(-72.45, 5.24, 81.36)
	var best = 4.0
	var idx = -1
	var host
	var variant
	for forest in valley.find_children("ForestHLOD", "Node3D", true, false):
		for j in forest._poses.size():
			var foot = forest.to_global(forest._poses[j].origin)
			var d = Vector2(foot.x - target.x, foot.z - target.z).length()
			if d >= best:
				continue
			for k in [0, 2]:
				if forest._parts[j][0][1] == recipes.get_parts("oak", k)[1].mesh:
					idx = j
					host = forest
					variant = k
					best = d
	if idx < 0 or host._levels[idx] == 0:
		quit(3)
		return
	var foot = host.to_global(host._poses[idx].origin)
	out.store_line(str(foot, " variant ", variant, " scale ", host._poses[idx].basis.y.length()))
	# The distant batch remains intact until the camera approaches.
	# Copy the outer array before changing this tree's shared level zero.
	if not baseline:
		var oak = preload("res://tools/mtree_oak.gd").new()
		if not oak.load_parts():
			quit(6)
			return
		var row = JSON.parse_string(FileAccess.get_file_as_string("res://data/mainland_trees.json")).oak
		var seed_value = recipes.variant_seed("oak", int(row.seed), variant)
		var pair = oak.specimen(row.shape, seed_value) if mtree_path.is_empty() else oak.from_mtree(
				mtree_path, row.shape, seed_value)
		if pair.size() != 2:
			quit(7)
			return
		host._parts[idx] = host._parts[idx].duplicate()
		host._parts[idx][0] = pair
	for mesh in host._parts[idx][0]:
		out.store_line(str(mesh.get_aabb(), " triangles ", mesh.get_faces().size() / 3))
	out.flush()
	var path = directory + "/"
	var shots = {
		"front": [Vector3(-65.95, 8.32, 73.18), target],
		"side": [Vector3(-74.5, 6.4, 71.4), target],
		"under": [Vector3(-70, 3.7, 77), Vector3(-75, 6.8, 85)],
		"fork": [foot + Vector3(2.6, 1.65, -2.4), foot + Vector3(0, 4.1, 0)]
	}
	for kind in shots:
		cam.global_position = shots[kind][0]
		cam.look_at(shots[kind][1])
		for n in 14:
			await process_frame
		await RenderingServer.frame_post_draw
		if host._levels[idx] != 0 or root.get_texture().get_image().save_png(path + kind + ".png") != OK:
			quit(4)
			return
	for i in 36:
		var ray = Vector3(0, 0, -9.0).rotated(Vector3.UP, 0.51 - i * 1.98 / 35.0)
		cam.global_position = target + ray + Vector3.UP * 1.8
		cam.look_at(target)
		await process_frame
		await RenderingServer.frame_post_draw
		if host._levels[idx] != 0 or root.get_texture().get_image().save_png(path + "%03d.png" % i) != OK:
			quit(5)
			return
	out.store_line("DONE")
	out.close()
	quit()
