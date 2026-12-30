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
		_check_opening(world, layer)
		_check_roofs(plan)
		_check(not island.valley_region.has_node("ForkGuide"), "no sign at the cave exit")
		if "--highlands" in OS.get_cmdline_user_args():
			await _highlands(world)
		else:
			await _response(world, layer)
			for site in land.lots:
				if site.kind != "cave":
					await _threshold(site)
	unload_current_scene()
	for tick in 5:
		await process_frame
	print("PASS_MAINLAND_LANDMARKS=", passed)
	quit(0 if passed else 1)


func _highlands(world: Rules.Valley) -> void:
	var regions = island.valley_region.biomes
	if not regions.snow or not regions.volcano:
		_check(false, "missing mainland highlands %s" % regions.highland_omissions)
		return
	var routes: Dictionary = world.field.alpine.routes
	var plan: Dictionary = regions.volcano.plan
	var space := island.get_world_3d().direct_space_state
	_check(regions.snow.actors.has("snowball_spirit"), "snow chute has a safe runout")
	var roost := false
	for site in plan.sites:
		if site.species == "cave_bat":
			var top: Vector3 = site.transform.origin
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
					top + Vector3.DOWN, top + Vector3.UP, PhysicsLayers.WORLD))
			roost = not hit.is_empty() and hit.position.distance_to(top) < 0.03
	_check(roost, "physical ceiling at bat anchor")
	for points in [routes.ascent, routes.bypass, routes.chute, plan.route]:
		for sample in points:
			var p: Vector3 = sample.at if sample is Dictionary else sample
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
					p + Vector3.UP, p + Vector3.DOWN, PhysicsLayers.WORLD))
			if hit.is_empty() or hit.position.distance_to(p) > 0.04:
				_check(false, "terrain contact mismatch at %s, got %s" % [p, hit.get("position")])
				return
	print("GROUND_HIGHLANDS ", world.terrain_seed, " snow=", routes.ascent.size(), " volcano=", plan.route.size())
	var climb: Array = routes.ascent.map(func(s): return s.at)
	var descent: Array = routes.bypass.map(func(s): return s.at)
	descent.reverse()
	await _walk_highland(climb, descent, "snow")
	await _walk_highland(plan.route, plan.return_route, "volcano")


func _walk_highland(outward: Array, back: Array, label: String) -> void:
	frame = Transform3D.IDENTITY
	var start: Vector3 = outward.front()
	var foot := start + Vector3.FORWARD * 74
	foot.y = island.height_at(foot.x, foot.z)
	island.course.player_state.spawn("primitive", foot + Vector3.UP * 0.84)
	body = island.course.player_state.body
	island.camera.arrive(foot, start)
	for tick in 32:
		await physics_frame
	var waypoints := [start]
	for lane in [outward, back]:
		for i in range(1, lane.size() - 1):
			var step: Vector3 = lane[i] - lane[i - 1]
			var next: Vector3 = lane[i + 1] - lane[i]
			if step.x != next.x or step.z != next.z:
				waypoints.append(lane[i])
		waypoints.append(lane.back())
	waypoints.append(foot)
	var previous := foot
	for p: Vector3 in waypoints:
		# Keep each goal within the existing walking helper's step budget.
		# Only the initial spawn sets a position. All later motion uses input.
		var count := ceili(previous.distance_to(p) / 10.0)
		for i in range(1, count + 1):
			var goal := previous.lerp(p, float(i) / count)
			if not await _walk(Vector2(goal.x, goal.z)):
				_check(false, label + " interrupted before " + str(goal))
				return
		_check(absf(body.body_center().y - p.y) < 1.5, label + " follows the terrain")
		previous = p
		print("WALK_STEP ", label, " ", _local())
	print("WALK_HIGHLANDS ", label, " returned to ", _local())


func _check_opening(world: RefCounted, layer: Node3D) -> void:
	var land = world.mainland
	var city := layer.find_child("FiveRingCapital", true, false) as Node3D
	var hill := island.valley_region.find_child("Overburden", true, false) as MeshInstance3D
	_check(city != null and hill != null, "installed five-ring city and hillside")
	if not city or not hill:
		return
	var center := city.global_position
	var station: Transform3D = land.cave.frame
	var axis := center - station.origin
	axis.y = 0
	_check(city.global_basis.get_scale().is_equal_approx(Vector3.ONE)
			and land.profile.skyline[0].is_equal_approx(center + Vector3.UP * 350)
			and axis.normalized().dot(-station.basis.z) > 0.99999, "unscaled cathedral on exit axis")
	var space := city.get_world_3d().direct_space_state
	var vessel := station * Vector3(0, 0, 7)
	var spawn := Vector2(vessel.x, vessel.z)
	var shore := false
	for i in 48:
		if world.field.ocean_margin(spawn + Vector2.from_angle(i * TAU / 48) * 35) < 0:
			shore = true
			break
	_check(shore and station.origin.distance_to(center) > 2000, "coastal chamber and distant capital")
	var start := Vector3(vessel.x, world.field.water_level + 60, vessel.z)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, vessel, PhysicsLayers.WORLD))
	_check(not hit.is_empty() and absf(hit.position.y - world.field.height(Vector2(vessel.x, vessel.z), true)) < 0.3,
			"walkable natural surface above the laboratory")
	var extension = land.hinterland
	var join := Vector2(extension.NECK, extension.START)
	var gate := Vector2(center.x, center.z - 615)
	for step in 257:
		var point := join.lerp(gate, step / 256.0)
		_check(extension.height(point) > world.field.water_level, "dry mainland to the city gate")


## A visible flag alone is not a readable skyline. Probe below each tip
## against the actual tree variants, including the distant stand on seed 76.
func _check_roofs(plan: Rules) -> void:
	var land := plan.valley.mainland
	var lip: Vector2 = land.cave.door
	var eye := Vector3(lip.x, land.cave.frame.origin.y + 0.6, lip.y)
	var tower: Vector3 = land.profile.skyline[0]
	var goal := Vector2(tower.x, tower.z)
	var cover = island.valley_region.cover
	var trees = island._material_library.get_meta(&"mainland_trees")
	var tested := 0
	for key: Vector2i in island.valley_region.cells:
		var bounds := Rules.Valley.cell_bounds(key)
		var point := Geometry2D.get_closest_point_to_segment(bounds.get_center(), lip, goal)
		if not bounds.grow(24).has_point(point) or not bounds.intersects(Rules.Valley.Field.RECT):
			continue
		var poses: Dictionary = cover.placements(plan.valley, key, bounds.position, cover._masks(plan, bounds), {})
		for species in preload("res://scripts/pcg/valley_cover.gd").TREES:
			for pose: Transform3D in poses[species]:
				pose.origin += Vector3(bounds.position.x, 0, bounds.position.y)
				var at := Vector2(pose.origin.x, pose.origin.z)
				var local := pose.affine_inverse()
				for part: Dictionary in trees.get_parts(species, hash(at)):
					if part.lod_role != "crown":
						continue
					tested += 1
					var box: AABB = part.mesh.get_aabb()
					for tip: Vector3 in land.profile.skyline:
						var roof := tip - Vector3.UP * 6.0
						_check(box.intersects_segment(local * eye, local * roof) == null, "roof hidden by tree at %s" % at)
	_check(tested > 0, "wooded cells beside the capital approach")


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
	island.camera.face_exit()
	var fx: Node3D = layer._effects
	for i in 60:
		await physics_frame
		if opening.responded:
			# A slow frame can contain several physics updates. The colony
			# resets the core during each tick, then the effects pass applies
			# both colours for rendering. Sample after that pass.
			await process_frame
			await physics_frame
			break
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
