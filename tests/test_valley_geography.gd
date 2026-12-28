extends "res://tests/batch_case.gd"

const Rules := preload("res://scripts/gen/poi_regions.gd")
const Plan := Rules.Valley
const Field := Plan.Field

var _passed := true


func _initialize() -> void:
	# 81 needs a finer shore survey, 76 also needs an extra pier span.
	var seeds := [2485, 2026, 0, 3, 17, 76, 81, 13337, 987654, 704456219, Rules.MAX_DRAFT_INT]
	if "--sweep" in OS.get_cmdline_user_args():
		seeds = range(1, 513)
	elif "--spread" in OS.get_cmdline_user_args():
		# Exercise all nine high bits, including the two ends of the F7 input range.
		var rng := RandomNumberGenerator.new()
		rng.seed = 250470
		var width := (Rules.MAX_DRAFT_INT + 1) >> 9
		seeds.clear()
		for i in 512:
			seeds.append(i * width + rng.randi_range(0, width - 1))
		seeds[0] = 0
		seeds[-1] = Rules.MAX_DRAFT_INT
	for value: int in seeds:
		_survey(value)
	print("PASS_VALLEY_GEOGRAPHY=", _passed)
	_case_done(0 if _passed else 1)


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error("Valley geography: " + label)
		_passed = false


func _survey(value: int) -> void:
	var plan := Rules.new()
	_check(plan.read_file(Rules.WORLD), "load prescribed regions")
	plan.valley = Plan.new(value)
	# The legacy northern island supplies the kingdom gate here. The
	# integration test measures that bridge against its actual terrain.
	var ground := func(_x, _z): return 1.0
	plan.generate(ground, 0.0)
	var world := plan.valley
	var field := world.field
	var paths := world.routes
	var label := " seed %d" % value
	var kinds := {}
	for site in world.sites:
		kinds[site.kind] = true
		_check(paths.access.has(site.id), "road to " + site.kind + label)
		if paths.access.has(site.id):
			var entry: Vector2 = paths.access[site.id]
			var floor_y := field.height(entry)
			_check(floor_y > field.water_level and field.grade(entry) < 0.001,
					"level dry trial entrance " + site.kind + label)
			for x in range(-1, 2):
				for z in range(-1, 2):
					var point := entry + Vector2(x, z) * Field.PITCH
					_check(is_equal_approx(field.height(point), floor_y)
							and is_equal_approx(field.beds[Field.nearest(point)].x, floor_y),
							"level contact patch and water bed " + site.kind + label)
		_check(world.reserved(site.at), "exclude wild cover from " + site.kind + label)
		if site.kind != "ruins":
			_check(field.dry_lot(site.bounds), "dry building foundations " + site.kind + label)
		if site.kind == "harbour":
			_check(field.navigable_berth(site.at, site.extra), "clear quay and hull " + label)
			if value == 76:
				_check(site.extra > 0 and not field.navigable_berth(site.at), "extend past the shoal")
			if value in [2485, 81]:
				_check(site.extra == 0, "prefer the standard reach" + label)
			_check(world.reserved(site.at + Vector2.DOWN * (Field.pier_length(site.extra) + 4.0)),
					"reserve the barge footprint" + label)
		_check(is_equal_approx(field.height(site.at), site.origin.y), "lot center " + site.kind + label)
		for other in world.sites:
			if site.id != other.id:
				_check(not site.bounds.grow(7.99).intersects(other.bounds), "separate lots" + label)
	_check(kinds.has_all(Plan.PLACES), "all production sites and landmarks" + label)
	_check(paths.bridges.size() >= 3 and paths.bridges[0].causeway, "crossings and city link" + label)
	_check(paths.roads.size() > world.sites.size(), "return route and headwater trail" + label)
	_check(paths.jetty.is_finite() and field.height(paths.jetty) < -1.2, "spring pier over deep water" + label)
	_check(paths.posts.size() >= 7, "wayfinding on major approaches" + label)
	for post in paths.posts:
		_check(post.back_m > 0 and post.ahead_m > 0 and post.from != post.to, "post destinations" + label)
		_check(field.track[Field.nearest(post.at)] < 0.02 and world.reserved(post.at),
				"guideposts stand off the lane in reserved space" + label)
		var found := false
		for path in paths.roads:
			var slot := path.find(post.road)
			if slot > 0 and slot < path.size() - 1 and post.dir.is_equal_approx(
					path[slot - 1].direction_to(path[slot + 1])):
				found = true
				break
		_check(found, "arrows point along the generated road" + label)
	for link in paths.bridges:
		_check(link.start.y > 0 and link.end.y > 0, "dry bridge portals" + label)
		for foot: Vector3 in [link.end] if link.causeway else [link.start, link.end]:
			var at := Vector2(foot.x, foot.z)
			_check(is_equal_approx(foot.y, field.height(at)) and is_equal_approx(foot.y, field.beds[Field.nearest(at)].x),
					"abutment meets the rendered, physical and water surfaces" + label)
	if value == 2485:
		var road := paths.roads[0]
		for j in range(1, 4):
			for k in 10:
				var p := road[j - 1].lerp(road[j], k / 10.0)
				_check(field.grade(p) < 0.25, "walkable turn off the causeway at %s" % p)
	for path in paths.roads:
		for point in path:
			_check(field.height(point) > 0.0 and world.reserved(point), "dry road and reservation" + label)
		for i in range(1, path.size()):
			var a := path[i - 1]
			var b := path[i]
			if a.distance_to(b) <= Plan.Routes.LENGTH:
				for t in [0.25, 0.5, 0.75]:
					_check(field.height(a.lerp(b, t)) > 0.0, "no submerged shortcut at a bend" + label)
			else:
				_check(paths.bridges.any(func(link):
					var u := Vector2(link.start.x, link.start.z)
					var v := Vector2(link.end.x, link.end.z)
					return (u == a and v == b) or (u == b and v == a)), "a built span for each long step" + label)
	_check(field.lakes.size() == 2, "lake count" + label)
	for lake in field.lakes:
		_check(field.height(lake) < -3.5, "dive depth" + label)
	for row in range(roundi(Field.SOURCE_Z / Field.PITCH), Field.SIDE - 1):
		var at := Vector2(field.main[row], row * Field.PITCH)
		_check(field.height(at) < 0, "main channel at %s" % at + label)
	for col in Field.SIDE:
		var x := Field.ORIGIN.x + col * Field.PITCH
		if x >= Field.WEST_HEAD and x <= field._west_join:
			_check(field.height(Vector2(x, field.west[col])) < 0, "west brook" + label)
		if x <= Field.EAST_HEAD and x >= field._east_join:
			_check(field.height(Vector2(x, field.east[col])) < 0, "east brook" + label)
	for probe in [Vector2(field.channel_x(182), 182), Vector2(-328, field.west[240]), Vector2(-138, field.east[620])]:
		var bed := field.beds[Field.nearest(probe)]
		var correct := bed.z > 0.0 if probe.y == 182 else (bed.y > 0.0 if probe.x < -300 else bed.y < 0)
		_check(correct and bed.w > 0.95, "current and shelter at %s" % probe + label)
	print("VALLEY seed=", value, " sites=", kinds.size(), " roads=", paths.roads.size(), " bridges=", paths.bridges.size())
	if value == 2485:
		_edits(plan, ground)
	if value == 76:
		_mask_berth(plan, ground)


func _mask_berth(plan: Rules, ground: Callable) -> void:
	var port := plan.valley.sites.filter(func(item): return item.kind == "harbour")
	if port.is_empty():
		_check(false, "missing harbour before exclusion")
		return
	var lot: Dictionary = port[0]
	var shore := Rect2(lot.at + Vector2(-50, 19), Vector2(100, 4))
	_check(not lot.bounds.intersects(shore) and lot.pier.intersects(shore), "exclude only the pier")
	var mask := Rules.region(101, shore)
	mask.mode = "exclude"
	mask.kind = "harbour"
	plan.regions.append(mask)
	plan.generate(ground, 0)
	# This narrow strip still leaves a berth on the next headland.
	var moved := plan.valley.sites.filter(func(item): return item.id == lot.id)
	_check(moved.size() == 1 and moved[0].seed == lot.seed and moved[0].at != lot.at
			and not moved[0].pier.intersects(shore) and plan.valley.routes.access.has(lot.id),
			"relocate the full pier off the protected shore without rerolling")
	# Cover the remaining coastline, leaving the original dry lot untouched.
	var coast := Rect2(lot.at + Vector2(-100, 9), Vector2(200, 44))
	_check(not lot.bounds.intersects(coast), "the inland footprint still fits")
	mask.x = coast.get_center().x
	mask.z = coast.get_center().y
	mask.rx = coast.size.x / 2
	mask.rz = coast.size.y / 2
	plan.generate(ground, 0)
	_check(plan.results[lot.id].blocked != "" and not plan.valley.routes.access.has(lot.id),
			"longer piers cannot bypass a protected coast")
	plan.regions.pop_back()
	plan.generate(ground, 0)
	_check(plan.valley.sites.has(lot) and plan.valley.routes.access.has(lot.id),
			"the original pier returns with the same number of spans")


func _edits(plan: Rules, ground: Callable) -> void:
	var world := plan.valley
	var field := world.field
	var base := field.natural.duplicate()
	var old_rev := world.revision
	var initial := world.sites.duplicate(true)
	var roads := world.routes
	plan.reroll(plan.regions[6])
	plan.generate(ground, 0)
	_check(world.revision == old_rev and world.routes == roads, "regional reroll reuses geography")
	_check(world.sites[0].seed != initial[0].seed and world.sites.slice(1) == initial.slice(1),
			"local detail changes without unrelated edits")
	var replay := Rules.new()
	_check(replay.parse(JSON.parse_string(JSON.stringify(plan.draft(), "", true, true))), "serialized world")
	replay.generate(ground, 0)
	_check(replay.valley.sites == world.sites and replay.valley.routes.bridges == roads.bridges
			and replay.valley.routes.roads == roads.roads and replay.valley.routes.posts == roads.posts
			and replay.valley.routes.jetty == roads.jetty and replay.valley.field.heights == field.heights,
			"deterministic reconstruction")
	var mine: Dictionary = initial[3]
	var mask := Rules.region(100, mine.bounds.grow(62.0))
	mask.mode = "exclude"
	mask.kind = "mine"
	plan.regions.append(mask)
	plan.generate(ground, 0)
	_check(world.sites.size() == 5 and plan.results[mine.id].count == 0 and plan.results[mine.id].blocked != "",
			"excluded mine is reported and not instantiated")
	_check(not world.routes.access.has(mine.id) and field.natural == base, "no stale route or land mutation")
	var i := Field.nearest(mine.at + Vector2.LEFT * 7)
	_check(field.heights[i] == base[i] and field.beds[i].x == base[i], "excavation is reversible")
	plan.regions.pop_back()
	plan.generate(ground, 0)
	_check(world.sites == replay.valley.sites and world.routes.bridges == replay.valley.routes.bridges
			and world.field.beds == replay.valley.field.beds, "restoring a region restores the shared bed")
