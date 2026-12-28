extends "res://tests/batch_case.gd"

const Rules := preload("res://scripts/gen/poi_regions.gd")
const Valley := Rules.Valley
const Exposure := preload("res://scripts/environment/weather_exposure.gd")

var _passed := true


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		_passed = false


func _initialize() -> void:
	_cells()
	_round_trip()
	_shelter()
	print("PASS_VALLEY_PLAN=", _passed)
	_case_done(0 if _passed else 1)


func _cells() -> void:
	var world := Valley.new(2485)
	var extent := Valley.BOUNDS
	_check(extent.size == Vector2(512, 512), "512 metres per side")
	var values := {}
	var area := 0.0
	for z in Valley.COUNT:
		for x in Valley.COUNT:
			var id := Vector2i(x, z)
			var rect := Valley.cell_bounds(id)
			area += rect.get_area()
			_check(Valley.cell_at(rect.position) == id, "One owner at the low corner")
			_check(Valley.cell_at(rect.end - Vector2.ONE * 0.001) == id, "No gaps inside the cell")
			_check(Valley.cell_at(rect.end) != id, "High corner is exclusive")
			values[id] = world.stream("forest", id).randi()
	_check(area == extent.get_area() and values.size() == 64, "Cover the full plan")
	_check(Valley.cell_at(extent.end) == Valley.OUTSIDE and Valley.cell_at(extent.position - Vector2.ONE) == Valley.OUTSIDE,
			"No clamping beyond the area")
	var keys := values.keys()
	keys.reverse()
	for id: Vector2i in keys:
		_check(world.stream("trees", id).randi() != values[id], "Independent layers")
		_check(world.stream("forest", id).randi() == values[id], "Independent cell build order")


func _round_trip() -> void:
	var plan := Rules.new()
	_check(plan.read_file(Rules.WORLD) and plan.valley != null, "Default geography")
	if not plan.valley:
		return
	var geography := plan.valley
	var copy := Rules.new()
	_check(copy.parse(JSON.parse_string(JSON.stringify(plan.draft(), "", true, true))), "Read a saved plan")
	_check(copy.valley.terrain_seed == geography.terrain_seed and copy.regions == plan.regions, "Retain plan inputs")
	var broken := plan.draft()
	broken.valley.version += 1
	broken.regions.clear()
	_check(not plan.parse(broken) and plan.valley == geography and plan.regions == copy.regions, "Atomic version rejection")
	broken.valley = {"version": 1, "terrain_seed": 0.25}
	_check(not plan.parse(broken), "Reject fractional seed")
	var first := plan._roll(plan.regions[0])
	plan.lock(plan.regions[0])
	plan.world_seed += 1
	plan.reroll(plan.regions[1])
	_check(plan._roll(plan.regions[0]) == first and plan.valley == geography, "Regional draws do not move the land")
	var edge := plan.draft()
	edge.seed = 2147483647
	edge.valley.terrain_seed = 2147483647
	edge.regions[1].id = 2147483647
	edge.regions[1].revision = 2147483647
	edge.regions[1].locked = -1
	_check(copy.parse(edge), "largest saved seed, id and revision")
	copy.reroll(copy.regions[1])
	var index := copy.add(Rect2(-200, 175, 8, 10))
	_check(index >= 0 and copy.regions[index].id == 2 and copy.regions[1].revision == 0,
			"reuse a free id and wrap the draw counter at the file limit")
	var check := Rules.new()
	_check(check.parse(JSON.parse_string(JSON.stringify(copy.draft(), "", true, true)))
			and check.regions == copy.regions, "F7 edits at the limit still reload")
	_check(plan.read_file("res://tests/poi_regions.json") and not plan.valley and not plan.draft().has("valley"),
			"Old drafts stay on the original island")


func _shelter() -> void:
	var mask := Exposure.new()
	mask.add_cover(AABB(Vector3(-42, 2, -24), Vector3(11, 0.5, 13)))
	mask.add_cover(AABB(Vector3(-212, 4.3, 215), Vector3(4.1, 0.7, 3)), true)
	var roof := AABB(Vector3(-176.3, 4, 207.7), Vector3(0.6, 0.5, 0.6))
	mask.add_remote_cover(roof)
	mask.add_remote_cover(AABB(Vector3(-176, 5, 208), Vector3(1, 1, 1)))
	mask.build()
	_check(mask.bounds.size.x < 12 and mask.height(Vector3(-37, 0, -20)) == 2.5,
			"preserve the original roof map when adding the valley")
	_check(mask.height(Vector3(-211, 0, 216)) == 5.0, "traditional F7 house on the mainland")
	for x in [-176.125, -176.001, -176.0, -175.99]:
		for z in [207.91, 207.999, 208.0, 208.12]:
			var ceiling := 6.0 if x >= -176.0 and z >= 208.0 else 4.5
			_check(mask.height(Vector3(x, 0, z)) == ceiling, "negative page seam %s" % Vector2(x, z))
	_check(mask.exposed(Vector3(-176.42, 0, 208.12)) and mask.exposed(Vector3(-176, 6, 208)),
			"do not spread shelter across an entire page")
