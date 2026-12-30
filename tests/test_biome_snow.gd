extends "res://tests/batch_case.gd"

const Fixture := preload("res://scripts/biomes/snow/profile_fixture.gd")
const Region := preload("res://scripts/biomes/snow/region.gd")
const Actor := Region.Actor
const DT := 1.0 / 60
var _passed := true
var _field := Fixture.new(2485)
var _region := Region.new()
var _visitor := Node3D.new()
var _blocked := Vector3.INF
var _rock := false
var _flame := false
var _heat := false
var _hits := {}
var _seen := {}
var _releases := 0


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error("snow: " + label)
		_passed = false


func _query(p: Vector3, actor: Node3D) -> Dictionary:
	var state := _field.query(p, actor)
	state.occupied = p.distance_to(_blocked) < 0.15
	state.flame = _flame
	state.heat = _heat
	if _rock:
		state.surface = "rock"
	return state


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_region)
	root.add_child(_visitor)
	_survey()
	var result := _region.populate(2485, _field.routes, _field.samples, _field.height, _query, true)
	print("snow seed=2485 origin=", _field.origin, " accepted=", result.records.size(),
			" omitted=", result.omitted)
	_check(_region.actors.size() == 4 and _region.pack.size() == 2, "positive homes")
	_check(_region.tracks != null and _region.tracks.multimesh.instance_count > 80, "uphill tracks")
	if _region.actors.size() == 4 and _region.pack.size() == 2:
		_trees()
		for node in _region.get_children():
			if node is Actor:
				print(node.species, " home=", node.position)
				node.changed.connect(func(a): _seen[node.species + "/" + a] = true)
				node.contact.connect(func(id, _a, _t): _hits[id] = _hits.get(id, 0) + 1)
				node.released.connect(func(_r, _p): _releases += 1)
		_ball()
		_fox()
		_ibex()
		_pack()
		var roster := Region.Survey.new().roster
		for group in ["animals", "monsters"]:
			for id in roster[group]:
				for action in roster[group][id].actions:
					_check(_seen.has(id + "/" + action), id + " missing " + action)
		_unload()
	print("snow contacts=", _hits, " releases=", _releases, " PASS_biome_snow=", _passed)
	_region.free()
	_visitor.free()
	_case_done(0 if _passed else 1)


func _survey() -> void:
	var plan := Region.Survey.new()
	var roster := plan.roster
	_check(roster.trees.keys() == ["spruce", "fir", "dwarf_pine"], "tree keys")
	_check(roster.animals.keys() == ["arctic_fox", "ibex", "snow_wolf"] and
			roster.monsters.keys() == ["snowball_spirit"], "species slots")
	var existing: Dictionary = preload("res://data/world/catalog.tres").meadow_recipes()
	for id in roster.animals.keys() + roster.monsters.keys():
		_check(not existing.has(id), "existing wildlife collision")
	for value in [2485, 76]:
		var f := Fixture.new(value)
		var input := f.samples.duplicate(true)
		var before := input.duplicate(true)
		var preview := _region.populate(value, f.routes, input, f.height, f.query, false)
		_check(preview.walk and preview.roll and input == before, "read-only round trip")
		_walk_route(f)
		_check(_region.actors.has("snowball_spirit"), "safe chute")
		if _region.actors.has("snowball_spirit"):
			var spirit: Actor = _region.actors.snowball_spirit
			_region.advance(DT)
			_check(spirit.elapsed == 0, "preview frozen")
		input.reverse()
		var play := _region.populate(value, f.routes, input, f.height, f.query, true)
		_check(preview == play and not play.records.is_empty(), "reversed worker order")
		var homes := {}
		for item in play.records:
			_check(not homes.has(item.home), "unique home")
			homes[item.home] = true
		var broken := f.routes.duplicate(true)
		broken.chute[-2].surface = "void"
		var unsafe := plan.build(value, broken, input)
		_check(unsafe.walk and not unsafe.roll and "unsafe_runout" in unsafe.omitted.values()
				and unsafe.records.size() == play.records.size() - 1, "void cancels only roll")
		for key in ["ascent", "bypass"]:
			broken = f.routes.duplicate(true)
			broken[key][8].surface = "crevasse"
			_check(plan.build(value, broken, input).records.is_empty(), key + " gap")
		broken = f.routes.duplicate(true)
		broken.bypass = broken.ascent.duplicate()
		_check(not plan.build(value, broken, input).walk, "independent bypass")
		var rival: Dictionary = input.back().duplicate()
		rival.at.x += 0.75
		input.append(rival)
		var overlap := plan.build(value, f.routes, input)
		input.reverse()
		_check("occupied" in overlap.omitted.values() and plan.build(value, f.routes, input) == overlap,
				"stable clearance arbitration")
		var bad := []
		for key in ["profile", "persistent_snow", "owner", "excluded", "clearance", "grade", "volcanic"]:
			var s: Dictionary = f.samples[bad.size()].duplicate()
			s[key] = ["upland", false, "forest", true, 0.0, 0.3, true][bad.size()]
			bad.append(s)
		var rejected := plan.build(value, f.routes, bad)
		bad.reverse()
		_check(rejected == plan.build(value, f.routes, bad), "stable omission reasons")
		_check(rejected.records.is_empty() and rejected.omitted.size() == bad.size(), "site gates")
		_check(plan.build(value, {}, [{"at": Vector3.ZERO, "snowfall": true}]).records.is_empty(),
				"no mountains from weather")
		print("snow seed=", value, " walk=", f.routes.ascent.front().at, " -> ",
				f.routes.ascent.back().at, " return=", f.routes.bypass.front().at)


func _walk_route(f: Fixture) -> void:
	# Follow the pass back to the bypass junction and descend without a carrier.
	var route: Array = f.routes.ascent.duplicate()
	var junction := route.find(f.routes.bypass.back())
	_check(junction >= 0, "pass connects to return path")
	var back := route.slice(junction, -1)
	back.reverse()
	var bypass: Array = f.routes.bypass.duplicate()
	bypass.reverse()
	route.append_array(back)
	route.append_array(bypass)
	var previous: Vector3 = route.front().at
	for site in route:
		var point: Vector3 = site.at
		var d := point - previous
		_check(d.length() <= 1.15 and absf(d.y) <= 0.5 and f.query(point, null).supported,
				"walkable ledge %s" % point)
		_check(is_equal_approx(point.y, f.height(Vector2(point.x, point.z))), "terrain contact")
		previous = point
	_check(is_equal_approx(previous.y, f.origin.y) and not _visitor.has_meta(&"snow_mount"), "walk home")


func _trees() -> void:
	var cache := {}
	var roster := Region.Survey.new().roster
	for id in roster.trees:
		var heights := []
		for v in 3:
			var tree := Region.Conifer.new(id, v, cache)
			var bounds: AABB = tree.get_child(0).mesh.get_aabb()
			_check(bounds.end.y <= roster.trees[id].height and not bounds.size.y in heights, "tree variants")
			heights.append(bounds.size.y)
			var model: Dictionary = cache[id + str(v)]
			_check(tree.get_child_count() == model.beams.size() + 2, "wood only")
			for i in model.beams.size():
				var beam: Dictionary = model.beams[i]
				var shape: CollisionShape3D = tree.get_child(i + 2)
				var end: Vector3 = shape.position + shape.basis.y * (shape.shape.height * 0.5 - shape.shape.radius)
				_check(end.distance_to(beam.b) < 0.001, "capsule axis")
				var nearest := Geometry3D.get_closest_point_to_segment(tree.shelter + Vector3.UP * 0.42,
						beam.a, beam.b)
				_check(nearest.distance_to(tree.shelter + Vector3.UP * 0.42) > beam.r + 0.33, "refuge")
			tree.free()
	_check(not _region.trees.is_empty() and _region.trees.all(func(tree):
		return tree.collision_layer == PhysicsLayers.SOLID_WORLD), "mounted conifers block player and camera")
	for tree in _region.trees:
		if tree.species == "spruce":
			_check(tree.strike() and not tree.strike(), "shed once")
			tree.advance(0.6)
			_check(not tree.coating.visible, "lost snow")
			_region.snowfall()
			_check(tree.loaded and tree.coating.visible, "replenished")
			return
	_check(false, "missing spruce")


func _step(count: int) -> void:
	for i in count:
		_region.advance(DT)


func _until(actor: Actor, state: String, limit := 360) -> bool:
	for i in limit:
		if actor.action == state:
			return true
		_step(1)
	_check(false, "%s: expected %s, got %s" % [actor.species, state, actor.action])
	return false


func _roll(ball: Actor, start: Vector3) -> float:
	ball.interrupt()
	ball.position = start
	_check(ball.start_roll(), "push")
	_until(ball, "idle", 600)
	return ball.radius


func _ball() -> void:
	var ball: Actor = _region.actors.snowball_spirit
	var start := ball.position
	var fresh := _roll(ball, start)
	var depleted := _roll(ball, start)
	_region.snowfall()
	ball.position = start
	_rock = true
	_check(not ball.start_roll(), "no rock start")
	_rock = false
	ball.position = start
	_check(ball.start_roll(), "enter rock")
	_rock = true
	_until(ball, "idle", 600)
	_check(fresh == Actor.LIMIT and depleted == Actor.BASE and ball.radius == Actor.BASE
			and _region.trail.is_empty(), "matched fresh/depleted/rock")
	print("snow radius fresh/depleted/rock=", [fresh, depleted, ball.radius])
	_rock = false
	ball.position = start
	_visitor.position = start
	_check(ball.start_roll() and ball.mount(_visitor) and not ball.mount(_visitor), "mount once")
	_until(ball, "collect")
	_step(140)
	_check(ball.radius > Actor.BASE and _visitor.position.z > start.z + 4, "carried downhill")
	_heat = true
	var size_before := ball.radius
	_step(4)
	_check(ball.radius < size_before, "heat shrinks")
	_until(ball, "break")
	_check(_releases == 1 and not _visitor.has_meta(&"snow_mount") and
			_visitor.position.distance_to(ball.position) > ball.radius + 0.4 and
			_query(_visitor.position, ball).supported, "safe breakup")
	_heat = false
	_until(ball, "idle")
	_check(ball.radius == Actor.BASE, "regroup")


func _fox() -> void:
	var fox: Actor = _region.actors.arctic_fox
	_visitor.position = fox.position + Vector3.RIGHT * 1.4
	_check(not fox.hear(_visitor, false, true) and fox.hear(_visitor, true, true), "hidden cue")
	_until(fox, "leap")
	_rock = true
	_step(1)
	_check(fox.action != "dive" and not _hits.has(fox.species), "rock interrupts")
	_rock = false
	_until(fox, "idle")
	_check(fox.hear(_visitor, true, true), "listen again")
	_visitor.position.x += 0.15
	fox.hear(_visitor, true, true)
	_until(fox, "idle")
	_check(_hits.get(fox.species) == 1 and fox.position.is_equal_approx(_visitor.position), "last cue")


func _ibex() -> void:
	var goat: Actor = _region.actors.ibex
	var start := goat.position
	_visitor.position = start
	var ledge := start + Vector3.LEFT
	_check(goat.mount(_visitor) and goat.probe_ledge(ledge), "led rider")
	_blocked = ledge
	_step(80)
	_check(goat.action == "test" and goat.position == start and goat.rider == _visitor, "occupied")
	_blocked = Vector3.INF
	_until(goat, "idle")
	_check(goat.position == ledge and goat.rider == null, "landing")
	_visitor.position = ledge + Vector3.LEFT * 0.87
	goat.challenge(_visitor)
	_until(goat, "butt")
	goat.interrupt()
	_step(30)
	_check(not _hits.has(goat.species), "cancel butt")
	goat.challenge(_visitor)
	_until(goat, "idle")
	_check(_hits.get(goat.species) == 1, "one butt")


func _pack() -> void:
	var wolf := _region.pack[0]
	var other := _region.pack[1]
	_check(wolf.model.gait != other.model.gait and wolf.model.parts.head.mesh == other.model.parts.head.mesh,
			"private rig shared mesh")
	_visitor.position = wolf.position + Vector3.RIGHT * 2
	for member in _region.pack:
		member.track(_visitor)
	_until(wolf, "pounce")
	_flame = true
	_step(1)
	_check(wolf.action == "retreat" and other.action == "retreat" and wolf.target == null, "pack fire")
	_flame = false
	_step(100)
	_check(not _hits.has(wolf.species), "no stale strike")
	_visitor.position = wolf.position + Vector3.RIGHT * 2
	wolf.track(_visitor)
	_until(wolf, "idle")
	_check(_hits.get(wolf.species) == 1, "one pounce")


func _unload() -> void:
	var ball: Actor = _region.actors.snowball_spirit
	ball.position = _field.routes.chute.front().at
	_visitor.position = ball.position
	_check(ball.start_roll() and ball.mount(_visitor), "unload mounted")
	var goat: Actor = _region.actors.ibex
	goat.position = ball.position
	_check(not goat.mount(_visitor), "deny second carrier")
	var previous := _hits.duplicate()
	_region.pack.front().track(_visitor)
	_region.clear()
	_check(not _visitor.has_meta(&"snow_mount") and _region.get_child_count() == 0, "cleanup")
	_region.populate(2485, _field.routes, _field.samples, _field.height, _query, true)
	_step(90)
	_check(_hits == previous and _region.actors.snowball_spirit.action == "idle", "no replay")
