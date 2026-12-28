extends "res://tests/batch_case.gd"

const Survey := preload("res://scripts/biomes/volcano/survey.gd")
const Profile := preload("res://scripts/biomes/volcano/profile_fixture.gd")
const Region := preload("res://scripts/biomes/volcano/region.gd")
const Actor := Region.Actor
const Grass := Region.FuelContact
const Valley := preload("res://scripts/pcg/valley_plan.gd")
const DT := 1.0 / 60.0

var _passed := true
var _planner := Survey.new()
var _region := Region.new()
var _events := []
var _drops := []


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error("Volcano: " + label)
		_passed = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_models()
	for value in [2485, 76]:
		_survey(value)
	_rejections()
	var world := Profile.generate(2485)
	var vegetation := Grass.new()
	var stage := Node3D.new()
	root.add_child(stage)
	stage.add_child(vegetation)
	stage.add_child(_region)
	_region.generate(world, true, vegetation)
	_region.contact.connect(func(home, action, target, point): _events.append([home, action, target, point]))
	_region.drop.connect(func(home, item, point): _drops.append([home, item, point]))
	_trees()
	_lizard()
	_scorpion()
	_bat(world)
	_sparks(vegetation)
	_cleanup()
	stage.free()
	print("PASS_biome_volcano=", _passed)
	_case_done(0 if _passed else 1)


func _models() -> void:
	var roster := _planner.roster
	_check(roster.trees.size() == 3 and roster.animals.size() == 3
			and roster.monsters.keys() == ["spark_spirit"], "3 trees / 3 animals / 1 monster")
	var builder := Region.Builder.new()
	for id in roster.trees:
		var sizes := []
		var counts := []
		for v in 3:
			var tree := builder.instantiate(id, v)
			var bounds := AABB()
			var triangles := 0
			var supports := 0
			var radius := 0.0
			for part in tree.get_children():
				if part is MeshInstance3D:
					bounds = bounds.merge(part.transform * part.get_aabb())
					triangles += part.mesh.get_faces().size() / 3
					for vtx: Vector3 in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
						var p: Vector3 = part.transform * vtx
						radius = maxf(radius, Vector2(p.x, p.z).length())
				if part is CollisionShape3D:
					supports += 1
					_check(part.shape is ConvexPolygonShape3D and part.shape.points.size() == 16, "wood hull")
			_check(supports >= 10 and bounds.position.y < 0 and bounds.end.y <= roster.trees[id].height,
					"support and height %s/%d" % [id, v])
			_check(radius <= roster.trees[id].radius, "crown %s/%d radius %.3f" % [id, v, radius])
			_check(not sizes.has(bounds.size) and triangles > 0 and triangles <= 5500, "distinct draft mesh")
			sizes.append(bounds.size)
			counts.append(triangles)
			tree.free()
		print(id, " triangles ", counts)
	for id in roster.animals.keys() + roster.monsters.keys():
		var a := builder.instantiate(id)
		var b := builder.instantiate(id)
		a.get_child(0).rotation.x = 0.34
		_check(a.get_child(0).mesh == b.get_child(0).mesh and b.get_child(0).rotation.x == 0,
				"independent pose " + id)
		a.free()
		b.free()


func _survey(value: int) -> void:
	var valley := Valley.new(value)
	valley.prepare(0.0)
	var ordinary := valley.settings()
	ordinary.field = valley.field
	var plain := _planner.survey(ordinary)
	_check(plain.sites.is_empty() and plain.omissions.region == "no_volcanic_profile", "temperate hills")
	var world := Profile.generate(value)
	var original := world.duplicate(true)
	_region.generate(world, false)
	var preview := _region.plan
	_region.advance(1.0, {})
	_check(_region.actors.values().all(func(a): return a.elapsed == 0), "frozen preview")
	var reversed: Array = world.cells.keys()
	reversed.reverse()
	var other := world.duplicate()
	other.cells = {}
	for key in reversed:
		other.cells[key] = world.cells[key]
	_region.generate(other, true)
	_check(preview == _region.plan and original == world, "worker order, read-only samples")
	var names := {}
	var homes := {}
	for site in preview.sites:
		names[site.species] = true
		_check(not homes.has(site.cell) and world.cells[site.cell].owner == "volcano", "unique home")
		homes[site.cell] = true
		for point in preview.route:
			_check(Vector2(site.cell).distance_to(Vector2(point.x, point.z)) >= 0.65 + site.radius,
					"route clearance")
	_check(names.size() == 7 and _region.actors.size() == 5, "positive roster %d" % value)
	_check(preview.route.size() >= 2 and preview.route.front() == world.cells[world.entry].position
			and preview.route.back() == world.cells[world.view].position, "viewpoint")
	var previous: Vector3 = world.cells[world.entry].position
	for point: Vector3 in preview.route + preview.return_route:
		var cell: Dictionary = world.cells[Vector2i(point.x, point.z)]
		_check(point.distance_to(previous) <= 1.03 and not cell.heat and not cell.jet
				and cell.surface in ["basalt", "crust"], "walkable round trip")
		previous = point
	_check(previous == world.cells[world.entry].position, "return to rim")
	print("VOLCANO ", value, " ", homes.keys(), " round trip ", preview.route.size() - 1, "m each way")
	_region.unload()


func _rejections() -> void:
	var world := Profile.generate(76)
	var false_view := world.duplicate()
	false_view.view = world.entry + Vector2i.UP
	_check(_planner.survey(false_view).sites.is_empty(), "ordinary rim is not a crater viewpoint")
	for c in world.cells.values():
		if c.zone == "cave":
			c.ceiling = INF
	var sky := _planner.survey(world)
	_check(sky.omissions.has("cave_bat") and not sky.sites.is_empty(), "open sky")
	for key in world.cells:
		if key.y == world.entry.y - 4:
			world.cells[key].surface = "lava"
	_check(_planner.survey(world).omissions.region == "no_safe_return", "lava barrier")
	world = Profile.generate(76)
	var samples := _planner.survey(world)
	for i in 3:
		var site: Dictionary = samples.sites[i]
		var c: Dictionary = world.cells[site.cell]
		match i:
			0: c.water = "river"
			1: c.protected = true
			2: c.owner = "snow"
		_check(_planner.survey(world).omissions.get(site.key) == ["water", "protected", "foreign"][i],
				"boundary reason")
	world.cells[world.view].jet = true
	_check(_planner.survey(world).sites.is_empty(), "gas jet at view")


func _trees() -> void:
	var hot_branch := ""
	for key: String in _region.trees:
		if key.contains("dragon_tree"):
			_check(not _region.harvest(key, false), "immature fork")
		if _region.trees[key].has_node("Seam") and hot_branch.is_empty():
			hot_branch = key
			continue
		_check(_region.harvest(key) and not _region.harvest(key), "one resource per tree")
	_check(_events.is_empty(), "cold branches cannot ignite")
	_check(_region.harvest(hot_branch, true, true) and not _region.harvest(hot_branch, true, true)
			and _events.size() == 1 and _events[0][1] == "heat", "one hot fracture")
	_events.clear()
	_check(_drops.size() == _region.trees.size(), "one drop per tree")
	for item in ["wood", "charcoal", "resin"]:
		_check(_drops.any(func(d): return d[1] == item), item)


func _find(id: String) -> Actor:
	for a: Actor in _region.actors.values():
		if a.site.species == id:
			return a
	_check(false, "missing " + id)
	return null


func _ticks(a: Actor, n: int, frame := {}) -> Array:
	var seen := []
	for i in n:
		a.advance(DT, frame)
		if not seen.has(a.action):
			seen.append(a.action)
	return seen


func _lizard() -> void:
	var a := _find("rock_lizard")
	_check("taste" in _ticks(a, 90) and a.phase == 0, "stationary taste")
	var water := {"form":"water", "position":a.position}
	var motion := _ticks(a, 70, water)
	_check(motion == ["scurry","scale","slip"] and a.position.y < a.site.target.y and a.phase > 0,
			"retreat along warm rock")
	_ticks(a, 190)
	_ticks(a, 12, water)
	a.interrupt()
	_ticks(a, 65)
	_check(a.action == "bask" and a.position == a.site.ground, "interrupted escape")


func _scorpion() -> void:
	var a := _find("black_scorpion")
	var visitor := {"id":"player", "position":a.position + Vector3.RIGHT * 0.42}
	var locked: Vector3 = visitor.position
	_check(_ticks(a, 31, visitor) == ["threaten","clamp"] and _region.holds.size() == 1, "warning then hold")
	_check(not _region.hold(_find("cave_bat").site.key, "player"), "competing attachment")
	visitor.position += Vector3.UP * 1.2
	visitor.grounded = false
	_ticks(a, 2, visitor)
	_check(_region.holds.is_empty() and a.pending == locked, "jump releases and cannot retarget")
	_ticks(a, 26, visitor)
	_check(_events.is_empty() and a.action == "burrow", "jump misses")
	_ticks(a, 100)
	visitor.position = locked
	visitor.grounded = true
	_ticks(a, 31, visitor)
	a.interrupt()
	_ticks(a, 70, visitor)
	_check(_region.holds.is_empty() and _events.is_empty(), "interrupted clamp")
	_ticks(a, 50)
	_ticks(a, 96, visitor)
	_check(_events.size() == 1 and _events[0][1] == "sting" and _events[0][3] == locked, "single committed sting")


func _bat(world: Dictionary) -> void:
	var a := _find("cave_bat")
	var flame := {"position":a.position, "form":"fire"}
	var flight := _ticks(a, 135, flame)
	_check(flight == ["unfold","launch","circle"], "bat clears roost")
	world.cells[a.site.cell].sheltered = false
	_ticks(a, 95)
	_check(a.action == "circle", "lost support")
	world.cells[a.site.cell].sheltered = true
	_check(_ticks(a, 105) == ["skim","reattach","hang"] and a.position == a.site.transform.origin, "hooks before fold")
	_ticks(a, 25, {"position":a.position, "impact":true})
	a.interrupt()
	_ticks(a, 70)
	_check(a.action == "hang", "interrupted launch")


func _sparks(grass: Grass) -> void:
	var a := _find("spark_spirit")
	var point: Vector3 = a.site.ground + Vector3.BACK * 2.0
	point.y = _region.ground_height(point)
	var fuel := {"fuel":point}
	var trajectory := []
	for wet in [false, true]:
		var bed := Grass.new()
		grass.get_parent().add_child(bed)
		_region.vegetation = bed
		bed.add_plant(Transform3D(Basis.IDENTITY, point), {"height":0.28, "arch":0.15}, false)
		if wet:
			bed.wet(point, point, 0.25)
		# Start both approaches at the same point of the bob cycle.
		_check(a.action == "bob", "returned after dive")
		_ticks(a, 12)
		var samples := []
		for i in 64:
			a.advance(DT, fuel)
			samples.append(a.position)
		if wet:
			_check(samples == trajectory and bed.plants[point].state == Grass.State.WET, "same flight, wet ground")
		else:
			trajectory = samples
			_check(bed.plants[point].state == Grass.State.BURNING, "dry fuel burns")
		for i in 40:
			a.advance(DT, {})
			if a.action == "bob":
				break
		bed.free()
	_region.vegetation = grass
	grass.add_plant(Transform3D(Basis.IDENTITY, point), {"height":0.28,"arch":0.15}, false)
	_ticks(a, 12)
	_ticks(a, 56, fuel)
	_check(a.action == "dive" and _region.projectile(a.position + Vector3.LEFT, a.position + Vector3.RIGHT, 0.08),
			"water projectile intercepts dive")
	_ticks(a, 145, fuel)
	_check(a.action == "dark" and not a.pending.is_finite() and grass.plants[point].state == Grass.State.DRY,
			"cooled core stays dark away from heat")
	_check(not _region.projectile(a.position, a.position + Vector3.DOWN, 0.08), "dark core ignores duplicate")
	_ticks(a, 120, fuel)
	_check(a.action == "dark" and grass.plants[point].state == Grass.State.DRY, "no timer relight")
	a.position = a.site.target + Vector3.UP * 0.14
	_check("rekindle" in _ticks(a, 45) and a.action == "bob", "relight at lava")
	_ticks(a, 50)
	_check(a.action == "orbit", "orbit heat")
	_ticks(a, 56, fuel)
	_check(a.action == "dive" and _region.projectile(a.position, a.position + Vector3.LEFT, 0.08),
			"second interception after relight")
	_ticks(a, 120, fuel)
	_check(a.action == "dark" and grass.plants[point].state == Grass.State.DRY, "second fall away from heat")
	a.position = a.site.target + Vector3.UP * 0.14
	_ticks(a, 45)
	var fire := {"form":"fire", "id":"player", "position":a.position}
	_region.advance(DT, fire)
	for spirit: Actor in _region.actors.values():
		if spirit.site.species == "spark_spirit" and spirit.position.distance_to(fire.position) <= 5:
			_check(spirit.action == "gather" and spirit.pending == fire.position, "fire attraction")
	_ticks(a, 35, fire)
	a.interrupt()
	_ticks(a, 150, fire)
	_check(not a.pending.is_finite() and _events.size() == 3, "no replay after interruption")


func _cleanup() -> void:
	var a := _find("spark_spirit")
	_ticks(a, 80)
	_ticks(a, 35, {"fuel":a.site.ground})
	_check(a.action == "dive" and _region.hold(_find("black_scorpion").site.key, "visitor"), "pending before unload")
	var before := _events.size()
	_region.unload()
	_region.advance(1.0, {})
	_check(_region.holds.is_empty() and _region.actors.is_empty() and _events.size() == before
			and _region.get_child_count() == 0, "unload cancels contacts and releases riders")
