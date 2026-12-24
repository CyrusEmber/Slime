extends SceneTree

const Rules := preload("res://scripts/gen/poi_regions.gd")
const Provider := preload("res://tests/mainland_provider.gd")
var passed := true
var previous_lip := Vector2.INF


func _check(ok: bool, message: String) -> void:
	if not ok:
		passed = false
		push_error(message)


func _initialize() -> void:
	for terrain in [2485, 76, 2026]:
		_survey(terrain)
	print("PASS_MAINLAND=", passed)
	quit(0 if passed else 1)


func _survey(terrain: int) -> void:
	var plan := Rules.new()
	_check(plan.read_file(Rules.WORLD), "load legacy")
	var data := plan.draft()
	_check(not data.valley.has("mode"), "legacy remains implicit")
	data.valley.mode = "mainland"
	data.valley.terrain_seed = terrain
	_check(plan.parse(data), "select mainland")
	plan.lock(plan.regions[6])
	plan.valley.mainland.provider = Provider
	var ground := func(_x, _z): return 1.0
	if not plan.generate(ground, 0):
		_check(false, plan.valley.mainland.error)
		return
	var world := plan.valley
	var land := world.mainland
	print("MAINLAND ", terrain, " lip=", land.cave.door, " rejected=", land.rejected)
	_check(previous_lip != land.cave.door, "geography varies")
	previous_lip = land.cave.door
	_check(not world.routes.access.has(-1), "ordinary spawn is not a trial")
	for lot in land.lots:
		for place in world.sites:
			_check(not place.bounds.intersects(lot.bounds), "no overlap with secular sites")
		for other in land.lots:
			_check(lot.id == other.id or not lot.bounds.intersects(other.bounds), "independent lots")
	_check(land.churches.size() == 2 and land.churches[0].frame.basis != land.churches[1].frame.basis, "two yaws")
	_check(is_equal_approx(land.profile.corona_center.y, 1.025 + Rules.Surface.LIFT + 35), "single lift")
	for site in land.churches:
		var door: Vector3 = site.frame * land.profile.lots[site.kind].door
		var at := Vector2(door.x, door.z)
		_check(is_equal_approx(world.field.height(at), door.y) and world.reserved(at), "flush reserved door")
		_check(world.routes.roads.any(func(line): return line[-1].is_equal_approx(at)), "road reaches door")
	var fork: Vector2 = world.routes.access[land.cave.id]
	var choices := {}
	for line in world.routes.roads:
		if line[0] == fork and line[-1] != land.cave.door:
			choices[line[-1]] = true
		if line[-1] == fork:
			choices[line[0]] = true
	_check(choices.size() >= 2 and world.routes.jetty.is_finite(), "two destinations and lake shelter")
	_routes(world, fork)
	var slope := 0.0
	for i in range(-29, 14):
		var point: Vector3 = land.cave.frame * Vector3(0, 0, i * 0.5)
		slope = maxf(slope, world.field.grade(Vector2(point.x, point.z)))
	print("CAVE max slope degrees=", rad_to_deg(atan(slope)), " choices=", choices)
	_check(slope <= 0.4, "exit within existing road survey grade")
	var copy := Rules.new()
	_check(copy.parse(JSON.parse_string(JSON.stringify(plan.draft(), "", true, true))), "round trip")
	copy.valley.mainland.provider = Provider
	copy.regions.reverse()
	_check(copy.generate(ground, 0) and copy.valley.mainland.lots == land.lots \
			and copy.valley.routes.roads == world.routes.roads and copy.valley.field.heights == world.field.heights \
			and copy.valley.field.beds == world.field.beds, "replay with reversed input order")
	var old: Vector3 = land.churches[0].frame.origin
	var index := plan.add(Rect2(Vector2(old.x, old.z) - Vector2.ONE * 4, Vector2.ONE * 8))
	plan.regions[index].mode = "exclude"
	plan.regions[index].kind = "all"
	_check(plan.generate(ground, 0) and plan.valley.mainland.churches[0].frame.origin != old, "exclude church")
	_check(world.sites[0] == plan.valley.sites[0], "unrelated locked mill remains fixed")
	world = plan.valley
	plan.regions[index].rx = 500
	plan.regions[index].rz = 500
	_check(not plan.generate(ground, 0) and plan.valley == world and plan.draft() == world.mainland.accepted \
			and str(terrain) in world.mainland.error and "site=" in world.mainland.error, "reject and restore")
	if terrain == 2485:
		var impossible := Rules.Valley.Mainland.new()
		impossible.resolve_provider(terrain)
		impossible.profile = land.profile.duplicate(true)
		impossible.profile.corona_radius = 10000.0
		var site := impossible._choose(world, plan, "cave", impossible.CAVE_HALF, Vector3(0, 0, -15), Vector3(-48, 0, -25))
		_check(site.is_empty() and impossible.rejected.cave.has("sightline"), "reject impossible view")


func _routes(world: Rules.Valley, fork: Vector2) -> void:
	var paths := world.routes
	var field := world.field
	var graph := AStar2D.new()
	var ids := {}
	for line in paths.roads:
		for i in line.size():
			var p := line[i]
			if not ids.has(p):
				ids[p] = ids.size()
				graph.add_point(ids[p], p)
			if i == 0:
				continue
			var a := line[i - 1]
			if a.distance_to(p) > Rules.Valley.Routes.LENGTH:
				_check(paths.bridges.any(func(span):
					var start := Vector2(span.start.x, span.start.z)
					var end := Vector2(span.end.x, span.end.z)
					return (start == a and end == p) or (start == p and end == a)), "span covers gap")
			else:
				for step in 5:
					_check(field.height(a.lerp(p, step * 0.25)) > field.water_level, "dry return lane")
			graph.connect_points(ids[a], ids[p], true)
	for target in [paths.landing, paths.spring, world.mainland.lots[0].door, world.mainland.lots[1].door]:
		var at: Vector2 = target
		_check(ids.has(at) and not graph.get_id_path(ids[fork], ids[at]).is_empty() \
				and not graph.get_id_path(ids[at], ids[fork]).is_empty(), "linked round trip %s" % at)
	var pier := preload("res://scripts/pcg/valley_waypost.gd").new()
	var origin := Vector3(paths.spring.x, field.height(paths.spring), paths.spring.y)
	pier.spring(origin, paths.jetty, field, false, world.stream("spring").randi())
	_check(not pier.weather_cover.is_empty() and field.height(paths.jetty) < field.water_level, "covered shelter over water")
