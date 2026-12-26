extends RefCounted

const PROVIDER := "res://scripts/pcg/ember/ember_landmarks.gd"
const Field := preload("res://scripts/pcg/valley_field.gd")
const TYPES := ["chapel", "cathedral", "cave"]
const CAVE_HALF := Vector2(12, 15)
const ATTEMPTS := 2048
const NEAR_CLEARANCE := 90

var provider: Script
var accepted := {}
var error := ""
var profile := {}
var churches: Array[Dictionary] = []
var lots: Array[Dictionary] = []
var canopy_clearance: Array[Rect2] = []
var cave := {}
var rejected := {}
var _seed: int
var _view_from_lip: Transform3D
var _roofline: AABB


func _fail(site: String, reason: String) -> bool:
	error = "mainland seed=%d site=%s: %s" % [_seed, site, reason]
	return false


func resolve_provider(terrain: int) -> bool:
	_seed = terrain
	if not provider and ResourceLoader.exists(PROVIDER):
		provider = load(PROVIDER)
	if not provider or not provider.can_instantiate() or not provider.has_method("describe") \
			or not provider.has_script_method("rebuild") or not provider.has_script_method("play_resonance") \
			or not ClassDB.is_parent_class(provider.get_instance_base_type(), "Node3D"):
		return _fail("capital", "missing v1 provider " + PROVIDER)
	return true


func survey(world: RefCounted, plan: RefCounted) -> bool:
	var capitals := []
	for building: Dictionary in plan.buildings:
		if building.get("full_size", false):
			capitals.append(building)
	if capitals.size() != 1:
		return _fail("capital", "expected one full-size kingdom")
	var capital: Dictionary = capitals[0]
	var description: Variant = provider.call("describe", capital.duplicate(true))
	if not description is Dictionary:
		return _fail("capital", "missing v1 descriptor")
	profile = description
	if profile.get("version") != 1 or not profile.get("skyline") is PackedVector3Array \
			or profile.skyline.is_empty() or not profile.get("corona_center") is Vector3 \
			or not profile.corona_center.is_finite() or not profile.get("corona_radius") is float \
			or not is_finite(profile.corona_radius) or profile.corona_radius <= 0 or not profile.get("lots") is Dictionary:
		return _fail("capital", "invalid v1 profile")
	for target: Vector3 in profile.skyline:
		if not target.is_finite():
			return _fail("capital", "invalid skyline")
	for kind: String in TYPES:
		var half := CAVE_HALF
		var door := Vector3(0, 0, -half.y)
		if kind != "cave":
			var spec: Variant = profile.lots.get(kind)
			if not spec is Dictionary or not spec.get("half_xz") is Vector2 or not spec.get("door") is Vector3 \
					or not spec.get("height") is float or not is_finite(spec.height) or spec.height <= 0:
				return _fail(kind, "invalid v1 envelope")
			half = spec.half_xz
			door = spec.door
			if not half.is_finite() or half.x <= 0 or half.y <= 0 or half.length() > Field.WIDTH or not door.is_finite() \
					or absf(door.x) > half.x or door.z <= 0 or door.z > half.y + 0.01 or absf(door.y) > 0.1:
				return _fail(kind, "invalid v1 door or lot")
		var site := _choose(world, plan, kind, half, door, capital.center)
		if site.is_empty():
			return _fail(kind, "survey exhausted %s" % str(rejected))
		lots.append(site)
		world.field.grade_site(site.bounds.get_center(), site.bounds.size * 0.5, site.frame.origin.y, 6.0, 0.46)
		if kind == "cave":
			cave = site
			world.field.cut_nest(site.frame)
		else:
			churches.append({"kind": kind, "frame": site.frame, "seed": site.seed, "id": -site.id})
	return true


static func trial_id(kind: String) -> int:
	return -2 - TYPES.find(kind)  # -1 is the ordinary F7 start.


func _choose(world: RefCounted, plan: RefCounted, kind: String, half: Vector2, door: Vector3, city: Vector3) -> Dictionary:
	var rng: RandomNumberGenerator = world.stream("mainland/" + kind)
	var field: Field = world.field
	var axis := Basis(Vector3.UP, PI * 0.5 if kind == "chapel" else PI)
	var id := trial_id(kind)
	var detail: int = world.stream("mainland/detail/" + kind).randi()
	rejected[kind] = {}
	for attempt in ATTEMPTS:
		var p := (Field.RECT.position + Field.RECT.size * Vector2(rng.randf(), rng.randf())).round()
		var y := field.height(p)
		var origin := Vector3(p.x, y, p.y)
		if y < field.water_level + 0.55 or y > field.water_level + (2.0 if kind == "cave" else 8.0):
			_reject(kind, "elevation")
			continue
		if kind == "cave":
			if p.distance_to(Vector2(city.x, city.z)) < 40:
				_reject(kind, "capital approach")
				continue
			axis = Basis.looking_at(Vector3(city.x - p.x, 0, city.z - p.y))
		var frame := Transform3D(axis, origin)
		var edge := frame * door
		var front := axis.z * (-1 if kind == "cave" else 1)
		var extent := axis.x.abs() * half.x + axis.z.abs() * half.y
		var size := Vector2(extent.x, extent.z)
		var solid := Rect2(p - size, size * 2)
		var outward := Vector2(front.x, front.z)
		var threshold := Vector2(edge.x, edge.z)
		var approach := threshold + outward * 4
		while solid.grow(3.0).has_point(approach):
			approach += outward * 2
		var bounds := solid.expand(approach).grow(2.0)
		if not Field.RECT.encloses(bounds.grow(7)) or world._blocked(bounds, kind, plan) \
				or lots.any(func(other): return bounds.grow(10).intersects(other.bounds)):
			_reject(kind, "reservation")
			continue
		if not field.dry_lot(bounds) or not _level(field, bounds, y):
			_reject(kind, "water or relief")
			continue
		if kind == "cave" and not _vista(field, edge, city, world.sites + plan.buildings):
			_reject(kind, "sightline")
			continue
		return {"id": id, "kind": kind, "seed": detail, "frame": frame, "bounds": bounds,
				"solid": solid, "door": threshold, "at": approach, "attempt": attempt}
	return {}


func _reject(kind: String, reason: String) -> void:
	rejected[kind][reason] = rejected[kind].get(reason, 0) + 1


static func _level(field: Field, bounds: Rect2, y: float) -> bool:
	for j in 5:
		for i in 5:
			if absf(field.height(bounds.position + bounds.size * Vector2(i, j) / 4) - y) > 1.6:
				return false
	return true


func _vista(field: Field, lip: Vector3, city: Vector3, places: Array) -> bool:
	var eye := lip + Vector3.UP * 1.5
	var target: Vector3 = profile.corona_center
	var distance := eye.distance_to(target)
	if distance < profile.corona_radius or atan2(target.y - eye.y, Vector2(target.x - eye.x, target.z - eye.z).length()) \
			+ asin(profile.corona_radius / distance) > deg_to_rad(24.0):
		return false
	for point: Vector3 in [target - Vector3.UP * profile.corona_radius, profile.skyline[0]]:
		for i in range(1, ceili(eye.distance_to(point))):
			var sample := eye.move_toward(point, i)
			var at := Vector2(sample.x, sample.z)
			if field.height(at) >= sample.y - 0.4:
				return false
			# A ray can just miss a tower or a roof, yet still lose the city
			# outline behind a settlement. Reserve its projected width too.
			for place: Dictionary in places:
				if place.get("full_size", false) or place.kind == "ruins":
					continue
				var margin := lerpf(2.0, 12.0, minf(1, i / eye.distance_to(point)))
				if place.bounds.grow(margin).has_point(at):
					return false
			for lot in lots:
				if lot.bounds.grow(3).has_point(at) and sample.y < lot.frame.origin.y + profile.lots[lot.kind].height:
					return false
	return eye.distance_to(city) > 40


func connect_lots(world: RefCounted) -> bool:
	var routes = world.routes
	for site in lots:
		if not routes.access.has(site.id):
			return _fail(site.kind, "disconnected road at %s" % site.at)
		var start: Vector2 = routes.access[site.id]
		var line := PackedVector2Array([start])
		var count := ceili(start.distance_to(site.door) / 1.5)
		for i in range(1, count + 1):
			var p := start.lerp(site.door, float(i) / count)
			world.field.mark_road(line[-1], p, 1.25, true)
			line.append(p)
		routes.roads.append(line)
		if site.kind == "cave":
			routes.reservations.append(site.solid)
			canopy_clearance.append(site.bounds.grow(2.0))
		else:
			var yard: Rect2 = site.bounds.grow(2.0)
			routes.reservations.append(yard)
			# The paved approach already has a track mask. Protect the walls and steps.
			routes.meadow_masks[yard] = {"meadow": site.solid.grow(1.0)}
	# Keep tall cover out of the first stretch of the viewing corridor.
	var lip: Vector2 = cave.door
	var tower: Vector3 = profile.skyline[0]
	var towards := lip.direction_to(Vector2(tower.x, tower.z))
	for step in range(0, mini(NEAR_CLEARANCE, int(lip.distance_to(Vector2(tower.x, tower.z)))), 5):
		var at := lip + towards * step
		canopy_clearance.append(Rect2(at - Vector2.ONE * 5, Vector2.ONE * 10))
	# At the fork the low follow camera is still near the lip. Frame the
	# roofs under the spires, with one roof's width on either side.
	var eye := Vector3(lip.x, cave.frame.origin.y + 0.6, lip.y)
	var forward := Vector3(towards.x, 0, towards.y)
	_view_from_lip = Transform3D(Basis.looking_at(forward), eye).inverse()
	_roofline = AABB(_view_from_lip * tower, Vector3.ZERO)
	for point: Vector3 in profile.skyline:
		_roofline = _roofline.expand(_view_from_lip * point)
	_roofline.position -= Vector3(6, 9, 0)
	_roofline.size += Vector3(12, 9, 0)
	return true


## Beyond the existing near reservation, only reject crowns that overlap
## the projected roofs. The opening widens and rises towards the city.
func obscures_capital(pose: Transform3D, crown: AABB) -> bool:
	var local := _view_from_lip * pose
	var distance := -_roofline.position.z
	if -local.origin.z < NEAR_CLEARANCE or -local.origin.z >= distance:
		return false
	var box := local * crown
	var near := -box.end.z / distance
	var far := -box.position.z / distance
	return box.end.y >= _roofline.position.y * near and box.position.y <= _roofline.end.y * far \
			and box.end.x >= _roofline.position.x * far and box.position.x <= _roofline.end.x * far
