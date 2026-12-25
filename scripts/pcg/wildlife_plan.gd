extends RefCounted

## Each mixed pair owns a small home range. The atlas and runtime use the same survey.
const Plan := preload("res://scripts/pcg/valley_plan.gd")
const Field := Plan.Field
const TABLE := "res://data/valley_wildlife.json"
const RECIPES := "res://data/meadow_animals.json"
const RANGE := 4.5
const BUFFER := 0.32

var groups: Array[Dictionary] = []
var recipes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RECIPES))
var _plan: RefCounted
var _field: Field
var _blocked := {}


func build(plan: RefCounted, cells: Dictionary, plots: Dictionary) -> void:
	_plan = plan
	_field = plan.valley.field
	groups.clear()
	_blocked.clear()
	for cell: Node3D in cells.values():
		var cover := cell.get_node_or_null("Cover")
		if cover:
			for obstacle: Vector3 in cover.get_meta("wildlife_obstacles"):
				_block(Vector2(obstacle.x, obstacle.y), obstacle.z)
	for at: Vector2 in plots:
		_block(at, 0.95)
	for sample in plan.samples:
		if sample.asset in ["oak", "pine", "boulder", "fault", "palm"]:
			var pose: Transform3D = sample.transform
			_block(Vector2(pose.origin.x, pose.origin.z), pose.basis.get_scale().x)
	for rule: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(TABLE)):
		_survey(plan.valley, rule)


func _block(at: Vector2, radius: float) -> void:
	# Index inflated obstacles once, including those straddling a bin boundary.
	var span := Vector2.ONE * (radius + 1.0)
	var lo := Vector2i(((at - span) / 5.0).floor())
	var hi := Vector2i(((at + span) / 5.0).floor())
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var key := Vector2i(x, z)
			if not _blocked.has(key):
				_blocked[key] = []
			_blocked[key].append(Vector3(at.x, at.y, radius))


func ground(at: Vector2, radius: float) -> float:
	if not Field.RECT.grow(-1.0).has_point(at):
		return INF
	var y := _field.height(at)
	if y < _field.water_level + BUFFER or _field.grade(at) > 0.21 or _plan.masked(at):
		return INF
	for obstacle: Vector3 in _blocked.get(Vector2i((at / 5.0).floor()), []):
		if at.distance_to(Vector2(obstacle.x, obstacle.y)) < radius + obstacle.z:
			return INF
	return y


func _anchor(world: Plan, id: String) -> Vector2:
	if id == "landing":
		if world.mainland:
			return world.routes.access.get(world.mainland.cave.id, Vector2.INF)
		return world.routes.landing
	for site in world.sites:
		if site.kind == id:
			return site.at
	return Vector2.INF


func _survey(world: Plan, rule: Dictionary) -> void:
	var near := rule.has("near")
	var anchor := _anchor(world, rule.near) if near else Vector2.ZERO
	if not anchor.is_finite():
		return
	var rng := world.stream("wildlife/" + rule.id)
	var accepted := PackedInt32Array()
	for land: String in rule.land:
		accepted.append(Field.HABITATS.find(land))
	var prefer_high: bool = rule.get("prefer_high", false)
	var attempts := 4800 if prefer_high else 2400
	var elevation := BUFFER + _field.water_level
	var best := {}
	for i in attempts:
		var at: Vector2
		if near:
			var start := 6.0 if rule.near == "landing" else 18.0
			at = anchor + Vector2.from_angle(rng.randf() * TAU) * (start + 24.0 * i / attempts)
		elif rule.id == "bank":
			at = _field.lakes[i % 2] + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(16, 45)
		else:
			at = Field.ORIGIN + Vector2(rng.randf(), rng.randf()) * Field.WIDTH
		if not Field.RECT.grow(-3).has_point(at) or _field.habitat(at) not in accepted:
			continue
		if _field.height(at) < elevation:
			continue
		if groups.any(func(group): return at.distance_squared_to(group.at) < 26.0 * 26.0):
			continue
		var offset := Vector2.from_angle(rng.randf() * TAU) * 1.32
		var homes := {}
		for id: String in rule.pair:
			var point := at + offset
			offset = -offset
			var radius := float(recipes[id].radius)
			var y := ground(point, radius)
			if not is_finite(y) or _field.habitat(point) not in accepted or _field.grade(point) > 0.13:
				break
			# A clear step in all four directions keeps the pair out of narrow gaps.
			var clear := true
			for side in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				if not is_finite(ground(point + side * (radius + 0.35), radius)):
					clear = false
					break
			if not clear:
				break
			homes[id] = Vector3(point.x, y, point.y)
		if homes.size() == rule.pair.size():
			best = {"id": rule.id, "at": at, "homes": homes, "land": Field.HABITATS[_field.habitat(at)]}
			if not prefer_high:
				break
			elevation = _field.height(at)
	if not best.is_empty():
		groups.append(best)
