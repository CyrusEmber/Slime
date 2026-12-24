extends "res://tests/test_mainland_play.gd"

## Exercise the public generator through a serialized plan. Walk from the
## end of each road through the real doorway, then turn and walk back.
func _run() -> void:
	seed(2485)
	var original := Rules.new()
	_check(original.read_file(Rules.WORLD), "world")
	var data := original.draft()
	data.valley.mode = "mainland"
	if "--shoal" in OS.get_cmdline_user_args():
		data.valley.terrain_seed = 76
	_check(original.parse(data), "mainland")
	var plan := Rules.new()
	_check(plan.parse(JSON.parse_string(JSON.stringify(original.draft()))), "reload")
	var entry := Entry.instantiate()
	island = entry.get_node("Islet")
	island.pcg_plan = plan
	island.playable = true
	island.weather_seed_override = 2485
	root.add_child(entry)
	current_scene = entry
	for tick in 8:
		await physics_frame
	var world := plan.valley
	var land := world.mainland
	var layer: Node3D = island.opening.layer
	_check(layer != null and layer.get_script().resource_path == Rules.Valley.Mainland.PROVIDER, "real v1 layer")
	if layer:
		_check(world.mainland.churches.size() == 2 and layer.sources.size() == 3, "both churches plus city")
		await _response(world, layer)
		for site in land.lots:
			if site.kind != "cave":
				await _threshold(site)
	unload_current_scene()
	for tick in 5:
		await process_frame
	print("PASS_MAINLAND_LANDMARKS=", passed)
	quit(0 if passed else 1)


func _response(world: RefCounted, layer: Node3D) -> void:
	var opening = island.opening
	frame = world.mainland.cave.frame
	var start := frame * Vector3(0, 0.84, -22)
	var state = island.course.player_state
	var before: Color = state.body.body_surface_material().get_shader_parameter("cargo_color")
	state.spawn("primitive", start)
	body = state.body
	var material: ShaderMaterial = body.body_surface_material()

	island.camera.arrive(start, start - frame.basis.z * 5)
	island.camera._orbit_pitch = deg_to_rad(island.OPENING_PITCH) - island.camera._base_elevation()
	var fx: Node3D = layer._effects
	for i in 60:
		await physics_frame
		if opening.responded:
			break
	# physics_frame fires before the next physics update, after the previous
	# frame's effects pass. The colony resets core tint during physics.
	print("PAIR ", opening.responded, " ", fx.shell.get_shader_parameter("pulse"), " ", material.get_shader_parameter("cargo_color"))
	_check(opening.responded and fx._body == body and fx.shell.get_shader_parameter("pulse") > 0
			and material.get_shader_parameter("cargo_color") != before, "synchronous body and halo response")
	for tick in 90:
		await physics_frame
	_check(fx._body == null and fx.shell.get_shader_parameter("pulse") == 0
			and material.get_shader_parameter("cargo_color") == before, "return to ambient")
	var old: Node3D = layer.get_child(0)
	var land = world.mainland
	_check(layer.rebuild(land.profile, land.churches, island._material_library, island.weather.state, true),
			"rebuild live layer")
	for tick in 12:
		await physics_frame
	_check(not is_instance_valid(old) and layer.get_child_count() == 1 and layer._effects.streams.size() == 3
			and opening.responded and layer._effects._body == null, "rebuild retires old emitters without replay")
	for box in layer.weather_cover:
		_check(island.course.settlement_cover.count(box) == layer.weather_cover.count(box), "no duplicate roofs")


func _threshold(site: Dictionary) -> void:
	frame = site.frame
	var road := Vector3(site.at.x, frame.origin.y + 0.84, site.at.y)
	var start := frame.affine_inverse() * road
	island.course.player_state.spawn("primitive", road)
	body = island.course.player_state.body
	island.camera.arrive(road, frame.origin)
	for tick in 32:
		await physics_frame
	_check(await _walk(Vector2(0, 1.3)), site.kind + " enter nave")
	print("DOOR ", site.kind, " start=", start, " inside=", _local())
	_check(not island.weather.surfaces.exposure.exposed(body.body_center()), site.kind + " roof")
	island.camera.arrive(body.body_center(), road)
	_check(await _walk(Vector2(start.x, start.z)), site.kind + " walk back to road")
	print("RETURN ", site.kind, " ", _local())
