extends SceneTree
## Hidden GPU check. Supply a fresh scratch directory and one of cave, city, shore, swim.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[1] not in ["cave", "city", "shore", "swim"] or DisplayServer.get_name() == "headless":
		quit(1)
		return
	var folder := args[0].path_join(args[1])
	if DirAccess.make_dir_absolute(folder) != OK:
		quit(1)
		return
	seed(2485)
	var scene := preload("res://scenes/play_test.tscn").instantiate()
	var island := scene.get_node("Islet")
	if args[1] == "cave":
		var plan := preload("res://scripts/gen/poi_regions.gd").new()
		if not plan.read_file(plan.WORLD):
			quit(1)
			return
		var draft := plan.draft()
		draft.valley.mode = "mainland"
		if not plan.parse(draft):
			quit(1)
			return
		island.pcg_plan = plan
	island.weather_seed_override = 5821
	var begin := Time.get_ticks_msec()
	root.add_child(scene)
	current_scene = scene
	var load_water: Node = island.water_load
	var sea := island.get_node("Water/Sea")
	print("ENTRY build_ms=", Time.get_ticks_msec() - begin, " bed_start=", load_water.requested_ms,
			" bed_published=", load_water.published_ms, " worker_ms=", load_water._job.elapsed_ms)
	var journal: CanvasLayer = island.course.enable_journal(folder)
	var player: Node = island.course.player_state
	var slot: RefCounted = journal.menu.slots[0]
	# A player selects a slot after the title has actually been drawn.
	await RenderingServer.frame_post_draw
	await process_frame
	var data := {}
	var at: Vector3 = player.checkpoint
	var restore := args[1] in ["shore", "swim"]
	if restore:
		at = Vector3(-3.2, -0.42, 2.8) if args[1] == "swim" else Vector3(0.65, 0.85, 2.8)
		data = journal.snapshot.capture()
		data.at = [at.x, at.y, at.z]
		if not slot.write(data, true):
			push_error("Could not write temporary slot")
			quit(1)
			return
		data = slot.read()
		if data.is_empty():
			quit(1)
			return
	var selected := Time.get_ticks_msec()
	if not journal.enter(slot, data):
		quit(1)
		return
	print("ENTRY ", args[1], " at=", at, " waiting=", journal.choosing)
	if journal.choosing != restore or paused != journal.choosing:
		quit(1)
		return
	for frame in 240:
		if not journal.choosing:
			break
		if not paused:
			quit(1)
			return
		await process_frame
	if paused or journal.choosing:
		quit(1)
		return
	var body: SoftBody3D = sea.contacts.target
	print("ENTRY wait_ms=", Time.get_ticks_msec() - selected, " wet=", sea.contacts.wet,
			" initial_y=", body.body_center().y, " initial_lift=", body.water_force.y, " init=", body._initialized)
	if restore:
		var hit: Dictionary = sea.sample(body, Vector2(at.x, at.z), sea.crest_preview.floating_box._ObjectWidth * 0.5)
		print("ENTRY tick=", hit.tick, " depth=", hit.depth)
		if hit.tick < 0 or hit.valid != (args[1] == "swim"):
			quit(1)
			return
	for tick in 5:
		await physics_frame
		print("ENTRY physics=", tick, " y=", body.body_center().y, " lift=", body.water_force.y)
		if tick == 0 and args[1] == "swim" and (body.water_force.y <= 0.0 or body.body_center().y < at.y - 0.0001):
			quit(1)
			return
	if args[1] == "cave":
		var reference: Image = island.bed_image(Vector2(128, 128))
		var pixels: PackedVector4Array = sea.crest_preview._sim.maps.DepthLod.pixels
		reference.convert(Image.FORMAT_RGBAF)
		if pixels.to_byte_array() != reference.get_data():
			push_error("Background bed differs from serial samples")
			quit(1)
			return
		print("ENTRY matching_bed=", pixels.size())
	unload_current_scene()
	for i in 8:
		await process_frame
	print("PASS_water_load_priority=", args[1])
	quit(0)
