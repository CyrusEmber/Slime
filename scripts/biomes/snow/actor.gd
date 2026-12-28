@tool
extends Node3D

## Contacts go back to the owning simulation. All points use the survey's world frame.
signal contact(species: String, action: String, target: Node3D)
signal released(passenger: Node3D, safe_point: Vector3)
signal changed(action: String)

const Model := preload("res://assets/models/biomes/snow/creature.gd")
const BASE := 0.5
const LIMIT := 1.15
const TIMES := {
	"listen": 0.45, "leap": 0.46, "dive": 0.21, "emerge": 0.28, "shake": 0.48, "curl": 0.35,
	"test": 0.42, "scrape": 0.42, "back_up": 0.36, "butt": 0.34, "spar": 0.39,
	"scent": 0.35, "growl": 0.35, "howl": 0.55, "pounce": 0.43, "retreat": 1.2,
	"shiver": 0.18, "hop": 0.25, "break": 0.4, "regroup": 0.5,
}

var species: String
var model: Model
var action := "idle"
var elapsed := 0.0
var radius := BASE
var rider: Node3D
var target: Node3D
var ground: Callable
var query: Callable
var lane: Array
var trail: Dictionary
var flank := 1.0
var _goal: Vector3
var _launch: Vector3
var _safe: Vector3
var _speed := 0.0
var _angle := 0.0
var _index := 0
var _lift := 0.0
var _slide := Vector3.ZERO
var _hit := false


func _init(id: String, spec: Dictionary, cache: Dictionary) -> void:
	species = id
	model = Model.new(id, spec, cache)
	add_child(model)
	if species == "snowball_spirit":
		model.ball(action, 0, radius, 0)


func _set_action(next: String) -> void:
	action = next
	elapsed = 0
	_hit = false
	if next in ["leap", "pounce"]:
		_launch = position
	if next == "idle":
		target = null
	changed.emit(next)


func _sample(p: Vector3) -> Dictionary:
	if query.is_valid():
		return query.call(p, self)
	return {}


func _clear(p: Vector3, snow := false) -> bool:
	var info := _sample(p)
	return p.is_finite() and info.get("supported", false) and not info.get("occupied", false) \
			and (not snow or info.get("surface") == "snow")


func mount(visitor: Node3D) -> bool:
	if is_instance_valid(rider) or not is_instance_valid(visitor) or visitor.has_meta(&"snow_mount"):
		return false
	if species == "ibex":
		if action not in ["idle", "test"]:
			return false
	elif species != "snowball_spirit" or action not in ["shiver", "hop", "curl", "roll", "collect"]:
		return false
	if visitor.position.distance_to(position) > 1.65 or not _clear(position):
		return false
	rider = visitor
	rider.set_meta(&"snow_mount", get_instance_id())
	_safe = position
	_carry()
	return true


func _carry() -> void:
	if not is_instance_valid(rider):
		return
	if not _clear(position):
		dismount()
		return
	if action != "leap" or _lift < 0.01:
		_safe = position
	var seat := 2 * radius if species == "snowball_spirit" else 0.84
	rider.position = position + Vector3.UP * (seat + _lift)


func dismount() -> void:
	if is_instance_valid(rider):
		var passenger := rider
		rider = null
		passenger.remove_meta(&"snow_mount")
		var landing := _safe
		var gap := radius + 0.55 if species == "snowball_spirit" else 1.05
		for direction in [basis.x, -basis.x, -basis.z, basis.z]:
			var point: Vector3 = _safe + direction * gap
			point.y = ground.call(Vector2(point.x, point.z), 0.4)
			if absf(point.y - _safe.y) <= 0.35 and _clear(point):
				landing = point
				break
		passenger.position = landing + Vector3.UP * 0.08
		released.emit(passenger, passenger.position)


func interrupt() -> void:
	dismount()
	target = null
	_speed = 0
	_slide = Vector3.ZERO
	_lift = 0
	_angle = 0
	radius = BASE
	_set_action("idle")
	if species == "snowball_spirit":
		model.ball(action, 0, radius, 0)


func _exit_tree() -> void:
	interrupt()


func hear(visitor: Node3D, hidden: bool, moving: bool) -> bool:
	if species != "arctic_fox" or action not in ["idle", "listen"] or not hidden or not moving:
		return false
	if not _clear(visitor.position, true):
		return false
	target = visitor
	_goal = visitor.position
	if action != "listen":
		_set_action("listen")
	return true


func probe_ledge(landing: Vector3) -> bool:
	if species != "ibex" or action != "idle" or not _clear(landing):
		return false
	if position.distance_to(landing) > 2.4:
		return false
	_goal = landing
	_set_action("test")
	return true


func challenge(other: Node3D) -> void:
	if species == "ibex" and action == "idle":
		target = other
		_goal = other.position
		_set_action("scrape")


func track(visitor: Node3D) -> void:
	if species == "snow_wolf" and action == "idle" and not _sample(position).get("flame", false):
		target = visitor
		_goal = visitor.position
		_set_action("scent")


func start_roll() -> bool:
	if species != "snowball_spirit" or action != "idle" or lane.is_empty():
		return false
	if not position.is_equal_approx(lane.front().at) or not _clear(position, true):
		return false
	_index = 1
	_speed = 2.0
	_angle = 0
	_set_action("shiver")
	return true


func _resolve(reach: float) -> void:
	if _hit or not is_instance_valid(target) or position.distance_to(target.position) > reach:
		return
	_hit = true
	contact.emit(species, action, target)


func _face(point: Vector3, delta: float) -> bool:
	var d := point - position
	if Vector2(d.x, d.z).length() < 0.001:
		return true
	var yaw := atan2(d.x, d.z)
	rotation.y = rotate_toward(rotation.y, yaw, 7.4 * delta)
	return absf(angle_difference(rotation.y, yaw)) < 0.25


func _walk(point: Vector3, speed: float, delta: float, reverse := false) -> void:
	var aligned := _face(point, delta)
	var direction := basis.z * (-1 if reverse else 1)
	var desired := direction * speed if aligned else Vector3.ZERO
	var ice: bool = _sample(position).get("surface") == "ice"
	_slide = _slide.move_toward(desired, (3.5 if ice else 13.0) * delta)
	var next := position + (_slide * delta).limit_length(position.distance_to(point))
	next.y = ground.call(Vector2(next.x, next.z), 0.04)
	if _clear(next):
		position = next
	else:
		_slide = Vector3.ZERO


func _jump(done: bool) -> void:
	var t := minf(1, elapsed / float(TIMES[action]))
	var next := _launch.lerp(_goal, t)
	if not _clear(next) or not _clear(_goal, species == "arctic_fox"):
		position = _launch
		_lift = 0
		_set_action("retreat" if species == "snow_wolf" else "idle")
		dismount()
		return
	position = next
	_lift = 0.55 * 4 * t * (1 - t)
	if done:
		match species:
			"arctic_fox": _set_action("dive")
			"ibex":
				_carry()
				dismount()
				_set_action("idle")
			"snow_wolf":
				_resolve(0.69)
				_set_action("retreat")


func _fox(delta: float, done: bool) -> void:
	if action in ["listen", "trot", "dive"] and not _clear(_goal, true):
		_set_action("emerge")
	match action:
		"listen":
			if _face(_goal, delta) and done:
				_set_action("trot")
		"trot":
			_walk(_goal, 1.5, delta)
			if position.distance_to(_goal) <= 1.0:
				_set_action("leap")
			elif elapsed > 4:
				_set_action("idle")
		"dive":
			if done:
				_resolve(0.5)
				_set_action("emerge")
		"emerge", "shake", "curl":
			if done:
				_set_action({"emerge": "shake", "shake": "curl", "curl": "idle"}[action])


func _ibex(delta: float, done: bool) -> void:
	match action:
		"test":
			if _face(_goal, delta) and done and _clear(_goal):
				_set_action("leap")
		"scrape":
			if _face(_goal, delta) and done:
				_set_action("back_up")
		"back_up":
			_walk(_goal, 0.75, delta, true)
			if done:
				_set_action("butt")
		"butt":
			_walk(_goal, 2.5, delta)
			if done:
				_resolve(1.05)
				_set_action("spar")
		"spar":
			if done:
				_set_action("idle")


func _wolf(delta: float, done: bool) -> void:
	if action == "retreat":
		var away := (position - _goal).normalized()
		if away.is_zero_approx():
			away = -basis.z
		_walk(position + away * 2.0, 2.2, delta)
		if done:
			_set_action("idle")
		return
	_goal = target.position
	var distance := position.distance_to(_goal)
	match action:
		"scent", "growl", "howl":
			if _face(_goal, delta) and done:
				_set_action({"scent": "stalk", "growl": "howl", "howl": "flank"}[action])
		"stalk":
			_walk(_goal, 1.55, delta)
			if distance < 3.5:
				_set_action("growl")
		"flank":
			var side := (_goal - position).cross(Vector3.UP).normalized()
			_walk(_goal + side * flank * 0.85, 2.35, delta)
			if distance <= 1.45 and _clear(_goal):
				_set_action("pounce")
	if elapsed > 6:
		_set_action("retreat")


func repel() -> void:
	if species == "snow_wolf" and action not in ["idle", "retreat"]:
		target = null
		_slide = Vector3.ZERO
		_set_action("retreat")


func _roll(delta: float, done: bool) -> void:
	if action in ["break", "regroup", "shiver", "hop", "curl"]:
		if done:
			if action == "regroup":
				radius = BASE
			_set_action({"break": "regroup", "regroup": "idle", "shiver": "hop",
					"hop": "curl", "curl": "roll"}[action])
		return
	if _index >= lane.size():
		dismount()
		_set_action("idle")
		return
	var end: Dictionary = lane[_index]
	var from: Vector3 = lane[_index - 1].at
	var downhill: Vector3 = end.at - from
	var slope := -downhill.normalized().y
	_speed = clampf(_speed + (9.8 * slope - 0.12) * delta, 1, 8)
	var next := position.move_toward(end.at, _speed * delta)
	if not _clear(next):
		interrupt()
		return
	var distance := next.distance_to(position)
	position = next
	rotation.y = atan2(downhill.x, downhill.z)
	_angle = fmod(_angle + distance / radius, TAU)
	var info := _sample(next)
	var key := Vector2i(floori(next.x), floori(next.z))
	var fresh: bool = info.get("surface") == "snow" and not trail.has(key)
	if info.get("heat", false):
		radius -= delta * 1.6
		if radius <= 0.24:
			_angle = 0
			_safe = position
			dismount()
			_set_action("break")
			return
	elif fresh:
		trail[key] = true
		radius = minf(LIMIT, radius + 0.055)
	var next_action := "collect" if fresh else "roll"
	if next_action != action:
		_set_action(next_action)
	if position.is_equal_approx(end.at):
		_index += 1


func advance(delta: float) -> void:
	var previous := position
	var yaw := rotation.y
	elapsed += delta
	var done := elapsed >= float(TIMES.get(action, INF))
	if action != "idle":
		if not _clear(position) and action not in ["break", "regroup"]:
			interrupt()
		elif action in ["leap", "pounce"]:
			_jump(done)
		elif species == "snowball_spirit":
			_roll(delta, done)
		elif species == "ibex":
			_ibex(delta, done)
		elif species == "arctic_fox":
			_fox(delta, done)
		elif is_instance_valid(target) or action == "retreat":
			_wolf(delta, done)
		else:
			interrupt()
	if species == "snowball_spirit":
		model.ball(action, elapsed, radius, _angle)
	else:
		_lift = move_toward(_lift, 0, 2.6 * delta) if action not in ["leap", "pounce"] else _lift
		model.pose(delta, previous, position, rotation.y, angle_difference(yaw, rotation.y),
				ground, action, elapsed, _lift)
	_carry()
