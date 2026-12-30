@tool
extends RefCounted

## Live koi publish a presentation snapshot here. Standalone actors simulate
## locally. Only the regional owner applies requests to live bodies.
const KOI_ACTIONS := ["school", "dart", "feed", "breach", "paused", "recover"]
const FOOD_REACH := 1.25
const SURFACE_TOLERANCE := 0.16
const CAPACITY_KG := 1.2
const REACH := 3.0
const CHARGE_S := 0.85
const STUN_S := 0.32
const SHELL_TOP := 0.18
const NEST_RADIUS := 4.0
const DECK_RADIUS := 0.49

var site: Dictionary
var species: String
var index: int
var origin: Vector3
var pos: Vector3
var yaw: float
var phase := 0.0
var clock := 0.0
var elapsed := 0.0
var action := ""
var rider := 0
var enabled := true
var events: Array[Dictionary] = []
var _focus := 0
var _flee := Vector3.ZERO
var _cooldown := 0.0
var _returning := false
var _dive_floor := 0.0
var _speed := 0.0
var _fed := false
var koi_store: SlimeECS
var koi_region := 0
var koi_id := 0
var koi_key: Dictionary[StringName, StringName]
var koi_pose_pending := true
var swan_id := 0
var swan_motion: SwanMotion


# Synchronous pose output shared by the swans of one region. The next
# movement reads only the previous native row, never this scratch buffer.
class SwanMotion:
	var store: SlimeECS
	var region: int
	var query: int
	var pose := [null, null, null]

	func _init(world: SlimeECS, owner: int, writer: int) -> void:
		store = world
		region = owner
		query = writer


func _init(record: Dictionary, member := 0) -> void:
	site = record
	species = site.species
	index = member
	origin = site.transform.origin
	yaw = site.transform.basis.get_euler().y
	pos = origin
	match species:
		"swan":
			pos += site.transform.basis.x * (member - 0.5) * 1.65
			action = "glide"
		"koi":
			pos += Vector3.RIGHT.rotated(Vector3.UP, member * TAU / 3) * 0.85
			action = "school"
		"pond_turtle":
			action = "paddle"
		"crystal_jellyfish":
			action = "drift"


func _enter(next: String) -> void:
	if action != next:
		action = next
		elapsed = 0.0


func _event(kind: String, target: int, impulse := Vector3.ZERO) -> void:
	events.append({"kind": kind, "target": target, "source": site.home, "impulse": impulse})


func _release() -> void:
	if rider:
		_event("release", rider)
	rider = 0


func owns_koi() -> bool:
	return koi_store != null and koi_store.alive(koi_id) and koi_store.read(koi_id, &"region") == koi_region


func interrupt() -> void:
	events.clear()
	_release()
	_focus = 0
	enabled = false
	if swan_motion:
		var motion := swan_motion
		if motion.store.read(swan_id, &"region", motion.query) == motion.region:
			motion.store.write(swan_id, &"LakeMotion.speed", 0.0, motion.query)
	else:
		_speed = 0.0
	_cooldown = 1.5
	_enter("recover")
	koi_pose_pending = true
	if owns_koi():
		koi_store.write(koi_id, koi_key.speed, 0.0)
		koi_store.write(koi_id, koi_key.cooldown, 1.5)
		koi_store.write(koi_id, koi_key.elapsed, elapsed)
		koi_store.write(koi_id, koi_key.action, KOI_ACTIONS.find("paused"))


func resume() -> void:
	if not enabled and owns_koi():
		koi_store.write(koi_id, koi_key.action, KOI_ACTIONS.find("recover"))
	enabled = true


## A display-only instance samples the requested clip without emitting events.
func present(motion: String, seconds: float) -> void:
	action = motion
	elapsed = fmod(seconds, 1.6)
	clock = seconds
	phase = seconds * TAU


func step(dt: float, targets: Array, visible: Callable, food := Vector3.INF, live_shell := false) -> void:
	events.clear()
	if not enabled:
		return
	clock += dt
	elapsed += dt
	_cooldown = maxf(0, _cooldown - dt)
	var before := pos
	match species:
		"swan":
			_swan(dt, targets)
			if swan_motion:
				return
		"koi":
			_koi(dt, targets, food)
		"pond_turtle":
			_turtle(dt, targets, live_shell)
		"crystal_jellyfish":
			_jelly(targets, visible)
	var travel := pos - before
	travel.y = 0
	if travel.length_squared() > 0.00000001:
		yaw = rotate_toward(yaw, atan2(travel.x, travel.z), 6.5 * dt)
		phase = fposmod(phase + travel.length() * (10.0 if species == "koi" else 6.0), TAU)


func _move(goal: Vector3, speed: float, dt: float) -> bool:
	if swan_motion:
		var motion := swan_motion
		if not motion.store.step_swan(motion.query, motion.region, swan_id, goal, speed, dt, motion.pose):
			interrupt()
			return false
		pos = motion.pose[0]
		yaw = motion.pose[1]
		phase = motion.pose[2]
	else:
		_speed = move_toward(_speed, speed, dt * 6.0)
		pos = pos.move_toward(goal, dt * _speed)
	return true


func _swan(dt: float, targets: Array) -> void:
	var closest := NEST_RADIUS
	var threat := {}
	for t in targets:
		var d: float = t.pos.distance_to(site.landing)
		if d < closest:
			closest = d
			threat = t
	if not threat.is_empty() and index == 0 and _cooldown <= 0:
		if _focus != threat.id or action not in ["warn", "peck"]:
			_focus = threat.id
			_enter("warn")
			elapsed = 0
		var goal: Vector3 = site.landing.move_toward(origin, clampf(closest, 0.9, 1.85))
		goal.y = origin.y
		if not _move(goal, 2.6, dt):
			return
		if action == "warn" and elapsed >= 0.55 and closest < 2.5 and pos.distance_to(threat.pos) < 1.55:
			_enter("peck")
		elif action == "peck" and elapsed >= 0.14:
			if closest < 2.5 and pos.distance_to(threat.pos) < 1.55:
				var away: Vector3 = (threat.pos - site.landing).slide(Vector3.UP).normalized()
				if away.is_zero_approx():
					away = -site.transform.basis.z
				_event("repel", _focus, away * 2.2 + Vector3.UP * 0.5)
			_cooldown = 1.6
			_enter("glide")
		return
	_focus = 0
	var cycle := fmod(clock + index * 0.5, 16.0)
	var goal: Vector3 = origin + site.transform.basis.x * (index - 0.5) * 1.65
	goal += site.transform.basis.z * sin(clock * 0.8) * 0.82
	if cycle > 13.0:
		_enter("flight")
		var f := (cycle - 13.0) / 3.0
		# Run across the surface before the first lift-producing stroke.
		goal.y += 0.95 * sin(PI * maxf(0.0, (f - 0.16) / 0.84))
		goal += site.transform.basis.z * (f - 0.5) * 1.5
		_move(goal, 2.1, dt)
	else:
		_enter("preen" if cycle > 11 else ("dabble" if cycle > 9 else "glide"))
		_move(goal, 0.75, dt)


func _koi(dt: float, targets: Array, food: Vector3) -> void:
	var radial := Vector3.RIGHT.rotated(Vector3.UP, index * TAU / 3)
	for t in targets:
		if t.pos.distance_to(origin) > 2.4 or action == "dart" or _cooldown > 0:
			continue
		if t.splash or (t.form != "water" and t.pos.distance_to(pos) < 0.95) or t.speed > 1.5:
			_flee = (radial + (pos - t.pos).slide(Vector3.UP).normalized() * 0.65).normalized()
			_event("scatter", t.id)
			_enter("dart")
			_fed = false
			break
	if action == "dart":
		if elapsed < 0.72:
			_move(origin + _flee * 1.72 + Vector3.DOWN * 0.22, 3.6, dt)
			return
		_cooldown = 1.0
	var goal := origin
	if food.is_finite() and food.distance_to(origin) < FOOD_REACH and absf(food.y - site.surface) < SURFACE_TOLERANCE:
		goal = food + radial * 0.42
		goal.y = site.surface - 0.17
		_enter("feed")
		if not _fed and pos.distance_to(goal) < 0.15:
			_event("feed", 0)
			_fed = true
	else:
		_fed = false
		goal += radial.rotated(Vector3.UP, clock * 0.88) * 0.84
		var jump := fmod(clock + index * 2.0, 12.0)
		if jump > 10.8:
			_enter("breach")
			goal.y += 0.9 * sin(PI * (jump - 10.8) / 1.2)
		else:
			_enter("school")
	_move(goal, 2.9 if action == "breach" else 1.18, dt)


func supporting() -> bool:
	return enabled and action in ["paddle", "crawl", "bask"]


func _on_shell(target: Dictionary) -> bool:
	var height: float = target.bottom - pos.y - SHELL_TOP
	return height >= -0.09 and height < 0.12 and not target.rising \
			and (target.pos - pos).slide(Vector3.UP).length() < DECK_RADIUS


func _turtle(dt: float, targets: Array, live_shell: bool) -> void:
	if action == "dive":
		pos.y = move_toward(pos.y, _dive_floor, dt * 1.1)
		if elapsed >= 1.35:
			_enter("surface")
		return
	if action == "surface" or action == "recover":
		pos.y = move_toward(pos.y, origin.y, dt * 0.82)
		if is_equal_approx(pos.y, origin.y):
			_enter("paddle")
		return
	var boarded := false
	for t in targets:
		if not supporting() or (rider and t.id != rider):
			continue
		var contact: bool = _on_shell(t) if live_shell else t.get("on_shell", false)
		if not contact:
			continue
		if t.mass > CAPACITY_KG:
			_release()
			var depth := _water_depth()
			_dive_floor = origin.y - minf(0.92, depth - 0.34)
			_enter("dive" if depth > 0.62 else "retract")
			return
		if not rider:
			rider = t.id
			_event("board", rider)
		boarded = true
		break
	if not boarded:
		_release()
	if action == "retract":
		if elapsed > 0.55:
			_returning = true
			_enter("slide")
		return
	if action == "bask":
		if elapsed > 2.0:
			_returning = true
			_enter("crawl")
		return
	var shore: Vector3 = site.landing
	var depth := _water_depth()
	var goal: Vector3 = origin if _returning else shore
	goal.y = pos.y
	if depth < 0.17:
		_enter("slide" if _returning else "crawl")
	else:
		_enter("paddle")
	if rider and not supporting():
		_release()
	_move(goal, 0.48 if action == "crawl" else 0.85, dt)
	pos.y = maxf(origin.y, origin.y - depth + 0.17)
	if pos.slide(Vector3.UP).distance_to(goal.slide(Vector3.UP)) < 0.03:
		if _returning:
			_returning = false
		else:
			_enter("bask")


func _water_depth() -> float:
	var axis: Vector3 = (origin - site.landing).slide(Vector3.UP)
	var distance := clampf((pos - site.landing).dot(axis.normalized()), 0.0, axis.length())
	var i := distance / 0.5
	return lerpf(site.depths[int(i)], site.depths[int(i) + 1], fmod(i, 1.0))


func _exposed(t: Dictionary, visible: Callable) -> bool:
	return t.pos.y < site.surface and t.pos.distance_to(pos) <= REACH and visible.call(pos, t.pos)


func _jelly(targets: Array, visible: Callable) -> void:
	if action == "charge":
		if elapsed >= CHARGE_S:
			_enter("discharge")
			var struck := {}
			for t in targets:
				if not struck.has(t.id) and _exposed(t, visible):
					struck[t.id] = true
					_event("interrupt", t.id)
		return
	if action == "discharge":
		if elapsed > 0.12:
			_enter("retract")
		return
	if action == "retract":
		if elapsed < 0.65:
			return
		_cooldown = 3.0
	_enter("drift" if sin(clock * 3.0) < 0 else "pulse")
	pos.y = origin.y + 0.25 * sin(clock * 1.5)
	if _cooldown == 0:
		for t in targets:
			if _exposed(t, visible):
				_enter("charge")
				break
