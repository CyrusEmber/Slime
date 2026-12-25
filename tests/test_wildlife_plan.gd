extends SceneTree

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
			survey.build(plan, {}, plots)
			var original := survey.groups.duplicate(true)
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
	quit(0 if _passed else 1)
