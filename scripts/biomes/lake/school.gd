@tool
extends RefCounted

const Actor := preload("res://scripts/biomes/lake/actor.gd")
# The first cell is the entity. Paused rows have no cells to deliver.
enum Row { ID, POSITION, YAW, PHASE, CLOCK, ELAPSED, ACTION, SPEED, FLEE, COOLDOWN, FED, ORIGIN, SURFACE, MEMBER, STRIDE }

var _fish: Actor
var _events := {}


static func nearest(origin: Vector3, food: Array, meals: Dictionary) -> Vector3:
	var meal: Vector3 = meals.get(origin, Vector3.INF)
	var best := INF
	for point: Vector3 in food:
		var distance := point.distance_squared_to(origin)
		if distance < best:
			meal = point
			best = distance
	return meal


static func _valid(targets: Array, food: Array, meals: Dictionary) -> bool:
	if not food.is_empty() and not meals.is_empty():
		return false
	for t in targets:
		if not t is Dictionary or not t.get("pos") is Vector3 or not t.pos.is_finite() \
				or not t.get("id") is int or not t.get("splash") is bool \
				or not (t.get("form") is String or t.get("form") is StringName) \
				or not (t.get("speed") is float or t.get("speed") is int) or not is_finite(t.speed):
			return false
	for point in food:
		if not point is Vector3 or not point.is_finite():
			return false
	for origin in meals:
		if not origin is Vector3 or not origin.is_finite() or not meals[origin] is Vector3 or not meals[origin].is_finite():
			return false
	return true


## Use one private actor for the batch. No view or event is published until
## the store rechecks every handle, region, order and field before writing.
func step(store: SlimeECS, query: int, region: int, members: PackedInt64Array,
		dt: float, targets: Array, food: Array, meals := {}) -> Array:
	_events.clear()
	if not is_finite(dt) or dt < 0 or not _valid(targets, food, meals):
		return []
	var paused := Actor.KOI_ACTIONS.find("paused")
	var rows := store.school_rows(query, region, members, paused)
	if rows.is_empty():
		return []
	var active := false
	var school := Vector3.INF
	var meal := Vector3.INF
	for i in members.size():
		var base := i * Row.STRIDE
		if rows[base] == null:
			continue
		active = true
		if not _fish:
			_fish = Actor.new({"species": "koi", "transform": Transform3D.IDENTITY, "home": 0})
		var fish := _fish
		var action: int = rows[base + Row.ACTION]
		if action < 0 or action >= Actor.KOI_ACTIONS.size():
			return []
		fish.action = Actor.KOI_ACTIONS[action]
		fish.index = rows[base + Row.MEMBER]
		fish.origin = rows[base + Row.ORIGIN]
		fish.site.surface = rows[base + Row.SURFACE]
		fish.pos = rows[base + Row.POSITION]
		fish.yaw = rows[base + Row.YAW]
		fish.phase = rows[base + Row.PHASE]
		fish.clock = rows[base + Row.CLOCK]
		fish.elapsed = rows[base + Row.ELAPSED]
		fish._speed = rows[base + Row.SPEED]
		fish._flee = rows[base + Row.FLEE]
		fish._cooldown = rows[base + Row.COOLDOWN]
		fish._fed = bool(rows[base + Row.FED])
		if school != fish.origin:
			school = fish.origin
			meal = nearest(school, food, meals)
		fish.step(dt, targets, Callable(), meal)
		rows[base + Row.POSITION] = fish.pos
		rows[base + Row.YAW] = fish.yaw
		rows[base + Row.PHASE] = fish.phase
		rows[base + Row.CLOCK] = fish.clock
		rows[base + Row.ELAPSED] = fish.elapsed
		rows[base + Row.ACTION] = Actor.KOI_ACTIONS.find(fish.action)
		rows[base + Row.SPEED] = fish._speed
		rows[base + Row.FLEE] = fish._flee
		rows[base + Row.COOLDOWN] = fish._cooldown
		rows[base + Row.FED] = int(fish._fed)
		if not fish.events.is_empty():
			_events[base] = fish.events.duplicate()
	if active and store.school_rows(query, region, members, paused, rows).is_empty():
		_events.clear()
		return []
	return rows


## The validated row is also the pose snapshot. Only actual events need storage.
func deliver(actor: Actor, rows: Array, base: int) -> void:
	actor.events.clear()
	if not actor.enabled or rows[base] != actor.koi_id:
		return
	actor.pos = rows[base + Row.POSITION]
	actor.yaw = rows[base + Row.YAW]
	actor.phase = rows[base + Row.PHASE]
	actor.clock = rows[base + Row.CLOCK]
	actor.elapsed = rows[base + Row.ELAPSED]
	actor.action = Actor.KOI_ACTIONS[rows[base + Row.ACTION]]
	if _events.has(base):
		for event in _events[base]:
			event.source = actor.site.home
			actor.events.append(event)
		_events.erase(base)
