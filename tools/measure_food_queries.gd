extends "res://tests/batch_case.gd"

## One build, four independent arms. A is the ordered full scan and old
## lake timer. B changes candidate enumeration and lake freshness together.
const Fixture := preload("res://tests/food_fixture.gd")
const Lake := Fixture.Valley.Lake
const Rules := preload("res://scripts/gen/poi_regions.gd")
const DT := 1.0 / 60
const ORDERS := [[0, 1, 3, 2], [1, 0, 2, 3], [2, 3, 1, 0], [3, 2, 0, 1]]
var _reverse := "--reverse" in OS.get_cmdline_user_args()
var _check := "--check" in OS.get_cmdline_user_args()
var _failed := false
var _land: Fixture.Land
var _bag: Fixture.Resources
var _lakes: Array[Lake] = []
var _moving: Fixture.Resources.Pickup


func _initialize() -> void:
	_run.call_deferred()


func _require(value: bool, label: String) -> void:
	if not value:
		push_error(label)
		_failed = true


func _run() -> void:
	seed(2485)
	for far in [0, 64, 512, 2048]:
		_land_case(far, 4, false)
	_land_case(0, 0, false)
	_land_case(0, 48, false)
	_land_case(64, 4, true)
	_lifetime()
	if "--land" not in OS.get_cmdline_user_args() and not _failed:
		await _lake_cases()
	print("PASS_FOOD_COST=", not _failed)
	quit(int(_failed))


func _land_case(far: int, near: int, invalidating: bool) -> void:
	_land = Fixture.land(root)
	_bag = _land.bag
	for i in near:
		_land.meal(Vector3.RIGHT.rotated(Vector3.UP, i * 1.6) * (1.0 + 0.01 * i), i % 2 == 1)
	if invalidating:
		_moving = _land.meal(Vector3.RIGHT * 12, true)
	for i in far:
		_land.meal(Vector3(100 + i, 0, -200), i % 2 == 1)
	_measure("land-%d-%d%s" % [near, far, "-moves" if invalidating else ""], 8 if far >= 512 else 32)
	_moving = null
	_land.free()
	_land = null


func _land_step() -> Array:
	if _moving:
		_moving.position = Vector3.LEFT if _moving.position.x > 0 else Vector3.RIGHT * 12
		if not _bag.hold_loose(_moving, _land) or not _bag.return_held(_moving, _land):
			_failed = true
	return _land.observe()


func _lifetime() -> void:
	var samples := []
	for block in (2 if _check else 13):
		var row := []
		for arm in _order(block):
			var start := Time.get_ticks_usec()
			_land = Fixture.land(root)
			_bag = _land.bag
			_bag.local_food = arm % 2 == 1
			_moving = _land.meal(Vector3.RIGHT * 12, true)
			for i in 64:
				_land.meal(Vector3(100 + i, 0, -200))
			for tick in 32:
				_land_step()
			_land.free()
			row.append(Time.get_ticks_usec() - start)
			_land = null
			_moving = null
		if block:
			samples.append([_order(block), row])
	print("FOOD ", JSON.stringify({"case": "lifetime", "repeats": 1, "samples": samples}))


func _lake_cases() -> void:
	seed(2485)
	var plan := Rules.new()
	_require(plan.read_file(Rules.WORLD), "world")
	var data := plan.draft()
	data.valley.mode = "mainland"
	_require(plan.parse(data), "mainland")
	var entry := _start_play(true, plan)
	var island := entry.get_node("Islet")
	var player: Node = island.course.player_state
	var live: Lake = island.valley_region.biomes.lake
	_bag = island.course.resources
	var records := {"records": live._records.duplicate(true)}
	var fish := live.actors.filter(func(a): return a.species == "koi")
	if fish.is_empty() or not live._koi or island.activity.audit:
		_require(false, "requires native live koi, default sensing and no diagnostics")
		entry.free()
		return
	var population: int = island.activity.entities.stats().entities
	var registration := []
	for arm in 4:
		var start := Time.get_ticks_usec()
		var lake := Lake.new()
		island.add_child(lake)
		lake.build(records, player, _bag)
		lake.set_physics_process(false)
		registration.append(Time.get_ticks_usec() - start)
		_require(lake._koi == live._koi and lake.actors.size() == live.actors.size(), "wrong school")
		_lakes.append(lake)
	var registered: int = island.activity.entities.stats().entities - population
	_require(registered == live.actors.size() * _lakes.size(), "school registration count")
	_measure("lake-idle", 64)
	player.water_learned = true
	player.spawn("water", fish[0].origin + Vector3.UP * 0.7)
	await physics_frame
	var point: Vector3 = fish[0].origin
	point.y = fish[0].site.surface
	var before: int = island.activity.entities.stats().entities
	var added := []
	var berry := _bag.add_item("berry", _bag.to_local(point))
	berry.freeze = true
	added.append(berry)
	for far in [0, 64, 512, 2048]:
		while added.size() <= far:
			var remote := _bag.add_item("berry", _bag.to_local(point + Vector3(100 + added.size(), 0, -200)))
			remote.freeze = true
			added.append(remote)
		_measure("lake-%d" % far, 42)
	_require(_lakes[0].actors.any(func(a): return a.species == "koi" and a.clock > 0.0), "no live koi")
	for item in added:
		_require(_bag.hold_loose(item, live), "release test pickup")
		item.free()
	_require(island.activity.entities.stats().entities == before, "pickup rows leaked")
	var release := []
	for lake in _lakes:
		var start := Time.get_ticks_usec()
		lake.free()
		release.append(Time.get_ticks_usec() - start)
	var retired: int = before - island.activity.entities.stats().entities
	_require(retired == registered, "school rows leaked")
	print("FOOD_META ", JSON.stringify({"registration": registration, "release": release,
			"actors": live.actors.size(), "koi": fish.size(), "loose": _bag.loose.size(),
			"registered": registered, "retired": retired}))
	entry.free()


func _order(block: int) -> Array:
	return ORDERS[(block + int(_reverse)) % ORDERS.size()]


func _measure(label: String, count: int) -> void:
	if _check and not _land:
		for tick in 120:
			for arm in _order(tick):
				_bag.local_food = arm % 2 == 1
				_lakes[arm]._physics_process(DT)
			_match_schools()
		print("FOOD ", JSON.stringify({"case": label, "checked": 120}))
		return
	var samples := []
	var tails := [[], []]
	var cold := []
	for block in (2 if _check else 13):
		var row := []
		var expected: Array
		for arm in _order(block):
			_bag.local_food = arm % 2 == 1
			var start := Time.get_ticks_usec()
			if _land:
				for tick in count:
					_land_step()
			else:
				var lake := _lakes[arm]
				for tick in count:
					lake._physics_process(DT)
			row.append(Time.get_ticks_usec() - start)
			if _check and _land:
				var result := _land.observe()
				if expected.is_empty():
					expected = result
				_require(expected == result, "land result changed " + label)
		if block:
			samples.append([_order(block), row])
		else:
			cold = [_order(block), row]
	if not _check:
		for tick in (240 if _bag.loose.size() > 1000 else 480):
			for arm in _order(tick):
				_bag.local_food = arm % 2 == 1
				var start := Time.get_ticks_usec()
				if _land:
					_land_step()
				else:
					_lakes[arm]._physics_process(DT)
				tails[arm % 2].append(Time.get_ticks_usec() - start)
	print("FOOD ", JSON.stringify({"case": label, "repeats": count, "cold": cold,
			"population": _bag.loose.size(), "samples": samples, "tails": tails}))


func _match_schools() -> void:
	for i in _lakes[0].actors.size():
		var ref := _lakes[0].actors[i]
		for arm in range(1, 4):
			var a := _lakes[arm].actors[i]
			_require(a.action == ref.action and a.pos == ref.pos and a.events == ref.events
					and a.clock == ref.clock and a.elapsed == ref.elapsed and a.phase == ref.phase and a.yaw == ref.yaw,
					"stationary lake order or clock changed")
