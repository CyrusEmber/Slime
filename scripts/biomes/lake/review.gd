extends SceneTree

const Survey := preload("res://scripts/biomes/lake/survey.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args == PackedStringArray(["trial"]):
		_trial()
		return
	if args.size() != 3 or args[2] not in ["v1", "v2"] or not RenderingServer.get_rendering_device():
		push_error("Expected GPU capture with output, scratch and v1 or v2")
		quit(1)
		return
	var folder: String = args[0] + "/"
	var scratch: String = args[1] + "/"
	seed(2485)
	var view := SubViewport.new()
	view.size = Vector2i(640, 360)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.weather_preset = "sunset"
	island.weather_seed_override = 421
	view.add_child(entry)
	var rig := island.get_node("WeatherRig")
	rig.set_shadows(0)
	rig.grass_quality = 0
	rig.set_ray_shadows(false)
	rig.set_ray_reflections(false)
	rig.set_indirect_light(false)
	rig.set_slime_ssr(false)
	rig.set_wet_surface_ssr(false)
	view.msaa_3d = Viewport.MSAA_DISABLED
	var clock: Node = island.weather
	clock.set_physics_process(false)
	island.set_weather("sunset")
	clock.set_review_hour(15.0)
	clock.publish()
	var state: Node = island.course.player_state
	var region: Node = island.valley_region
	var survey := Survey.new()
	var rows := survey.sample(island.pcg_plan, region.cells, [], region.cover.rock_at)
	var result := survey.resolve(rows)
	var sites := {}
	state.water_learned = true
	for item in result.records:
		if not sites.has(item.species):
			sites[item.species] = item
			print("SHOT ", item.species, " ", item.candidate, " ", item.transform.origin)
	for layer in entry.find_children("*", "CanvasLayer", true, false):
		if layer.layer >= 0:
			layer.hide()
	var frame := 0
	var good := true
	for id in ["pond_turtle", "crystal_jellyfish", "swan", "koi", "lakeside_birch", "pond_cypress", "lake_shore_pine"]:
		if not sites.has(id):
			good = false
			push_error("Missing view " + id)
			continue
		var item: Dictionary = sites[id]
		var focus: Vector3 = item.transform.origin
		var dir: Vector3 = item.transform.basis.z
		var start: Vector3 = item.landing + Vector3.UP * 0.65
		if id == "pond_turtle":
			start = focus + Vector3.UP * 0.73
		elif id == "crystal_jellyfish":
			start = focus - dir * 2.1
		elif id in ["swan", "koi"]:
			start = focus - dir * 2.6 + Vector3.UP * 0.45
		elif item.tree:
			start = focus + dir * 5.0
			start.y = maxf(item.surface, island.pcg_plan.valley.field.height(Vector2(start.x, start.z))) + 0.6
		print("START ", id, " ", start)
		state.spawn("rock" if id == "crystal_jellyfish" else "water", start)
		island.camera.arrive(start, focus)
		if id == "crystal_jellyfish" or item.tree:
			island.camera._orbit_pitch = deg_to_rad(3.0 if not item.tree else -5.0) - island.camera._base_elevation()
		if id == "pond_turtle":
			island.camera.arrive(start, item.landing)
			island.camera._orbit_yaw += 0.78
		else:
			island.camera._orbit_yaw += 0.31 if item.tree else 0.48
		if item.tree:
			rig.set_shadows(3)
			rig.grass_quality = 2
			rig.set_slime_ssr(true)
			rig.set_wet_surface_ssr(true)
			view.msaa_3d = Viewport.MSAA_4X
			view.size = Vector2i(3840, 2160)
		else:
			rig.set_shadows(1)
			view.size = Vector2i(1280, 720)
		for i in (31 if id == "crystal_jellyfish" else 12):
			await RenderingServer.frame_post_draw
		print("CAM ", id, " ", island.camera.global_position, " fov ", island.camera.fov)
		if view.get_texture().get_image().save_png(folder + id + ".png") != OK:
			quit(1)
			return
		if id in ["pond_turtle", "crystal_jellyfish"]:
			view.size = Vector2i(640, 360)
			rig.set_shadows(0)
			for i in (156 if id == "pond_turtle" else 90):
				if id == "pond_turtle" and i == 98:
					state.apply_load(0.7)
				await RenderingServer.frame_post_draw
				if i % 3 == 0:
					if view.get_texture().get_image().save_png(scratch + "%03d.png" % frame) != OK:
						quit(1)
						return
					frame += 1
			state.apply_load(0.0)
	quit(0 if good and frame == 82 else 1)


## Disposable local walk-through. This uses the ordinary play entry without
## a slot directory, so the arrival never becomes a saved checkpoint.
func _trial() -> void:
	seed(2485)
	var entry: Node = load("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	var island := entry.get_node("Islet")
	var result: Dictionary = island.valley_region.biomes.lakes
	for site in result.records:
		if site.species == "pond_turtle":
			var state: Node = island.course.player_state
			var start: Vector3 = site.landing + Vector3.UP * 0.65
			state.spawn(state.form_id, start)
			island.camera.arrive(start, site.transform.origin)
			print("LAKE_TRIAL ", site.home, " landing=", start)
			return
	push_error("No reachable turtle landing")
	quit(1)
