extends SceneTree

const Biomes := preload("res://scripts/pcg/valley_biomes.gd")
const Rules := preload("res://scripts/gen/poi_regions.gd")
var _passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error("Biome entry: " + message)
		_passed = false


func _run() -> void:
	for value in [2485, 76]:
		seed(2485)
		var plan := Rules.new()
		_check(plan.read_file(Rules.WORLD), "load world")
		var data := plan.draft()
		data.valley.terrain_seed = value
		data.valley.mode = "mainland"
		_check(plan.parse(data), "prepare mainland")
		var entry := preload("res://scenes/play_test.tscn").instantiate()
		var island := entry.get_node("Islet")
		island.pcg_plan = plan
		island.playable = true
		root.add_child(entry)
		current_scene = entry
		var region: Node = island.valley_region
		var live: Biomes = region.biomes
		var actors: SlimeECS = island.activity.entities
		var everything := actors.compile_query([])
		var live_count := actors.count(everything)
		var preview := Biomes.new()
		region.add_child(preview)
		preview.populate(island.pcg_plan, region, false, true)
		var highlands := _highlands(live, preview, region.world.field, value)
		_check(preview.find_children("*", "CollisionShape3D", true, false).is_empty(), "static preview")
		_check(preview.lakes == live.lakes and preview.banks == live.banks and preview.woods == live.woods,
				"reverse survey with final cover")
		_check(preview.meadow.survey.sites == live.meadow.survey.sites and
				preview.meadow.survey.omitted == live.meadow.survey.omitted, "meadow parity")
		_check(actors.count(everything) == live_count and not preview.meadow._growth, "preview adds no rows")
		var agents := actors.select(actors.compile_query([&"agent", &"view"]))
		var regional := PackedInt64Array()
		for host in [live.forest, live.wetland, live.lake]:
			var views: Array = host.actors if host == live.forest else (host.rigs if host == live.lake else host.encounters.values())
			for view in views:
				var handle: int = host.WorldObject.lookup(view).entity
				regional.append(handle)
				_check(agents.has(handle) and actors.read(handle, &"region") == host.get_instance_id()
						and actors.read(handle, &"view") == view.get_instance_id(), "animal bound to this world and region")
		for animal in live.lake.actors:
			if animal.species == "koi":
				_check(animal.koi_store == actors and actors.alive(animal.koi_id)
						and actors.read(animal.koi_id, &"region") == live.lake.get_instance_id(),
						"live koi belong to the island store")
		preview.free()
		print("BIOMES ", value, " meadow=", live.meadow.groups.size(), " forest=", live.forest.actors.size(),
				" wetlands=", live.banks.homes.size(), " lake=", live.lake.actors.size())
		_check(not live.meadow.groups.is_empty() and not live.forest.actors.is_empty()
				and not live.banks.homes.is_empty() and not live.lake.actors.is_empty(), "four active regions")
		var player: Node = island.course.player_state
		var previous: int = player.entity
		_check(actors.alive(previous) and actors.has_component(previous, &"player"), "player identity")
		_check(not actors.select(actors.compile_query([&"scheduled"])).is_empty(), "scheduled actors registered")
		player.spawn("rock", player.body.body_center())
		_check(previous == player.entity and actors.read(previous, &"view") == player.body.get_instance_id(),
				"body swap preserves logical player")
		var body: RigidBody3D = player.body
		var weather: Node = island.weather
		var bag: Node = island.course.resources
		var crops: RefCounted = island.course.colony.garden.crops
		_check(bag._entities == actors and crops._plots == actors and live.meadow._growth == actors,
				"one store for the active world")
		var all_views := actors.select(actors.compile_query([&"view"]))
		var branch_id: int = bag.branches.front().entity
		var tree_id: int = live.meadow.trees.values().front().entity
		_check(all_views.has(previous) and all_views.has(branch_id) and all_views.has(tree_id)
				and actors.has_component(branch_id, &"pickup") and actors.has_component(tree_id, &"regrow")
				and actors.has_component(crops.plots.front().entity, &"plot_order"), "cross-system query")
		var route := _route(live, region.world.field)
		if not highlands.is_empty() and not route.is_empty():
			route.append_array(highlands)
			route.append(route.front())
		var branch: RigidBody3D = bag.branches.front()
		_check(bag.claim_wood(branch, live), "claim outdoor branch")
		_check(not bag.collect_item(branch) and branch in bag.loose, "claimed branch cannot be collected twice")
		_check(bag.release_wood(branch, live, branch_id), "release outdoor branch")
		_check(bag.collect_item(branch) and branch not in bag.branches, "claim release restores pickup")
		for point in route:
			body.global_position = point + Vector3.UP
			body.linear_velocity = Vector3.ZERO
			await physics_frame
			if not is_instance_valid(body):
				_check(false, "unexpected respawn at %s" % point)
				break
			_check(body.body_center().distance_to(point + Vector3.UP) < 0.5, "checkpoint reached")
			_check(branch in bag.carried, "carried item identity")
			_check(player.body == body and island.weather == weather and island.course.resources == bag
					and region.biomes == live, "same player, climate, inventory and owner")
		var other := actors.spawn({&"region": 999, &"regrow": 4.0}, "other-region")
		actors.set_chunk_filter(SlimeECS.FILTER_ROW_MASK)
		live.meadow._physics_process(0.25)
		_check(actors.chunk_filter_stats().mode == live.meadow.tree_filter(live.meadow.trees.size()),
				"meadow overrides shared filter default")
		live.lake.advance(1.0 / 60, [], [], live.lake.visible_path)
		_check(actors.chunk_filter_stats().mode == 0, "fish remain unfiltered in the same world")
		actors.set_chunk_filter(0)
		_check(actors.read(other, &"regrow") == 4.0 and not live.meadow.remaining().has("other-region"),
				"only local regrowth advances and saves")
		var meadow := live.meadow
		var tree_key: String = meadow.trees.keys().front()
		var old_tree: Node = meadow.trees[tree_key]
		var canopy := old_tree.crown.material_override as ShaderMaterial
		var old_binding: RefCounted = meadow.WorldObject.lookup(old_tree)
		meadow.restore_growth({tree_key: 5.0})
		# Invalidate the presentation cache while preserving the actual survey.
		for site in meadow._last:
			meadow._last[site] = meadow._last[site].duplicate()
			meadow._last[site].stale = true
		meadow.sync(island, region, true, meadow.survey)
		_check(canopy != null and meadow.trees[tree_key].crown.material_override == canopy
				and canopy.get_shader_parameter("weather_history") == island.weather.surfaces.fixed.outpost_wood.last,
				"rebuilt canopy shares the live weather batch")
		_check(not is_instance_valid(old_tree) and not old_binding.valid(meadow)
				and meadow.trees[tree_key].entity == tree_id and meadow.remaining().get(tree_key) == 5.0
				and not meadow.trees[tree_key].attached.visible
				and actors.read(tree_id, &"view") == meadow.trees[tree_key].get_instance_id(),
				"same tree keeps identity and regrowth across presentation rebuild")
		live.free()
		for handle in regional:
			_check(not actors.alive(handle), "regional animal retired on unload")
		_check(not actors.alive(tree_id) and actors.alive(previous) and actors.alive(branch_id)
				and actors.alive(other), "local cleanup preserves foreign rows")
		unload_current_scene()
		for i in 4:
			await process_frame
		_check(actors.stats().entities == 0, "world unload releases actors")
	print("PASS_BIOME_ENTRY=", _passed)
	quit(0 if _passed else 1)


func _highlands(live: Biomes, preview: Biomes, field: Rules.Valley.Field, value: int) -> Array[Vector3]:
	var points: Array[Vector3] = []
	_check(live.highland_omissions == preview.highland_omissions and (live.snow == null) == (preview.snow == null)
			and (live.volcano == null) == (preview.volcano == null), "highland preview parity %d" % value)
	if "--require-highlands" in OS.get_cmdline_user_args():
		_check(live.snow != null and live.volcano != null,
				"real mainland profiles required %d %s" % [value, live.highland_omissions])
	if not field.alpine:
		_check(not live.snow and live.highland_omissions.get("snow") == "no_matching_profile",
				"no unmarked snow")
	elif live.snow and preview.snow:
		_check(live.snow.actors.keys() == preview.snow.actors.keys() and live.snow.playing
				and not preview.snow.playing, "live alpine roster")
		var path: Array = field.alpine.routes.ascent
		points.append(path.front().at)
		points.append(path.back().at)
		points.append(path.front().at)
	else:
		_check(live.highland_omissions.has("snow"), "snow omission reason")
	if field.volcanic.is_empty():
		_check(not live.volcano and live.highland_omissions.get("volcano") == "no_matching_profile",
				"no unmarked volcano")
	elif live.volcano and preview.volcano:
		var plan := live.volcano.plan
		_check(plan == preview.volcano.plan and live.volcano._active and not preview.volcano._active
				and not preview.volcano._harvests and plan.route.front() == plan.return_route.back()
				and plan.route.back() == plan.return_route.front(), "volcano round trip and preview")
		points.append(plan.route.front())
		points.append(plan.route.back())
		points.append(plan.return_route.back())
	else:
		_check(live.highland_omissions.has("volcano"), "volcano omission reason")
	return points


## Check terrain connectivity separately from the live identity probes. The player
## is not driven by this grid. Wet cells represent travel at the water surface.
func _route(live: Biomes, field: Rules.Valley.Field) -> Array[Vector3]:
	var route: Array[Vector3] = []
	if live.meadow.groups.is_empty() or live.forest.actors.is_empty() or live.banks.homes.is_empty() or live.lake.shells.is_empty():
		_check(false, "missing land or water checkpoint")
		return route
	var turtle: Biomes.Lake.Actor = live.lake.shells.keys().front()
	var bank: Dictionary = live.banks.homes.front()
	var swim: Vector2 = bank.route[2]
	route.assign([live.meadow.groups.values().front().cap.position, live.forest.actors.front().position,
			bank.transform.origin, Vector3(swim.x, bank.water, swim.y), turtle.site.landing, turtle.pos])
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(field.RECT).grow(-1)
	grid.cell_size = Vector2.ONE
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for z in range(grid.region.position.y, grid.region.end.y):
		for x in range(grid.region.position.x, grid.region.end.x):
			var at := Vector2(x, z)
			if field.height(at) > field.water_level and field.grade(at) > 0.4:
				grid.set_point_solid(Vector2i(x, z))
	for tree in live.forest.trees + live.meadow.trees.values():
		grid.set_point_solid(Vector2i(roundi(tree.position.x), roundi(tree.position.z)))
	for tree in live.banks.trees + live.lakes.records:
		if tree.get("tree", true):
			grid.set_point_solid(Vector2i(Biomes.Meadow.Survey._xz(tree).round()))
	var previous := Vector2i.MAX
	var steps := 0
	var water := 0
	for point in route:
		var next := Vector2i(roundi(point.x), roundi(point.z))
		if previous != Vector2i.MAX:
			var path := grid.get_id_path(previous, next)
			_check(not path.is_empty(), "terrain route %s to %s" % [previous, next])
			steps += path.size() - 1
			for cell in path:
				if field.height(Vector2(cell)) < field.water_level:
					water += 1
		previous = next
	_check(water > 0 and steps > water, "dry and submerged terrain")
	print("CHECKPOINTS ", route, " steps=", steps, " water=", water)
	return route
