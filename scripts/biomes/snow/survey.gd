extends RefCounted

const BIOME := preload("res://data/biomes/snow/biome.tres")
const Wildlife := preload("res://scripts/pcg/wildlife_plan.gd")
const HABITATS := {
	"forest_edge": "spruce", "sheltered_bench": "fir", "rock_line": "dwarf_pine",
	"snow_bowl": "arctic_fox", "ledge": "ibex", "pack_range": "snow_wolf",
	"roll_start": "snowball_spirit",
}
var roster: Dictionary = BIOME.roster(true)


func _site_error(s: Dictionary) -> String:
	if s.get("profile") != "alpine" or not s.get("cold", false):
		return "not_alpine"
	if not s.get("persistent_snow", false) or not s.get("exposed", false):
		return "unstable_snow"
	if s.get("owner") != "snow" or s.get("volcanic", false):
		return "contested"
	if s.get("excluded", true) or s.get("occupied", false):
		return "reserved"
	if not s.at.is_finite() or s.water != "none" or s.at.y < s.water_level + Wildlife.BUFFER:
		return "wet"
	if s.surface not in ["snow", "ice", "rock"]:
		return "unsupported"
	return ""


func _connected(path: Array, rolling := false) -> bool:
	if path.size() < 3:
		return false
	for i in path.size():
		var s: Dictionary = path[i]
		if _site_error(s) != "" or s.radius < (1.4 if rolling else 0.7) or s.clearance < (3.2 if rolling else 1.3):
			return false
		if i == 0:
			continue
		var d: Vector3 = s.at - path[i - 1].at
		var travel := Vector2(d.x, d.z).length()
		if travel <= 0 or travel > 1.1 or absf(d.y) > 0.5 * travel or (rolling and d.y > 0.001):
			return false
	return true


func _walkable(routes: Dictionary) -> bool:
	var ascent: Array = routes.get("ascent", [])
	var bypass: Array = routes.get("bypass", [])
	if not _connected(ascent) or not _connected(bypass):
		return false
	if not bypass.any(func(s): return s.at == ascent.front().at):
		return false
	var low: float = ascent.front().at.y
	var high: float = ascent.back().at.y
	if high - low < 3 or bypass.back().at.y < high - 0.5:
		return false
	# Sharing the pass and the trailhead is fine. A second copy of the climb isn't a bypass.
	var ledges := 0
	for point in ascent:
		if point.at.y > low + 0.5 and point.at.y < high - 0.5:
			if bypass.any(func(s): return s.at.distance_to(point.at) < 1.4):
				return false
			if point.get("ledge", false):
				ledges += 1
	return ledges >= 2 and ascent.any(func(s): return s.at == bypass.back().at)


func _safe_chute(routes: Dictionary) -> bool:
	var lane: Array = routes.get("chute", [])
	if not _connected(lane, true) or lane.front().at != routes.ascent.back().at:
		return false
	return lane.back().at == routes.bypass.front().at and lane.front().surface == "snow" \
			and lane.slice(-3).all(func(s): return s.runout and s.grade <= 0.13)


func _clearance(item: Dictionary, routes: Dictionary, accepted: Array) -> String:
	var p: Vector3 = item.transform.origin
	if item.kind != "monsters":
		for name in ["ascent", "bypass", "chute"]:
			var path: Array = routes.get(name, [])
			var margin := 1.4 if name == "chute" else 0.75
			for i in range(1, path.size()):
				var a: Vector3 = path[i - 1].at
				var b: Vector3 = path[i].at
				var xz := Vector2(p.x, p.z)
				var closest := Geometry2D.get_closest_point_to_segment(xz, Vector2(a.x, a.z), Vector2(b.x, b.z))
				if xz.distance_to(closest) < item.radius + margin:
					return "route"
	for other in accepted:
		var d: Vector3 = p - other.transform.origin
		if Vector2(d.x, d.z).length() < item.radius + other.radius:
			return "occupied"
	return ""


## Route polylines are ordered. Candidate batches and worker completion order are not.
func build(terrain_seed: int, routes: Dictionary, samples: Array) -> Dictionary:
	var accepted := []
	var omitted := {}
	var candidates := []
	var walk := _walkable(routes)
	var roll := walk and _safe_chute(routes)
	for s in samples:
		var p: Vector3 = s.at
		var key := "%d/snow/%s/%s" % [terrain_seed, p.x, p.z]
		var id: String = HABITATS.get(s.get("habitat", ""), "")
		var reason := _site_error(s)
		var kind := ""
		for group in roster:
			if roster[group].has(id):
				kind = group
		if reason == "" and not walk:
			reason = "no_return"
		if reason == "" and kind == "":
			reason = "no_habitat"
		if reason != "":
			omitted[key + "/" + id] = reason
			continue
		var spec: Dictionary = roster[kind][id]
		if s.radius < spec.radius or s.clearance < spec.height:
			reason = "clearance"
		elif s.grade > 0.13:
			reason = "grade"
		elif kind == "trees" and s.band != spec.band:
			reason = "treeline"
		elif kind == "monsters" and (not roll or p != routes.chute.front().at):
			reason = "unsafe_runout"
		elif id == "arctic_fox" and s.surface != "snow":
			reason = "no_cover"
		if reason != "":
			omitted[key + "/" + id] = reason
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(key + "/" + id)
		var variant := rng.randi_range(0, 2) if kind == "trees" else 0
		var yaw := rng.randf_range(-PI, PI)
		candidates.append({
			"biome": "snow", "species": id, "kind": kind, "home": key, "key": key + "/" + id,
			"transform": Transform3D(Basis(Vector3.UP, yaw), p), "variant": variant,
			"layer": "ground", "radius": spec.radius, "clearance": spec.height,
			"priority": (2 if kind == "trees" else 0) + s.vegetation - s.grade,
		})
	candidates.sort_custom(func(a, b):
		return a.priority > b.priority if a.priority != b.priority else a.key < b.key)
	for item in candidates:
		var reason := _clearance(item, routes, accepted)
		if reason == "":
			accepted.append(item)
		else:
			omitted[item.key] = reason
	BIOME.assign_definitions(accepted, BIOME.placement_options())
	return {"records": accepted, "omitted": omitted, "walk": walk, "roll": roll}
