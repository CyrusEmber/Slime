extends RefCounted

## Adapter for the unmodified ValleyField. Only this file needs access to the
## generator's basin function. A shared sampler can supply the same transects.
const Field := preload("res://scripts/pcg/valley_field.gd")
const BIOME := preload("res://data/biomes/lake/biome.tres")
const STEPS := 72
const OFFSETS := {
	"lakeside_birch": -2.5, "pond_cypress": 1.0, "lake_shore_pine": -1.5,
	"swan": 4.0, "pond_turtle": 4.5, "koi": 8.5, "crystal_jellyfish": null,
}

var roster: Dictionary = BIOME.roster(true)
var entries := {}
var _obstacles := {}
var _rock_at: Callable


func _init() -> void:
	for group in ["trees", "animals", "monsters"]:
		entries.merge(roster[group])


func _index(cells: Dictionary, claimed: Array) -> void:
	_obstacles.clear()
	var solids := PackedVector3Array()
	for cell in cells.values():
		var cover: Node = cell.get_node_or_null("Cover")
		if cover:
			solids.append_array(cover.get_meta("wildlife_obstacles", PackedVector3Array()))
	for claim in claimed:
		solids.append(Vector3(claim.at.x, claim.at.y, claim.radius))
	for s in solids:
		var center := Vector2(s.x, s.y)
		var lo := ((center - Vector2.ONE * (s.z + 3.0)) / 8.0).floor()
		var hi := ((center + Vector2.ONE * (s.z + 3.0)) / 8.0).floor()
		for x in range(int(lo.x), int(hi.x) + 1):
			for z in range(int(lo.y), int(hi.y) + 1):
				_obstacles.get_or_add(Vector2i(x, z), []).append(s)


func _open(at: Vector2, margin: float) -> bool:
	for s: Vector3 in _obstacles.get(Vector2i((at / 8.0).floor()), []):
		if at.distance_squared_to(Vector2(s.x, s.y)) < (margin + s.z) ** 2:
			return false
	return true


static func _bank(f: Field, p: Vector2) -> float:
	return f._lake_banks(p, f._coast_uplift.get_noise_2dv(p), f._coast_detail.get_noise_2dv(p))


## Exclude the entire channel corridor, even where the pool is deeper.
static func _mouth(f: Field, p: Vector2) -> bool:
	if p.y < 182:
		return p.y >= Field.SOURCE_Z and absf(p.x - f.channel_x(p.y)) < 7.0
	var col := roundi((p.x - Field.ORIGIN.x) / Field.PITCH)
	return absf(p.y - f.east[col]) < 5.0


static func _inside(f: Field, p: Vector2) -> bool:
	return f.ocean_margin(p) > 0 and not _mouth(f, p) and _bank(f, p) < 0


func sample(plan: RefCounted, cells := {}, claimed := [], rock_at := Callable()) -> Array[Dictionary]:
	_rock_at = rock_at
	_index(cells, claimed)
	var f: Field = plan.valley.field
	var rows: Array[Dictionary] = []
	for basin in f.lakes.size():
		var center := f.lakes[basin]
		for ray in STEPS:
			var inward := Vector2.from_angle(TAU * ray / STEPS)
			var edge := center
			for step in range(1, 97):
				edge = center - inward * step * Field.PITCH
				if f.height(edge) >= f.water_level:
					break
			var row := {"key": "%d/%d/%02d" % [plan.valley.terrain_seed, basin, ray],
					"basin": basin, "edge": edge, "dir": inward, "surface": f.water_level,
					"source": "lake", "sites": {}}
			rows.append(row)
			if not _inside(f, edge + inward * 2) or f.height(edge) < f.water_level:
				row.source = "outside_basin"
				continue
			var land := edge - inward
			var dry := f.height(land) > f.water_level + 0.06 and f.grade(land) <= 0.48
			var route := true
			var depths := PackedFloat32Array()
			for step in range(-2, 49):
				var p := edge + inward * step * Field.PITCH
				var depth := f.water_level - f.height(p)
				depths.append(depth)
				if not _open(p, 0.85) or plan.masked(p) or _mouth(f, p) or f.grade(p) > 0.75:
					route = false
				if step > 2 and (depth <= 0.0 or not _inside(f, p)):
					route = false
				if step >= 18 and step % 2 == 0 and route and dry:
					var deep := _site(plan, p, "crystal_jellyfish", inward)
					var prior: Dictionary = row.sites.get("crystal_jellyfish", {})
					if deep.reason == "" and deep.clearance > prior.get("clearance", 0.0):
						row.sites.crystal_jellyfish = deep
				if step == 17:
					row.transition = route and dry
				if step == 9:
					row.shelf_route = route and dry
			row.landing = Vector3(land.x, f.height(land), land.y)
			row.depths = depths
			for id: String in OFFSETS:
				if id == "crystal_jellyfish":
					if not row.sites.has(id):
						row.sites[id] = {"reason": "no_clear_deep"}
					continue
				var p: Vector2 = edge + inward * OFFSETS[id]
				row.sites[id] = _site(plan, p, id, inward)
	return rows


func _site(plan: RefCounted, p: Vector2, id: String, inward: Vector2) -> Dictionary:
	var f: Field = plan.valley.field
	var r: float = entries[id].radius
	var h := f.height(p)
	var site := {"at": p, "bed": h, "depth": f.water_level - h, "grade": f.grade(p),
			"canopy": f.vegetation[Field.nearest(p)], "reason": "", "clearance": INF}
	if not _open(p, r):
		site.reason = "occupied"
		return site
	var tree: bool = roster.trees.has(id)
	for i in range(-1, 12):
		var q := p if i < 0 else p + Vector2.from_angle(TAU * i / 12) * r
		if plan.masked(q, "grove" if tree else "") or _mouth(f, q):
			site.reason = "protected"
			return site
		if not tree and not _inside(f, q):
			site.reason = "outside_basin"
			return site
		site.clearance = minf(site.clearance, f.water_level - f.height(q))
	match id:
		"lakeside_birch":
			if site.depth > -0.15 or site.grade > 0.32 or site.canopy > 0.68:
				site.reason = "no_bright_bank"
		"pond_cypress":
			if site.depth < 0.08 or site.depth > 0.55 or not _inside(f, p) or f.beds[Field.nearest(p)].w < 0.65:
				site.reason = "no_sheltered_shelf"
		"lake_shore_pine":
			var plunge := p + inward * 5
			if site.depth > -0.15 or site.grade > 0.46 or not _rocky(f, p):
				site.reason = "no_rock_ledge"
			elif not _inside(f, plunge) or f.height(plunge) > f.water_level - 1.0 \
					or not _open(plunge, 1.2) or plan.masked(plunge):
				site.reason = "blocked_plunge"
		"swan", "pond_turtle", "koi", "crystal_jellyfish":
			var minimum: float = {"swan": 0.22, "pond_turtle": 0.75, "koi": 1.1, "crystal_jellyfish": 2.9}[id]
			if site.clearance < minimum:
				site.reason = "no_clear_" + entries[id].layer
	return site


func _rocky(f: Field, p: Vector2) -> bool:
	# Look for an existing outcrop or an exposed break in the bank profile.
	for i in 24:
		var axis := Vector2.from_angle(i * TAU / 24)
		for distance in [3.0, 4.0, 5.0]:
			var q: Vector2 = p + axis * distance
			if f.height(q) <= f.water_level:
				continue
			if _rock_at.is_valid() and _rock_at.call(q):
				return true
			if f.grade(q) > 0.42 and f.habitat(q) == Field.Habitat.UPLAND:
				return true
	return false


func resolve(rows: Array) -> Dictionary:
	var result := {"records": [], "rejected": {}}
	var options := []
	for row in rows:
		for id: String in OFFSETS:
			var key: String = "lake/%s/%s" % [row.key, id]
			if row.source != "lake":
				result.rejected[key] = row.source
				continue
			var site: Dictionary = row.sites[id]
			if site.reason != "":
				result.rejected[key] = site.reason
				continue
			var tree: bool = roster.trees.has(id)
			if not tree and not (row.shelf_route if id in ["swan", "pond_turtle"] else row.transition):
				result.rejected[key] = "no_landing_route"
				continue
			var at: Vector2 = site.at
			var entry: Dictionary = entries[id]
			var y: float = site.bed if tree else row.surface
			if id == "koi":
				y -= 0.48
			if id == "crystal_jellyfish":
				y -= 1.26
			var axis: Vector2 = row.dir
			var xf := Transform3D(Basis(Vector3.UP, atan2(axis.x, axis.y)), Vector3(at.x, y, at.y))
			var score: float = -site.grade if tree else site.clearance
			var item := {"biome": "lake", "species": id, "candidate": key, "basin": row.basin,
					"home": "lake/%s/%d/%s" % [row.key.get_slice("/", 0), row.basin, id],
					"transform": xf, "at": at, "layer": entry.layer, "radius": entry.radius,
					"height": entry.height, "clearance": site.clearance, "priority": score,
					"variant": entry.variants[0], "tree": tree,
					"landing": row.landing, "surface": row.surface, "bed": site.bed,
					"depths": row.depths, "reason": ""}
			options.append(item)
	options.sort_custom(func(a, b):
		if a.tree != b.tree:
			return a.tree
		return a.candidate < b.candidate if a.priority == b.priority else a.priority > b.priority)
	var counts := {}
	for item in options:
		var index: int = counts.get(item.home, 0)
		if index >= (3 if item.tree else 1):
			result.rejected[item.candidate] = "lower_rank"
			continue
		if _conflict(item, result.records):
			result.rejected[item.candidate] = "occupied_route"
			continue
		counts[item.home] = index + 1
		if item.tree:
			item.home += "/" + str(index)
			item.variant = entries[item.species].variants[index]
		result.records.append(item)
	BIOME.assign_definitions(result.records, BIOME.placement_options())
	return result


static func _conflict(item: Dictionary, selected: Array) -> bool:
	var start: Vector2 = item.at
	if item.species in ["pond_turtle", "swan"]:
		start = Vector2(item.landing.x, item.landing.z)
	for other in selected:
		if other.tree and not item.tree:
			var landing := Vector2(item.landing.x, item.landing.z)
			var foot := Geometry2D.get_closest_point_to_segment(other.at, landing, item.at)
			if other.at.distance_to(foot) < other.radius + 0.85:
				return true
		if other.species == "lake_shore_pine":
			var forward: Vector3 = other.transform.basis.z
			var plunge: Vector2 = other.at + Vector2(forward.x, forward.z) * 5
			if item.at.distance_to(plunge) < item.radius + 1.2:
				return true
		var closest := start if start == item.at else Geometry2D.get_closest_point_to_segment(other.at, start, item.at)
		if other.at.distance_to(closest) < item.radius + other.radius:
			return true
	return false
