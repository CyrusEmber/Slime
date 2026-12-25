extends SceneTree

const Rules := preload("res://scripts/gen/poi_regions.gd")
const Provider := preload("res://tests/mainland_provider.gd")
const Cover := preload("res://scripts/pcg/valley_cover.gd")
const Waypost := preload("res://scripts/pcg/valley_waypost.gd")
const Routes := Rules.Valley.Routes
const Field := Rules.Valley.Field
var passed := true
var previous_lip := Vector2.INF


func _check(ok: bool, message: String) -> void:
	if not ok:
		passed = false
		push_error(message)


func _initialize() -> void:
	_check_guide_clearance()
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
	_check_guide(world, fork, terrain)
	_check_mileposts(world)
	var plots := Cover.forage(plan)
	_check(plots == Cover.forage(plan), "forage replay")
	for source in ["near", "chia"]:
		_check(plots.keys().any(func(at): return plots[at] == source and at.distance_to(fork) <= 10.01),
				"opening forage " + source)
	for at: Vector2 in plots:
		_check(not plan.masked(at, "flowers") and world.field.height(at) > world.field.water_level,
				"dry forage outside roads and lots")
	_check(plots.keys().any(func(at): return world.reserved(at) and not world.reserved(at, true)),
			"low plants in the protected vista")
	var choices := {}
	for line in world.routes.roads:
		if line[0] == fork and line[-1] != land.cave.door:
			choices[line[-1]] = true
		if line[-1] == fork:
			choices[line[0]] = true
	_check(choices.size() >= 2 and world.routes.jetty.is_finite(), "two destinations and lake shelter")
	_routes(world, fork)
	if terrain == 76:
		_check_survey(plan)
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
			and copy.valley.routes.fork_guide == world.routes.fork_guide \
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


func _check_guide_clearance() -> void:
	var field := Field.new()
	field.heights.resize(Field.SIDE * Field.SIDE)
	field.heights.fill(1.0)
	field.track.resize(Field.SIDE * Field.SIDE)
	var fork := Field.RECT.get_center()
	var end := fork + Vector2.UP * 10
	var lots: Array[Rect2] = [Rect2(fork + Vector2.UP * 8, Vector2(8, 8))]
	for blocked in [false, true]:
		var paths := Routes.new()
		paths._land = field
		paths.roads.append(PackedVector2Array([end, fork]))
		paths._place_guide(fork, Basis.IDENTITY, {end: "mill"}, lots)
		if blocked:
			_check(paths.fork_guide.is_empty() and paths.reservations.is_empty(), "no room for guide")
		else:
			_check(not paths.fork_guide.is_empty() and paths.fork_guide.at.x < fork.x, "use free left verge")
			lots.append(Rect2(fork - Vector2.ONE * 8, Vector2(8, 8)))


func _check_guide(world: Rules.Valley, fork: Vector2, terrain: int) -> void:
	var guide := world.routes.fork_guide
	_check(not guide.is_empty(), "cave fork has a guide")
	if guide.is_empty():
		return
	_check_carving(guide, terrain)
	var axis: Basis = world.mainland.cave.frame.basis
	var right := Vector2(axis.x.x, axis.x.z)
	var delta: Vector2 = guide.at - fork
	_check(guide.basis == axis and delta.dot(right) > 3.0 and delta.dot(right.orthogonal()) > 0,
			"guide faces arrival, clear of skyline")
	for x in [-1.2, 0.0, 1.2]:
		var at: Vector2 = guide.at + right * x
		_check(world.routes.reserved(at) and world.field.track[Field.nearest(at)] <= 0.01 \
				and world.field.height(at) > world.field.water_level, "dry reserved shoulder")
	# Surveyed bearings are clockwise from cave forward. Include reversed
	# links, duplicate return trips and distinct destinations on one exit.
	var expected: Array = {
		2485: [[-42, ["kingdom"]], [93, ["cathedral"]], [-118, ["harbour", "spring"]]],
		76: [[-20, ["mill"]], [-101, ["pottery"]]],
		2026: [[-13, ["kingdom"]], [-105, ["mill", "timber", "spring"]]],
	}[terrain]
	_check(guide.rows.size() == expected.size(), "one arrow per departure")
	for i in mini(guide.rows.size(), expected.size()):
		var arrow: Vector2 = guide.rows[i].arrow
		_check(guide.rows[i].names == expected[i][1] and arrow.is_normalized() \
				and absf(rad_to_deg(atan2(arrow.x, arrow.y)) - expected[i][0]) < 2, "fork bearing and names")


func _check_carving(guide: Dictionary, terrain: int) -> void:
	var preview := Waypost.new()
	var live := Waypost.new()
	preview.guide(guide, false, terrain)
	live.guide(guide, true, terrain)
	_check_surfaces(preview, live, 1.2)


func _check_mileposts(world: Rules.Valley) -> void:
	_check(not world.routes.posts.is_empty(), "mainland includes distance signs")
	for post in world.routes.posts:
		var detail := world.stream("sign/%s" % post.at).randi()
		var preview := Waypost.new()
		var live := Waypost.new()
		preview.milepost(post, false, detail)
		live.milepost(post, true, detail)
		var forward := Vector3(post.dir.x, 0, post.dir.y)
		_check(live.frame.basis.x.is_equal_approx(forward), "milepost follows the road tangent")
		_check_surfaces(preview, live, 1.42)


## Normals split vertices at every bevel. Match edges by position so a
## missing cap or a collapsed inset is caught even at a hard seam.
func _check_surfaces(preview: Waypost, live: Waypost, half_width: float) -> void:
	_check(preview._fixed.is_empty() and live._fixed.size() == 1, "only the carved body collides in play")
	for part in ["carving", "ironwork", "panes"]:
		var mesh: ArrayMesh = live._shapes[part]
		var faces := mesh.get_faces()
		_check(not faces.is_empty() and faces == preview._shapes[part].get_faces(), "same waypost in F7 and play")
		if part == "carving":
			faces = Transform3D(Basis.from_scale(Waypost.WaypostMesh.STOCK), Vector3.ZERO) * faces
		var bounds := AABB(faces[0], Vector3.ZERO)
		var edges := {}
		for i in range(0, faces.size(), 3):
			var a := faces[i]
			var b := faces[i + 1]
			var c := faces[i + 2]
			bounds = bounds.expand(a).expand(b).expand(c)
			_check(a.is_finite() and b.is_finite() and c.is_finite() \
					and (b - a).cross(c - a).length_squared() > 1e-14, "finite waypost triangle")
			for pair in [[a, b], [b, c], [c, a]]:
				pair.sort()
				edges[pair] = edges.get(pair, 0) + 1
		_check(bounds.position.x >= -half_width and bounds.end.x <= half_width, "inside the reserved shoulder")
		_check(edges.values().all(func(count): return count == 2), "closed waypost mesh " + part)


## Compare the indexed survey with world-space samples on the same graded
## terrain. Seed 76 includes the extended pier beyond the harbour bounds.
func _check_survey(plan: Rules) -> void:
	var field := plan.valley.field
	var sites := plan.valley.sites.duplicate()
	sites.append_array(plan.valley.mainland.lots)
	var routes := Routes.new()
	routes._land = field
	routes._survey(sites, plan.buildings)
	var grid := routes._grid
	for row in range(1, Routes.SIDE - 1):
		for col in range(1, Routes.SIDE - 1):
			var id := row * Routes.SIDE + col
			var at := Field.ORIGIN + Vector2(col, row) * Routes.STEP
			var y := field.height(at) - field.water_level
			var dry := y >= 0.44 and y <= 17.0 and field.grade(at) <= 0.4
			var allowed := dry and not Routes._occupied(at, sites, plan.buildings)
			if grid.has_point(id) != allowed:
				_check(false, "survey clearance at %s" % at)
				return
			if not allowed:
				continue
			var cost := 1.0 + field.grade(at) * 4.0 + maxf(0, 1.0 - y) + field.vegetation[Field.nearest(at)] * 0.3
			_check(is_equal_approx(grid.get_point_weight_scale(id), cost), "survey weight")
			for other: int in [id - 1, id - Routes.SIDE, id - Routes.SIDE - 1, id - Routes.SIDE + 1]:
				if not grid.has_point(other):
					continue
				var p := grid.get_point_position(other)
				var link := absf(field.height(p) - y - field.water_level) <= 0.35 * at.distance_to(p) \
						and field.height(at.lerp(p, 0.5)) > field.water_level + 0.3
				if grid.are_points_connected(id, other) != link:
					_check(false, "survey edge %s to %s" % [at, p])
					return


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
