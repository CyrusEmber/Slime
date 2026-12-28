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
		var preview := Biomes.new()
		region.add_child(preview)
		preview.populate(island.pcg_plan, region, false, true)
		_check(preview.find_children("*", "CollisionShape3D", true, false).is_empty(), "static preview")
		_check(preview.lakes == live.lakes and preview.banks == live.banks and preview.woods == live.woods,
				"reverse survey with final cover")
		_check(preview.meadow.survey.sites == live.meadow.survey.sites and
				preview.meadow.survey.omitted == live.meadow.survey.omitted, "meadow parity")
		preview.free()
		print("BIOMES ", value, " meadow=", live.meadow.groups.size(), " forest=", live.forest.actors.size(),
				" wetlands=", live.banks.homes.size(), " lake=", live.lake.actors.size())
		_check(not live.meadow.groups.is_empty() and not live.forest.actors.is_empty()
				and not live.banks.homes.is_empty() and not live.lake.actors.is_empty(), "four active regions")
		var player: Node = island.course.player_state
		player.spawn("rock", player.body.body_center())
		var body: RigidBody3D = player.body
		var weather: Node = island.weather
		var bag: Node = island.course.resources
		var route := _route(live, region.world.field)
		var branch: RigidBody3D = live._branches.front()
		branch.set_meta(&"wetland_carrier", live.get_instance_id())
		_check(not bag.collect_item(branch) and branch in bag.loose, "claimed branch cannot be collected twice")
		branch.remove_meta(&"wetland_carrier")
		_check(bag.collect_item(branch), "claim release restores pickup")
		for point in route:
			body.global_position = point + Vector3.UP
			body.linear_velocity = Vector3.ZERO
			await physics_frame
			_check(body.body_center().distance_to(point + Vector3.UP) < 0.5, "checkpoint reached")
			_check(branch in bag.carried, "carried item identity")
			_check(player.body == body and island.weather == weather and island.course.resources == bag
					and region.biomes == live, "same player, climate, inventory and owner")
		unload_current_scene()
		for i in 4:
			await process_frame
	print("PASS_BIOME_ENTRY=", _passed)
	quit(0 if _passed else 1)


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
