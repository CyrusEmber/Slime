extends "res://tests/batch_case.gd"

const Rules := preload("res://scripts/gen/poi_regions.gd")
const Survey := preload("res://scripts/pcg/wildlife_plan.gd")
const Cover := preload("res://scripts/pcg/valley_cover.gd")
const Provider := preload("res://tests/mainland_provider.gd")
var _passed := true


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		_passed = false


func _initialize() -> void:
	var previous := []
	for mainland in [false, true]:
		for value in [2485, 76]:
			var plan := Rules.new()
			_check(plan.read_file(Rules.WORLD), "read valley")
			var data := plan.draft()
			data.valley.terrain_seed = value
			if mainland:
				data.valley.mode = "mainland"
			_check(plan.parse(data), "load geography")
			if mainland:
				plan.valley.mainland.provider = Provider
			_check(plan.generate(func(_x, _z): return 1.0, 0.0), "generate")
			var survey := Survey.new()
			var plots := Cover.forage(plan)
			_check("wheat" not in plots.values(), "wheat belongs to farms")
			survey.build(plan, {}, plots)
			_check(_matches_ground(plan, survey), "indexed ground matches the full survey")
			var original := survey.groups.duplicate(true)
			var neighbours := []
			for group in original:
				neighbours.append(original.filter(func(other): return group.at.distance_to(other.at) <= 30).size())
			_check(original.size() > 8 and neighbours.max() > neighbours.min(), "variable local density")
			_check(previous != original, "independent geography")
			previous = original
			survey.build(plan, {}, plots)
			_check(original == survey.groups, "seed replay")
			var species := {}
			for group in original:
				_check(group.homes.size() == 2, "complete pairs")
				for id: String in group.homes:
					species[id] = true
					var point: Vector3 = group.homes[id]
					var at := Vector2(point.x, point.z)
					_check(point == Vector3(at.x, plan.valley.field.height(at), at.y) and point.y > 0.0
							and not plan.masked(at) and plan.valley.field.grade(at) <= 0.13, "dry home")
			_check(species.size() == 8, "eight species %s %d %s" % [mainland, value, species.keys()])
			var first: Vector2 = original.front().at
			plan.exclusions.append({"x": first.x, "z": first.y, "rx": 8, "rz": 8, "kind": "all"})
			survey.build(plan, {}, plots)
			_check(survey.groups.all(func(g): return first.distance_to(g.at) > 6.0), "exclude edited lot")
	print("PASS_wildlife_plan=", _passed)
	_case_done(0 if _passed else 1)


func _matches_ground(plan: Rules, survey: Survey) -> bool:
	var field := plan.valley.field
	var points := PackedVector2Array()
	for group in survey.groups:
		for home: Vector3 in group.homes.values():
			var at := Vector2(home.x, home.z)
			points.append(at)
			points.append((at / Survey.BIN_M).floor() * Survey.BIN_M)
	for area in plan.valley.routes.reservations:
		points.append(area.position)
		points.append(area.get_center())
		points.append(area.end)
	for site in plan.valley.sites:
		points.append(site.bounds.grow(1.0).position)
		points.append(site.bounds.grow(1.0).end)
	for at in points:
		var y := field.height(at)
		var clear := field.RECT.grow(-1.0).has_point(at) and y >= field.water_level + Survey.BUFFER \
				and field.grade(at) <= 0.21 and not plan.masked(at)
		for radius in [0.04, 0.35]:
			var expected := y if clear else INF
			for obstacle: Vector3 in survey._blocked.get(Vector2i((at / Survey.BIN_M).floor()), []):
				if at.distance_to(Vector2(obstacle.x, obstacle.y)) < radius + obstacle.z:
					expected = INF
					break
			if survey.ground(at, radius) != expected:
				push_error("Ground mismatch at %s, radius %s" % [at, radius])
				return false
	return true
