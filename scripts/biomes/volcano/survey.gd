extends RefCounted

const BIOME := preload("res://data/biomes/volcano/biome.tres")
const DIRECTIONS := [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]
const LIMIT := 0.21
const BUFFER := 0.32
var roster: Dictionary = BIOME.roster(true)


func survey(world: Dictionary) -> Dictionary:
	var result := {"sites": [], "omissions": {}, "route": [], "return_route": []}
	if world.get("profile") != "volcano" or not world.has_all(["terrain_seed", "entry", "view", "cells"]):
		result.omissions.region = "no_volcanic_profile"
		return result
	var cells: Dictionary = world.cells
	var features := {}
	for c: Dictionary in cells.values():
		if c.owner != "volcano":
			continue
		if c.surface == "lava" and c.zone == "crater" and c.heat:
			features.crater = true
		elif c.surface == "fissure":
			features.fissure = true
		elif c.surface == "basalt" and c.zone in ["rim", "shelf"]:
			features[c.zone] = true
	if not features.has_all(["rim", "shelf", "crater", "fissure"]):
		result.omissions.region = "incomplete_envelope"
		return result
	var route := _path(cells, world.entry, world.view)
	if route.is_empty():
		result.omissions.region = "no_safe_return"
		return result
	result.route = route
	result.return_route = route.duplicate()
	result.return_route.reverse()
	var escapes := {}
	for key: Vector2i in cells:
		if cells[key].zone == "shelf" and _walkable(cells[key]):
			var end := _refuge(cells, key)
			if end.is_finite():
				escapes[key] = end
	for group in ["trees", "animals", "monsters"]:
		for id: String in roster[group]:
			_place(result, cells, world.terrain_seed, id, roster[group][id], escapes)
	BIOME.assign_definitions(result.sites, BIOME.placement_options())
	return result


func _reject(c: Dictionary) -> String:
	if c.is_empty() or c.owner != "volcano":
		return "foreign"
	if c.protected:
		return "protected"
	if c.water != "none" or c.position.y < c.water_level + BUFFER:
		return "water"
	if c.jet or c.heat or c.surface not in ["basalt", "crust"]:
		return "hazard"
	if c.slope > LIMIT:
		return "slope"
	return ""


func _walkable(c: Dictionary) -> bool:
	return _reject(c).is_empty() and c.clearance >= 1.2 and c.free_radius >= 0.65


## Symmetric step limits make every edge traversable in both directions.
func _path(cells: Dictionary, start: Vector2i, goal: Vector2i) -> Array:
	if not _walkable(cells.get(start, {})) or start == goal:
		return []
	if cells[start].zone != "rim" or not _walkable(cells.get(goal, {})):
		return []
	var overlooks := false
	for key: Vector2i in cells:
		if key.distance_to(goal) <= 4.0 and cells[key].zone == "crater" \
				and cells[key].owner == "volcano" and cells[key].heat and cells[key].surface == "lava":
			overlooks = true
			break
	if not overlooks:
		return []
	var parent := {start: start}
	var queue := [start]
	var cursor := 0
	while cursor < queue.size():
		var key: Vector2i = queue[cursor]
		cursor += 1
		if key == goal:
			var path := []
			while key != start:
				path.push_front(cells[key].position)
				key = parent[key]
			path.push_front(cells[start].position)
			return path
		for direction: Vector2i in DIRECTIONS:
			var near := key + direction
			if parent.has(near) or not _walkable(cells.get(near, {})):
				continue
			if absf(cells[near].position.y - cells[key].position.y) <= LIMIT:
				parent[near] = key
				queue.append(near)
	return []


func _place(out: Dictionary, cells: Dictionary, terrain_seed: int, id: String,
		rule: Dictionary, escapes: Dictionary) -> void:
	var ranked := []
	for key: Vector2i in cells:
		var c: Dictionary = cells[key]
		if c.zone != rule.zone:
			continue
		var home := "volcano/%s/%d/%d" % [id, key.x, key.y]
		var reason := _reject(c)
		if reason.is_empty():
			reason = _clearance(cells, key, rule, out.route)
		if reason.is_empty() and rule.has("variants"):
			for start in escapes:
				var nearest := Geometry3D.get_closest_point_to_segment(
						c.position, cells[start].position, escapes[start])
				if nearest.distance_to(c.position) < rule.radius + roster.animals.rock_lizard.radius:
					reason = "fissure_access"
					break
		if not reason.is_empty():
			out.omissions[home] = reason
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = ("%d/%s" % [terrain_seed, home]).hash()
		var priority := rng.randf()
		var distance := INF
		for step: Vector3 in out.route:
			distance = minf(distance, step.distance_to(c.position))
		priority -= distance * 0.32
		var facing := rng.randf_range(-PI, PI)
		var point: Vector3 = c.position
		var target := point
		if id == "rock_lizard":
			target = escapes.get(key, Vector3.INF)
			if not target.is_finite():
				out.omissions[home] = "no_warm_escape"
				continue
		elif id == "spark_spirit":
			target = _source(cells, key)
			if not target.is_finite():
				out.omissions[home] = "no_heat"
				continue
			point.y += 1.45
		elif id == "cave_bat":
			point.y = c.ceiling
		var variant := rng.randi_range(0, 2) if rule.has("variants") else 0
		ranked.append({"biome": "volcano", "species": id, "key": home, "cell": key,
			"transform": Transform3D(Basis(Vector3.UP, facing), point),
			"layer": rule.layer, "radius": rule.radius, "clearance": rule.height,
			"variant": variant, "priority": priority, "target": target,
			"ground": c.position, "reason": ""})
	ranked.sort_custom(func(a, b):
		return a.priority > b.priority if a.priority != b.priority else a.key < b.key)
	var count := 0
	var quota := 3 if rule.has("variants") else 2 if id == "spark_spirit" else 1
	for site: Dictionary in ranked:
		if count >= quota:
			out.omissions[site.key] = "quota"
		elif out.sites.any(func(s): return _overlap(s, site)):
			out.omissions[site.key] = "occupied"
		else:
			out.sites.append(site)
			count += 1
	if count == 0:
		out.omissions[id] = "no_eligible_site"


func _overlap(a: Dictionary, b: Dictionary) -> bool:
	for pair in [[a, b], [b, a]]:
		if pair[0].species == "rock_lizard":
			var closest := Geometry3D.get_closest_point_to_segment(
					pair[1].ground, pair[0].ground, pair[0].target)
			if closest.distance_to(pair[1].ground) < a.radius + b.radius:
				return true
	return a.cell.distance_to(b.cell) < a.radius + b.radius


func _clearance(cells: Dictionary, key: Vector2i, rule: Dictionary, route: Array) -> String:
	var c: Dictionary = cells[key]
	if c.clearance < rule.height or c.free_radius < rule.radius:
		return "clearance"
	if rule.layer == "ceiling" and (not c.sheltered or not is_finite(c.ceiling)
			or c.ceiling - c.position.y < rule.height or not c.passage):
		return "no_roost"
	for point: Vector3 in route:
		if Vector2(key).distance_to(Vector2(point.x, point.z)) < rule.radius + 0.65:
			return "route"
	var reach := ceili(rule.radius)
	for x in range(-reach, reach + 1):
		for z in range(-reach, reach + 1):
			var step := Vector2i(x, z)
			if step.length() > rule.radius + 0.49:
				continue
			var other: Dictionary = cells.get(key + step, {})
			if other.is_empty() or other.owner != "volcano" or other.protected or other.jet \
					or other.water != "none" or other.clearance < rule.height:
				return "edge"
			if rule.layer != "air" and (other.heat or other.surface == "lava"):
				return "heat"
	return ""


func _refuge(cells: Dictionary, key: Vector2i) -> Vector3:
	for d: Vector2i in DIRECTIONS:
		var mid: Dictionary = cells.get(key + d, {})
		var end: Dictionary = cells.get(key + 2 * d, {})
		if _walkable(mid) and mid.zone == "shelf" and end.get("surface") == "fissure" \
				and end.owner == "volcano" and not end.heat and not end.jet and not end.protected \
				and end.water == "none" and end.clearance >= 0.4 \
				and absf(mid.position.y - cells[key].position.y) <= LIMIT \
				and absf(mid.position.y - end.position.y) <= LIMIT:
			return end.position
	return Vector3.INF


func _source(cells: Dictionary, key: Vector2i) -> Vector3:
	for d: Vector2i in DIRECTIONS:
		var near: Dictionary = cells.get(key + d, {})
		if near.get("owner") == "volcano" and near.heat and near.surface == "lava":
			return near.position
	return Vector3.INF
