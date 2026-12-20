extends RefCounted

## One draw per region, then one for its contents. Spatial filtering never rerolls a region.
const Outpost = preload("res://scripts/gen/island_outpost.gd")
const Surface = preload("res://scripts/gen/kingdom_surface.gd")
const WORLD := "res://data/kingdom_world.json"
const DRAFT := "user://poi_regions.json"
const MODES := {"fixed": "固定", "chance": "概率", "weighted": "权重", "gradient": "渐变", "exclude": "排除"}
const KINDS := {"grove": "棕榈林", "flowers": "花草地", "rocks": "岩丘", "village": "人类村庄",
		"city": "城墙小城", "kingdom": "王国城市", "all": "全部"}
const SETTLEMENTS := ["village", "city", "kingdom"]
const LIMIT := 48

var world_seed := 2485
var regions: Array[Dictionary] = []
var results := {}
var samples: Array[Dictionary] = []
var buildings: Array[Dictionary] = []
var exclusions: Array[Dictionary] = []


static func region(id: int, area: Rect2) -> Dictionary:
	var center := area.get_center()
	return {"id": id, "x": center.x, "z": center.y, "rx": area.size.x / 2, "rz": area.size.y / 2,
			"mode": "fixed", "kind": "grove", "other": "rocks", "chance": 60, "weight": 70,
			"edge": 10, "locked": -1, "revision": 0}


static func center_of(zone: Dictionary) -> Vector2:
	return Vector2(zone.x, zone.z)


static func radii(zone: Dictionary) -> Vector2:
	return Vector2(zone.rx, zone.rz)


static func contains(zone: Dictionary, p: Vector2) -> bool:
	return ((p - center_of(zone)) / radii(zone)).length_squared() <= 1.0


static func choices(mode: String) -> Array:
	var kinds := KINDS.keys()
	if mode != "exclude":
		kinds.erase("all")
	if mode == "gradient":
		for kind in SETTLEMENTS:
			kinds.erase(kind)
	return kinds


func read_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	return parse(JSON.parse_string(FileAccess.get_file_as_string(path)))


func parse(data: Variant) -> bool:
	if not data is Dictionary or not data.get("regions") is Array or data.regions.size() > LIMIT:
		return false
	if not _integer(data.get("seed"), 0, 2147483647):
		return false
	var parsed: Array[Dictionary] = []
	var ids := {}
	for item: Variant in data.regions:
		if not item is Dictionary or not _integer(item.get("id"), 1, 2147483647):
			return false
		var id := int(item.id)
		if ids.has(id):
			return false
		ids[id] = true
		var zone := region(id, Rect2())
		zone.merge(item, true)
		if typeof(zone.get("full_size", false)) != TYPE_BOOL:
			return false
		for key in ["x", "z", "rx", "rz"]:
			if typeof(item.get(key)) not in [TYPE_INT, TYPE_FLOAT] or not absf(item[key]) <= 500.0:
				return false
		if zone.rx < 0.5 or zone.rz < 0.5 or not MODES.has(zone.mode) or zone.kind not in choices(zone.mode):
			return false
		if zone.other not in choices("weighted") or (zone.mode == "weighted" and zone.kind == zone.other):
			return false
		for key in ["id", "chance", "weight", "edge", "locked", "revision"]:
			var maximum := 100 if key in ["chance", "weight", "edge"] else 2147483647
			if not _integer(zone[key], -1 if key == "locked" else 0, maximum):
				return false
			zone[key] = int(zone[key])
		parsed.append(zone)
	world_seed = int(data.seed)
	regions = parsed
	return true


static func _integer(value: Variant, low: int, high: int) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= low and value <= high and floorf(value) == value


func save_file(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return false
	file.store_string(JSON.stringify({"seed": world_seed, "regions": regions}, "\t", true, true))
	file.flush()
	return file.get_error() == OK


func add(area: Rect2) -> int:
	if regions.size() >= LIMIT:
		return -1
	var id := 1
	for zone in regions:
		id = maxi(id, zone.id + 1)
	regions.append(region(id, area))
	return regions.size() - 1


func lock(zone: Dictionary) -> void:
	if zone.locked < 0:
		zone.locked = world_seed
	else:
		zone.locked = -1


func reroll(zone: Dictionary) -> void:
	if zone.locked < 0 and zone.mode != "exclude":
		zone.revision += 1


func _roll(zone: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	var base: int = zone.locked if zone.locked >= 0 else world_seed
	rng.seed = ("%d/%d/%d" % [base, zone.id, zone.revision]).hash()
	var draw := rng.randi_range(1, 100)
	var kind: String = zone.kind
	if zone.mode in ["chance", "weighted"] and draw > zone.chance:
		kind = ""
	elif zone.mode == "weighted" and rng.randi_range(1, 100) > zone.weight:
		kind = zone.other
	return {"kind": kind, "draw": draw, "seed": rng.randi(), "count": 0, "blocked": ""}


func generate(height: Callable, water: float) -> void:
	results.clear()
	buildings.clear()
	samples.clear()
	exclusions.clear()
	for zone in regions:
		results[zone.id] = _roll(zone)
		if zone.mode == "exclude":
			exclusions.append(zone)
	# Resolve structure footprints first, then clip each natural patch independently.
	for locked in [true, false]:
		for zone in regions:
			var result: Dictionary = results[zone.id]
			if zone.mode != "exclude" and result.kind in SETTLEMENTS and (zone.locked >= 0) == locked:
				_building(zone, result, height, water)
	for zone in regions:
		var result: Dictionary = results[zone.id]
		if zone.mode != "exclude" and result.kind != "" and result.kind not in SETTLEMENTS:
			_scatter(zone, result, height, water)


func _building(zone: Dictionary, result: Dictionary, height: Callable, water: float) -> void:
	var at := center_of(zone)
	var gate := Vector3(at.x, 0, at.y) - Outpost.DECK_CENTER
	var deck := Outpost.footprint(gate, 0.0)
	# Include the short landing in both clearance checks and the vegetation mask.
	var bounds := deck.expand(Vector2(gate.x, gate.z + 1.7))
	var full_size: bool = result.kind == "kingdom" and zone.get("full_size", false)
	if full_size:
		# Include the rock skirt and the last plank of the southern approach.
		bounds = Rect2(at - Vector2(24.5, 20.5), Vector2(49, 42.25))
		gate.z = at.y + 19.5
	if not contains(zone, bounds.end):
		result.blocked = "区域过小，建议圈出 70 × 64 米" if full_size else "区域过小，建议圈出 27 × 24 米"
		return
	if height.call(at.x, at.y) <= water or height.call(gate.x, gate.z + 1.4) <= water:
		result.blocked = "中心或入口在水中"
		return
	for other in exclusions:
		if other.kind in ["all", result.kind] and contains(other, center_of(other).clamp(bounds.position, bounds.end)):
			result.blocked = "与排除区相交"
			return
	for site in buildings:
		if bounds.intersects(site.bounds):
			result.blocked = "与其他聚落重叠"
			return
	var top := float(height.call(gate.x, gate.z + 1.4))
	for x in 7:
		for z in 6:
			var p := bounds.position + bounds.size * Vector2(x / 6.0, z / 5.0)
			top = maxf(top, height.call(p.x, p.y))
	gate.y = top + 0.025
	var site := {"kind": result.kind, "gate": gate, "bounds": bounds}
	if result.kind == "kingdom":
		site.center = Vector3(at.x, gate.y, at.y)
		site.full_size = full_size
		site.region_id = zone.id
		site.seed = result.seed
	buildings.append(site)
	result.count = 1


func masked(p: Vector2, kind := "") -> bool:
	for site in buildings:
		if site.bounds.grow(0.45).has_point(p):
			return true
		if site.get("full_size", false):
			var delta := p - Vector2(site.center.x, site.center.z)
			if absf(delta.x) < 2.7 and delta.y >= Surface.BRIDGE_START and delta.y <= (
					Surface.BRIDGE_START + Surface.BRIDGE_RUN + 1.0):
				return true
	for other in exclusions:
		if other.kind in ["all", kind] and contains(other, p):
			return true
	return false


static func density(zone: Dictionary, distance: float) -> float:
	if zone.mode != "gradient":
		return 1.0
	return lerpf(1.0, zone.edge * 0.01, smoothstep(0.0, 1.0, distance))


func _scatter(zone: Dictionary, result: Dictionary, height: Callable, water: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = result.seed
	var axes := radii(zone)
	var origin := center_of(zone)
	var count := clampi(roundi(PI * axes.x * axes.y / (2.4 if result.kind == "flowers" else 6.0)), 1, 96)
	var phase := rng.randf() * TAU
	for i in count:
		var distance := sqrt(float(i) / count)
		var angle := i * 2.39996 + phase + rng.randf_range(-0.22, 0.22)
		if result.kind == "rocks":
			# A short broken ridge through the centre with lower rocks scattered beside it.
			distance *= 0.78 + 0.22 * sin(angle * 3 + phase)
		var anchor := origin + Vector2.from_angle(angle) * axes * distance
		# Each cluster owns its detail stream. Clipping a neighbour cannot shift its transforms.
		var local := RandomNumberGenerator.new()
		local.seed = rng.randi()
		if rng.randf() > density(zone, distance):
			continue
		var size := local.randf_range(0.82, 1.38)
		if result.kind == "rocks":
			size *= 1.45 - 1.05 * distance
		var yaw := local.randf() * TAU
		var members := 6 if result.kind == "rocks" else 22
		for j in members:
			var radius := sqrt(float(j) / members)
			var p := anchor + Vector2.from_angle(yaw + j * 2.39996) * radius * size * local.randf_range(0.58, 1.06)
			var asset := "meadow"
			var scale := local.randf_range(0.74, 1.16) * (1.0 - radius * 0.28)
			if result.kind == "rocks":
				asset = "fault" if j == 0 else "boulder"
				scale = size * (1.55 if j == 0 else 1.0 - radius * 0.70)
			elif result.kind == "grove" and j == 0:
				asset = "palm"
				scale = size
			elif result.kind == "flowers" and j % 4 == 0:
				asset = "sedge"
			var pose := Basis(Vector3.UP, yaw + local.randf_range(-0.7, 0.7)).scaled(Vector3.ONE * scale)
			var variant := local.randi()
			if not contains(zone, p) or masked(p, result.kind):
				continue
			var y := float(height.call(p.x, p.y))
			if y <= water + 0.13:
				continue
			var sink := 0.12 * scale if result.kind == "rocks" else 0.035
			samples.append({"asset": asset, "seed": variant, "zone": zone.id,
					"transform": Transform3D(pose, Vector3(p.x, y - sink, p.y))})
			result.count += 1
	if result.count == 0:
		result.blocked = "没有可用的干地"
