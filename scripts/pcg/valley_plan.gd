extends RefCounted

## Version 1 holds the old island on the north coast. Coordinates are world XZ.
const VERSION := 1
const BOUNDS := Rect2(-448, -96, 512, 512)
const CELL := 64
const COUNT := 8
const OUTSIDE := Vector2i(-1, -1)
const Field := preload("res://scripts/pcg/valley_field.gd")
const Routes := preload("res://scripts/pcg/valley_routes.gd")
const PLACES := ["mill", "timber", "pottery", "mine", "harbour", "ruins"]
const HALF := {
	"mill": Vector2(15, 13), "timber": Vector2(13, 13), "pottery": Vector2(13, 12),
	"mine": Vector2(11, 9), "harbour": Vector2(12, 8), "ruins": Vector2(6, 6),
}

const Mainland := preload("res://scripts/pcg/mainland/plan.gd")

var mainland: Mainland
var terrain_seed: int
var _richness := FastNoiseLite.new()
var meadow_patches := FastNoiseLite.new()
var field: Field
var sites: Array[Dictionary] = []
var routes: Routes
var revision := 0
var _inputs: Array = []


func _init(value: int) -> void:
	terrain_seed = value
	_richness.seed = value
	_richness.frequency = 0.016
	_richness.fractal_octaves = 2
	meadow_patches.seed = stream("meadow").randi()
	meadow_patches.frequency = 0.25


## Publish a successful edit without replacing the live atlas or its terrain.
func accept_survey(next: RefCounted) -> void:
	mainland = next.mainland
	sites = next.sites
	routes = next.routes
	_inputs = next._inputs
	revision = next.revision
	field.heights = next.field.heights
	field.track = next.field.track
	field.wear = next.field.wear
	field.paving = next.field.paving
	field.beds = next.field.beds
	field._graded = next.field._graded
	field.alpine = next.field.alpine
	field.volcanic = next.field.volcanic


func richness(at: Vector2) -> float:
	return smoothstep(-0.45, 0.45, _richness.get_noise_2d(at.x, at.y))


func settings() -> Dictionary:
	var config := {"version": VERSION, "terrain_seed": terrain_seed}
	if mainland:
		config.mode = "mainland"
	return config


func prepare(level: float, cache_folder := "") -> void:
	if field and is_equal_approx(field.water_level, level):
		return
	field = Field.new()
	field.build(self, level, cache_folder)
	routes = null
	_inputs.clear()


static func cell_at(point: Vector2) -> Vector2i:
	if not BOUNDS.has_point(point):
		return OUTSIDE
	return Vector2i(((point - BOUNDS.position) / CELL).floor())


static func cell_bounds(cell: Vector2i) -> Rect2:
	if cell.x < 0 or cell.y < 0 or cell.x >= COUNT or cell.y >= COUNT:
		return Rect2()
	return Rect2(BOUNDS.position + Vector2(cell) * CELL, Vector2.ONE * CELL)


## Each layer owns its stream. Revisiting cells in a different order must not change them.
func stream(layer: String, cell := OUTSIDE) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("valley/%d/%d/%s/%d/%d" % [VERSION, terrain_seed, layer, cell.x, cell.y]).hash()
	return rng


func generate(plan: RefCounted, height: Callable) -> void:
	var requests: Array[Dictionary] = []
	var geographic: Array = []
	if mainland and mainland.uses_hinterland():
		var config := preload("res://data/world/mainland.tres")
		geographic.append([config.snow_rise_m, config.volcanic_rise_m])
	for building: Dictionary in plan.buildings:
		geographic.append([building.bounds, building.gate, building.get("full_size", false)])
	for mask: Dictionary in plan.exclusions:
		if mask.kind in PLACES or mask.kind == "all":
			geographic.append([mask.kind, mask.x, mask.z, mask.rx, mask.rz])
	for locked in [true, false]:
		for zone: Dictionary in plan.regions:
			var result: Dictionary = plan.results[zone.id]
			if zone.mode == "exclude" or result.kind not in PLACES or (zone.locked >= 0) != locked:
				continue
			requests.append(zone)
			geographic.append([zone.id, result.kind, zone.x, zone.z, zone.rx, zone.rz])
	if mainland:
		requests.sort_custom(func(a, b):
			if (a.locked >= 0) != (b.locked >= 0):
				return a.locked >= 0
			return a.id < b.id)
	var rebuild := _inputs != geographic or not routes
	if rebuild:
		_inputs = geographic.duplicate(true)
		sites.clear()
		field.reset_grades()
		if mainland and plan.capital_island:
			for building: Dictionary in plan.buildings:
				if building.get("full_size", false):
					field.open_bay(Routes.island_approach(building))
					break
		for zone in requests:
			var result: Dictionary = plan.results[zone.id]
			var site := _locate(zone, result.kind, plan)
			if site.is_empty():
				continue
			sites.append(site)
		for site in sites:
			if site.kind != "ruins":
				field.grade_site(site.at, HALF[site.kind], site.origin.y)
				field.yard(site)
				if site.kind == "mine":
					field.cut_adit(site.at, site.origin.y)
		var destinations := sites.duplicate()
		if mainland:
			field.alpine = null
			field.volcanic = {}
			if not mainland.survey(self, plan):
				return
			destinations.append_array(mainland.lots)
		routes = Routes.new()
		routes.build(field, destinations, plan.buildings, height, plan.exclusions)
		if mainland and not mainland.connect_lots(self):
			return
		revision += 1
	for zone in requests:
		var result: Dictionary = plan.results[zone.id]
		result.blocked = "需要适宜地形和足够的未占用空间"
	for site in sites:
		var result: Dictionary = plan.results[site.id]
		result.blocked = ""
		result.count = 1
		site.seed = result.seed


func _locate(zone: Dictionary, kind: String, plan: RefCounted) -> Dictionary:
	if (HALF[kind] / Vector2(zone.rx, zone.rz)).length() > 1.0:
		return {}
	var chosen := _survey(zone, kind, plan, 10)
	# A small shift along an uneven shore can clear both the foundations
	# and the keel. Refine only a failed survey, in the same authored zone.
	if chosen.is_empty() and kind == "harbour":
		chosen = _survey(zone, kind, plan, 40, 4)
	return chosen


func _survey(zone: Dictionary, kind: String, plan: RefCounted, steps: int, extra_limit := 0) -> Dictionary:
	var center := Vector2(zone.x, zone.z)
	var radii := Vector2(zone.rx, zone.rz)
	var half: Vector2 = HALF[kind]
	var best := INF
	var chosen := {}
	# A bounded, deterministic site survey. No random re-draw on a conflict.
	for j in range(1 - steps, steps):
		for i in range(1 - steps, steps):
			var offset := Vector2(i, j) * radii / float(steps)
			if ((offset.abs() + half) / radii).length_squared() > 1.0:
				continue
			var at := center + offset
			var bounds := Rect2(at - half, half * 2)
			if not field.RECT.encloses(bounds.grow(6.0)) or _blocked(bounds, kind, plan):
				continue
			var y := field.height(at)
			var score := offset.length() * 0.08
			var extra := 0
			if kind == "ruins":
				if y >= field.water_level - 0.16 or y < field.water_level - 1.6:
					continue
				score += absf(y - field.water_level + 0.84) * 5.0
			else:
				var low := y
				var high := y
				for dz in [-1, 0, 1]:
					for dx in [-1, 0, 1]:
						var h := field.height(at + half * Vector2(dx, dz))
						low = minf(h, low)
						high = maxf(h, high)
				if low < field.water_level + 0.47 or high - low > (7.0 if kind == "mine" else 2.8):
					continue
				score += (high - low) * 1.8
				if kind == "mine":
					var rise := field.height(at + Vector2.LEFT * 19.0) - y
					if rise < 2.0 or y + Field.adit_floor(7.0) < field.water_level + 0.24:
						continue
					score -= minf(10, rise) * 0.65
				elif kind == "harbour":
					while extra <= extra_limit and not field.navigable_berth(at, extra):
						extra += 1
					if extra > extra_limit or _blocked(Field.pier_bounds(at, extra), kind, plan):
						continue
					score += absf(field.height(at + Vector2.DOWN * 12) - field.water_level) * 2.0
				elif kind == "timber":
					score -= field.vegetation[Field.nearest(at)] * 4.0
				elif kind == "mill":
					score += field.vegetation[Field.nearest(at)] * 1.5
			if (extra < extra_limit or score < best) and (kind == "ruins" or field.dry_lot(bounds)):
				best = score
				chosen = {"kind": kind, "at": at, "origin": Vector3(at.x, y, at.y),
						"id": zone.id, "bounds": bounds, "seed": 0}
				if kind == "harbour":
					# Prefer a shorter pier, then a flatter and more central lot.
					extra_limit = extra
					chosen.extra = extra
					chosen.pier = Field.pier_bounds(at, extra)
	return chosen


func _blocked(bounds: Rect2, kind: String, plan: RefCounted) -> bool:
	for site in sites:
		if bounds.grow(8.0).intersects(site.bounds) or (site.has("pier") and bounds.intersects(site.pier)):
			return true
	for site: Dictionary in plan.buildings:
		if bounds.grow(6.0).intersects(site.bounds):
			return true
	for mask: Dictionary in plan.exclusions:
		if mask.kind in [kind, "all"]:
			var center := Vector2(mask.x, mask.z)
			var closest := center.clamp(bounds.position, bounds.end)
			if ((closest - center) / Vector2(mask.rx, mask.rz)).length_squared() <= 1.0:
				return true
	return false


func reserved(at: Vector2, low_cover := false) -> bool:
	if not field or not field.RECT.has_point(at):
		return false
	if mainland and not low_cover:
		for area in mainland.canopy_clearance:
			if area.has_point(at):
				return true
	if routes and routes.reserved(at):
		return true
	return field.track[Field.nearest(at)] > 0.01 or site_reserved(at)


func site_reserved(at: Vector2) -> bool:
	for site in sites:
		if site.bounds.grow(1.0).has_point(at):
			return true
		if site.has("pier") and site.pier.has_point(at):
			return true
	return false
