extends RefCounted

## Read the final vegetation and wildlife survey. Never draw from either producer's RNG.
const Wildlife := preload("res://scripts/pcg/wildlife_plan.gd")
const Ecology := preload("res://scripts/pcg/mainland/ecology.gd")
const Field := Wildlife.Field
const Plan := Wildlife.Plan
const BIOME := preload("res://data/biomes/meadow/biome.tres")
const STEP := 12
const SITES := 8
var _cap: Dictionary = BIOME.member(&"bounce_mushroom").traits

var roster: Dictionary = BIOME.roster(true)
var definitions := BIOME
var sites: Array[Dictionary] = []
var omitted := {}
var _world: Plan
var _wild: Wildlife
var _start: Vector2
var _mill := Vector2.INF
var _cover := {}


func build(world: Plan, wildlife: Wildlife, cells: Dictionary, reverse := false) -> void:
	_world = world
	_wild = wildlife
	_start = wildlife._anchor(world, "landing")
	_mill = wildlife._anchor(world, "mill")
	_cover.clear()
	sites.clear()
	omitted.clear()
	for key in cells:
		var cover: Node = cells[key].get_node_or_null("Cover")
		if cover:
			_cover[key] = cover
	var rows := range(STEP, Field.WIDTH - STEP, STEP)
	if reverse:
		rows.reverse()
	var candidates: Array[Dictionary] = []
	for z in rows:
		for x in rows:
			var key := Vector2i(x, z)
			var rng := world.stream("biome/meadow", key)
			var at := Field.ORIGIN + Vector2(key) + Vector2(rng.randf(), rng.randf()) * 5.0
			var id := "meadow_%d_%d_%d" % [world.terrain_seed, x, z]
			var reason := reject(at)
			if not reason.is_empty():
				omitted[id] = reason
				continue
			var open: float = _cap.radius
			for radius in [3.0, 4.0, 5.0]:
				if not _ring(at, radius):
					break
				open = radius
			var edge := INF
			for cover: Node in _adjacent(at):
				for shrub: Vector3 in cover.get_meta("shrub_roots"):
					edge = minf(edge, at.distance_squared_to(Vector2(shrub.x, shrub.y)))
			var hollow := 0.0
			for dir in Ecology.DIRECTIONS:
				hollow += world.field.height(at + dir * 4.0) - world.field.height(at)
			candidates.append({"id": id, "at": at, "open": open, "edge": edge,
					"hollow": hollow, "key": key})
	candidates.sort_custom(_better)
	for item in candidates:
		if sites.size() >= SITES:
			omitted[item.id] = "capacity"
		elif sites.any(func(other): return other.at.distance_to(item.at) < 44.0):
			omitted[item.id] = "occupied"
		else:
			sites.append(_layout(item))
	var options := definitions.placement_options()
	if not options.is_empty():
		for site in sites:
			BIOME.assign_definitions(site.trees + site.homes.values() + [site.cap], options)


static func _better(a: Dictionary, b: Dictionary) -> bool:
	for key in ["open", "edge", "hollow"]:
		if a[key] != b[key]:
			return a[key] < b[key] if key == "edge" else a[key] > b[key]
	return a.id < b.id


func _adjacent(at: Vector2) -> Array:
	var result := []
	var key := Plan.cell_at(at)
	for z in range(-1, 2):
		for x in range(-1, 2):
			var cell := key + Vector2i(x, z)
			if _cover.has(cell):
				result.append(_cover[cell])
	return result


func _dry(at: Vector2) -> bool:
	var field := _world.field
	if field.habitat(at) != Field.Habitat.MEADOW or field.grade(at) > 0.13:
		return false
	var mix := Ecology.new(field, at, field.height(at) - field.water_level,
			field.vegetation[Field.nearest(at)])
	return maxf(maxf(mix.wet, mix.coast), maxf(mix.hill, mix.woods)) < 0.5


func reject(at: Vector2) -> String:
	if at.distance_to(_start) < 12.0 + _cap.radius:
		return "arrival"
	if not Field.RECT.grow(-10).has_point(at) or not _dry(at):
		return "habitat"
	if not is_finite(_wild.ground(at, 1.0)) or not _ring(at, 1.1) or not _ring(at, _cap.radius):
		return "landing"
	for group in _wild.groups:
		if group.at.distance_to(at) < 13.0:
			return "home"
	for cover: Node in _adjacent(at):
		for bounds: Rect2 in cover.get_meta("crowns"):
			if bounds.grow(_cap.radius).has_point(at):
				return "overhead"
	return ""


func _ring(at: Vector2, radius: float) -> bool:
	for i in 16:
		var p := at + Vector2.from_angle(i * TAU / 16.0) * radius
		if not is_finite(_wild.ground(p, 0.72)) or absf(_world.field.height(p) - _world.field.height(at)) > 0.12 * radius:
			return false
	return true


func _record(id: String, species: String, at: Vector2, yaw: float, radius: float,
		height: float, variant: String) -> Dictionary:
	var position := Vector3(at.x, _world.field.height(at), at.y)
	return {"biome": "meadow", "id": id, "species": species, "variant": variant,
			"transform": Transform3D(Basis(Vector3.UP, yaw), position), "layer": "ground",
			"radius": radius, "clearance": height, "priority": 1 if roster.trees.has(species) else 0}


func _layout(site: Dictionary) -> Dictionary:
	var rng := _world.stream("meadow/layout", site.key)
	var trees: Array[Dictionary] = []
	var center: Vector2 = site.at
	var view := center.direction_to(_mill) if _mill.is_finite() else Vector2.RIGHT
	for species: String in roster.trees:
		var key: String = site.id + "_" + species
		var tree: Dictionary = BIOME.member(species).traits
		var radius: float = tree.radius
		var best := Vector2.INF
		var score := -INF
		for i in 32:
			var p := center + view.rotated(i * TAU / 32) * rng.randf_range(6.8, 9.5)
			if not _tree_clear(p, radius, trees) or view.dot(center.direction_to(p)) > 0.78:
				continue
			var merit := _world.field.grade(p) if species == "white_oak" else -_world.field.vegetation[Field.nearest(p)]
			if merit > score:
				score = merit
				best = p
		if best.is_finite():
			var variant: String = roster.trees[species][rng.randi_range(0, roster.trees[species].size() - 1)]
			trees.append(_record(key, species, best, rng.randf() * TAU, radius, tree.clearance, variant))
		else:
			omitted[key] = "tree_clearance"
	site.trees = trees
	site.cap = _record(site.id + "_cap", "bounce_mushroom", center, 0, _cap.radius, _cap.clearance,
			roster.monsters.bounce_mushroom[0])
	site.homes = {}
	# Check the entire chase and family paths against the final supporting wood.
	for pair in [["rabbit", "red_fox"], ["adult", "fawn"]]:
		var found := false
		for i in 16:
			var side := view.rotated(i * TAU / 16.0)
			var mid := center + side * 3.7
			var line := side.orthogonal() * 1.95
			if not _lane(mid, line, trees, site.homes):
				continue
			for index in 2:
				var actor: String = pair[index]
				var species := "sika_deer" if actor in ["adult", "fawn"] else actor
				site.homes[actor] = _record(site.id + "_" + actor, species,
						mid + line * (1 - 2 * index), 0, 0.8, 2.5, actor)
			found = true
			break
		if not found:
			omitted[site.id + "_" + pair[0]] = "lane"
	return site


func _tree_clear(p: Vector2, radius: float, trees: Array[Dictionary]) -> bool:
	if not _dry(p) or p.distance_to(_start) < 12.0 + radius or not is_finite(_wild.ground(p, 1.0)):
		return false
	if _wild._plan.masked_by_sites(p, "grove") or not _ring(p, 1.0):
		return false
	for group in _wild.groups:
		if p.distance_to(group.at) < Wildlife.RANGE + 2.5:
			return false
	for tree in trees:
		if p.distance_to(_xz(tree)) < radius + tree.radius:
			return false
	for cover: Node in _adjacent(p):
		for bounds: Rect2 in cover.get_meta("crowns"):
			if bounds.grow(radius).has_point(p):
				return false
	return true


func _lane(mid: Vector2, line: Vector2, trees: Array[Dictionary], homes: Dictionary) -> bool:
	for i in range(-4, 5):
		var p := mid + line * (i / 4.0)
		if not is_finite(_wild.ground(p, 0.85)) or not _dry(p) or p.distance_to(_start) < 13.0:
			return false
		for tree in trees:
			if p.distance_to(_xz(tree)) < 2.1:
				return false
		for home in homes.values():
			if p.distance_to(_xz(home)) < 3.0:
				return false
	return true


static func _xz(record: Dictionary) -> Vector2:
	var at: Vector3 = record.transform.origin
	return Vector2(at.x, at.z)
