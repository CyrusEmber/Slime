extends RefCounted

const Banks := preload("res://scripts/biomes/wetland/banks.gd")
const BIOME := preload("res://data/biomes/wetland/biome.tres")
const SPECIES := ["frog", "mallard", "beaver", "mud_creature"]
var roster: Dictionary = BIOME.roster(true)


func build(plan: RefCounted, excluded := Callable()) -> Dictionary:
	return rank(plan.valley.terrain_seed, Banks.new().collect(plan, excluded))


func rank(terrain_seed: int, samples: Array, occupied := []) -> Dictionary:
	var entries := []
	for site: Dictionary in samples:
		var bank: Vector2 = site.bank
		var key := "%d/%.4f/%.4f" % [terrain_seed, bank.x, bank.y]
		var rng := RandomNumberGenerator.new()
		rng.seed = ("wetland/" + key).hash()
		var tree := "weeping_willow" if site.bend > 0.055 else "alder"
		if site.firm > 0.75 and site.bend < 0.15:
			tree = "dawn_redwood"
		var animal: String = SPECIES[rng.randi_range(0, SPECIES.size() - 1)]
		var priority := float(site.bend) - absf(site.mud - 0.13) - absf(site.depth - 0.55)
		var reason: String = site.get("exclusion", "")
		if site.source not in ["main", "tributary"]:
			reason = site.source
		var wood := _entry(key, tree, site.tree, site.tree_y, site, priority, rng)
		wood.reason = reason if reason else site.tree_reason
		if tree == "weeping_willow" and not wood.reason:
			wood.reason = site.get("bough_reason", "")
		var home := _entry(key, animal, bank, site.ground, site, priority, rng)
		home.reason = reason if reason else site.home_reason
		if not home.reason and (site.depth < 0.28 or site.ground <= site.water):
			home.reason = "disconnected"
		for entry: Dictionary in [wood, home]:
			if not entry.reason and site.headroom < entry.clearance:
				entry.reason = "headroom"
			entries.append(entry)

	entries.sort_custom(_before)
	var result := {"trees": [], "homes": [], "omitted": [], "cover": []}
	var seen := {}
	var ranges := []
	for entry: Dictionary in entries:
		if seen.has(entry.id):
			continue
		seen[entry.id] = true
		var site: Dictionary = entry.site
		entry.erase("site")
		var tree: bool = entry.layer == "wood"
		var points := PackedVector2Array([site.tree]) if tree else PackedVector2Array(site.route)
		if entry.species == "weeping_willow":
			var outward: Vector2 = (site.tree - site.bank).normalized()
			points.append(site.tree - outward * 4.05)
		if not tree and not entry.reason and _overlap(ranges, points, 5.0):
			entry.reason = "range"
		if not entry.reason and _overlap(occupied, points, entry.radius):
			entry.reason = "occupied"
		if entry.reason:
			result.omitted.append(entry)
			continue
		occupied.append([points, entry.radius])
		if tree:
			result.trees.append(entry)
			continue
		ranges.append([points, 5.0])
		entry.route = points
		entry.water = site.water
		entry.pile_reason = site.pile_reason
		result.homes.append(entry)
		if not site.patch_reason and not _overlap(occupied, [site.patch], 0.48):
			var kind: String = roster.cover[result.cover.size() % roster.cover.size()]
			if kind in ["log", "lilies"] and site.patch_y >= site.water:
				kind = "cattails"
			var y := float(site.water) if kind == "lilies" else float(site.patch_y)
			result.cover.append({"kind": kind, "at": Vector3(site.patch.x, y, site.patch.y)})
			occupied.append([[site.patch], 0.48])
	BIOME.assign_definitions(result.trees + result.homes, BIOME.placement_options())
	return result


func _entry(key: String, species: String, at: Vector2, y: float, site: Dictionary,
		priority: float, rng: RandomNumberGenerator) -> Dictionary:
	var tree: bool = roster.trees.has(species)
	var recipe: Dictionary = roster.trees.get(species, roster.animals.get(species, roster.monsters.get(species)))
	var direction: Vector2 = site.route[2] - site.bank
	var basis := Basis(Vector3.UP, atan2(direction.x, direction.y))
	return {
		"biome": "wetland", "species": species, "pivot": recipe.pivot,
		"source": "res://assets/models/biomes/wetland/" + ("trees.gd" if tree else "creatures.gd"),
		"actions": recipe.get("actions", []), "id": "wetland/" + key + "/" + species,
		"transform": Transform3D(basis, Vector3(at.x, y, at.y)),
		"variant": recipe.variants[rng.randi_range(0, recipe.variants.size() - 1)] if tree else "adult",
		"layer": "wood" if tree else "amphibious", "radius": recipe.radius,
		"clearance": recipe.clearance, "priority": priority, "site": site, "reason": "",
	}


static func _before(a: Dictionary, b: Dictionary) -> bool:
	if a.layer != b.layer:
		return a.layer == "wood"
	if a.priority != b.priority:
		return a.priority > b.priority
	return a.id < b.id


static func _overlap(occupied: Array, points, radius: float) -> bool:
	for other in occupied:
		var path = other[0]
		for i in maxi(1, points.size() - 1):
			var a: Vector2 = points[i]
			var b: Vector2 = points[mini(i + 1, points.size() - 1)]
			for j in maxi(1, path.size() - 1):
				var c: Vector2 = path[j]
				var d: Vector2 = path[mini(j + 1, path.size() - 1)]
				if Geometry2D.segment_intersects_segment(a, b, c, d) != null:
					return true
				var distance := minf(_distance(a, c, d), _distance(b, c, d))
				distance = minf(distance, minf(_distance(c, a, b), _distance(d, a, b)))
				if distance < radius + other[1]:
					return true
	return false


static func _distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	if a == b:
		return p.distance_to(a)
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
