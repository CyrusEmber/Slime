@tool
extends Node3D

const Model := preload("res://assets/models/biomes/wetland/creatures.gd")
const Parts := Model.P
const FROG_KG := 1.2
const REACH := 2.65
const RECOVERY := 1.6
const PILE_COUNT := 4

var home: Dictionary
var actor := Model.new()
var young: Array[Model] = []
var action := ""
var contacts := 0
var elapsed := 0.0
var duration := 1.0
var cooldown := 0.0
var held: Node3D
var pile: StaticBody3D
var deposits := 0
var _stick: Node3D
var _original_parent: Node
var _wood_entity := 0
var _flight: MeshInstance3D
var _aim: Vector3
var _latched := false
var _resolved := false
var _path := PackedVector3Array()
var _progress := 0.0
var _submerged := false
var _splash: Node3D
var _height: Callable
var _clear: Callable


func setup(record: Dictionary, recipe: Dictionary, height: Callable, clear: Callable) -> void:
	home = record
	_height = height
	_clear = clear
	add_child(actor)
	actor.transform = home.transform
	actor.build(home.species, recipe.stride)
	for p: Vector2 in home.route:
		_path.append(Vector3(p.x, _height.call(p), p.y))
	match home.species:
		"frog":
			_begin("call", 0.86)
		"mallard":
			for i in 2:
				var chick := Model.new()
				add_child(chick)
				chick.build("mallard", recipe.stride * 0.53, true)
				chick.transform = home.transform.scaled_local(Vector3.ONE * 0.53)
				chick.position += actor.basis.x * (0.26 if i else -0.26)
				young.append(chick)
			_splash = Parts.joint(self, "splash", Vector3.ZERO)
			_splash.visible = false
			for i in 8:
				Parts.shape(_splash, Vector3.ZERO, Vector3(0.045, 0.093, 0.045), "b3d9d6")
			_begin("peck", 0.82)
		"beaver":
			pile = StaticBody3D.new()
			pile.collision_layer = PhysicsLayers.SOLID_WORLD
			add_child(pile)
			_begin("slap", 0.68)
		"mud_creature":
			_flight = Parts.shape(self, Vector3.ZERO, Vector3.ONE * 0.19, Parts.MUD)
			_flight.visible = false
			_begin("flatten", 0.54)


func _begin(next: String, seconds: float) -> void:
	action = next
	elapsed = 0.0
	duration = seconds
	_resolved = false


func interrupt() -> void:
	_latched = false
	if actor.tongue:
		actor.tongue.visible = false
	if _splash:
		_splash.visible = false
	if _flight:
		_flight.visible = false
	if is_instance_valid(held):
		if held.has_meta(&"outdoor_wood"):
			if is_instance_valid(_original_parent):
				_original_parent.release_wood(held, self, _wood_entity)
		elif held.get_meta("wetland_carrier", 0) == get_instance_id():
			held.remove_meta("wetland_carrier")
	held = null
	_stick = null
	cooldown = RECOVERY
	_begin("recover", 0.42)


func _exit_tree() -> void:
	interrupt()


func _move(goal: Vector3, speed: float, delta: float) -> float:
	var diff := (goal - actor.position).slide(Vector3.UP)
	if diff.length() < 0.001:
		return 0.0
	var turn := angle_difference(actor.rotation.y, atan2(diff.x, diff.z))
	actor.rotation.y += clampf(turn, -delta * 9, delta * 9)
	if absf(turn) > PI / 2:
		return 0.0
	var next := actor.position.move_toward(actor.position + diff, speed * delta)
	if not _clear.call(actor.position, next):
		return 0.0
	var travelled := (next - actor.position).length()
	var ground: float = _height.call(Vector2(next.x, next.z))
	_submerged = ground < home.water - actor.height * 0.65
	next.y = maxf(ground, home.water - actor.height * 0.65)
	actor.position = next
	return travelled


## The integrator calls once per physics step. All points are in world metres.
func advance(delta: float, visitor: Dictionary, sticks: Array) -> void:
	var start := actor.position
	elapsed += delta
	cooldown = maxf(0.0, cooldown - delta)
	var target: Vector3 = visitor.center
	var distance := target.distance_to(actor.position)
	if action == "recover" and elapsed < duration:
		actor.pose(action, 0.0, 0.0, delta)
		return
	match home.species:
		"frog":
			_frog(delta, visitor, distance)
		"mallard":
			_mallard(delta, distance)
		"beaver":
			_beaver(delta, sticks)
		"mud_creature":
			_mud(visitor, distance, delta)
	var travel := (actor.position - start).slide(Vector3.UP).length()
	var line := actor.transform.affine_inverse() * target if _latched else Vector3.ZERO
	actor.pose(action, minf(1.0, elapsed / duration), travel, delta, line)


func _frog(delta: float, visitor: Dictionary, distance: float) -> void:
	if visitor.hot and distance < 4.0:
		if action != "dive":
			interrupt()
			_begin("dive", 0.68)
		_move(_path[2], 2.3, delta)
		return
	if action == "latch":
		if distance > REACH or distance < 0.38 or visitor.retreat or elapsed >= duration or not _clear.call(actor.position, visitor.center):
			interrupt()
			return
		if elapsed < 0.17:
			return
		if not _latched:
			contacts += 1
			_latched = true
		var kg: float = visitor.mass
		var share := kg / (FROG_KG + kg)
		var axis := (visitor.center as Vector3) - actor.position
		axis = axis.slide(Vector3.UP).normalized()
		var speed := minf(2.6, (distance - 0.38) / maxf(delta, 0.001))
		_move(visitor.center, speed * share, delta)
		visitor.pull.call(-axis * speed * (1.0 - share), delta)
	elif distance < REACH and distance > 0.38 and not visitor.retreat and cooldown == 0.0:
		actor.rotation.y = atan2(visitor.center.x - actor.position.x, visitor.center.z - actor.position.z)
		_begin("latch", 0.63)
	elif elapsed >= duration:
		match action:
			"call": _begin("blink", 0.19)
			"blink": _begin("crouch", 0.43)
			"crouch": _begin("leap", 0.55)
			"leap", "dive": _begin("swim", 1.9)
			_: _begin("call", 1.4)
	elif action == "leap":
		_move(_path[2], 3.9, delta)
	elif action == "swim":
		_move(_path[0], 1.2, delta)


func _mallard(delta: float, distance: float) -> void:
	if distance < 3.4 and action in ["peck", "dabble", "waddle"] and cooldown == 0:
		_begin("flap", 0.42)
		contacts += 1
		_progress = 0
	if _splash.visible:
		var t := clampf(elapsed / duration, 0.0, 1.0)
		for i in _splash.get_child_count():
			var offset := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8) * (0.09 + t * 0.38)
			offset.y = t * (1 - t) * (1.22 + sin(i) * 0.45)
			_splash.get_child(i).position = offset
		if t >= 1.0:
			_splash.visible = false
	if action == "flap" and elapsed >= duration:
		_begin("skim", 0.65)
	if action in ["skim", "lead", "paddle"] or (action == "waddle" and _progress > 0):
		var returning := action in ["paddle", "waddle"]
		_progress = move_toward(_progress, 0.0 if returning else _length(), delta * (0.93 if returning else 1.9))
		_follow(actor, _progress, 0.0, delta)
		for i in young.size():
			var lag := (i + 1) * 0.47
			_follow(young[i], clampf(_progress + (lag if returning else -lag), 0, _length()),
					0.23 if i else -0.23, delta)
		if action == "skim" and elapsed >= duration:
			_begin("lead", 2.0)
			_splash.position = actor.position
			_splash.position.y = home.water
			_splash.visible = true
		elif not returning and _progress >= _length() and distance > 5.0:
			_begin("paddle", 4.0)
		elif returning and _progress == 0.0:
			_begin("waddle", 0.6)
			cooldown = RECOVERY
	elif elapsed >= duration:
		_begin("dabble" if action == "peck" else "peck", 1.1)


func _length() -> float:
	var length := 0.0
	for i in range(1, _path.size()):
		length += (_path[i] - _path[i - 1]).slide(Vector3.UP).length()
	return length


func _follow(bird: Model, along: float, offset: float, delta: float) -> void:
	for i in range(1, _path.size()):
		var axis := (_path[i] - _path[i - 1]).slide(Vector3.UP)
		if along > axis.length() and i < _path.size() - 1:
			along -= axis.length()
			continue
		var point := _path[i - 1] + axis.normalized() * along + home.transform.basis.x * offset as Vector3
		var from := bird.position
		point = from.move_toward(Vector3(point.x, from.y, point.z), delta * 2.35)
		if not _clear.call(from, point):
			return
		var ground: float = _height.call(Vector2(point.x, point.z))
		point.y = maxf(ground, home.water - bird.height * bird.scale.y * 0.65)
		bird.position = point
		var diff := (point - from).slide(Vector3.UP)
		if diff.length() > 0.001:
			bird.rotation.y = lerp_angle(bird.rotation.y, atan2(diff.x, diff.z), minf(1, delta * 9))
		if bird == actor and action in ["paddle", "waddle"]:
			action = "paddle" if ground < home.water else "waddle"
		if bird != actor:
			bird.pose("paddle" if ground < home.water else "waddle", 0, diff.length(), delta)
		return


func _available(item: Node3D) -> bool:
	return is_instance_valid(item) and not item.is_queued_for_deletion() and item.is_inside_tree() and (
			item.get_meta("kind", "") == "stick" and not item.get_meta("protected", false)
			and not item.has_meta("wetland_carrier") and item.get_parent() != self and not item.get_parent() is StaticBody3D)


func _beaver(delta: float, sticks: Array) -> void:
	if home.pile_reason or deposits == PILE_COUNT:
		if action != "paddle" and elapsed >= duration:
			_begin("paddle", 1.5)
		elif action == "paddle":
			_move(_path[2], 1.0, delta)
		return
	var landing := _path[0].lerp(_path[2], 0.32 + deposits * 0.17)
	landing.y = home.water + 0.046
	if not _clear.call(_path[0], landing):
		interrupt()
		return
	if action in ["drag", "lay"]:
		if not is_instance_valid(held) or held.get_parent() != _original_parent or (
				held.is_queued_for_deletion() or held.get_meta("protected", false)
				or held.get_meta("wetland_carrier", 0) != get_instance_id()
				or (held.has_meta(&"outdoor_wood") and held.entity != _wood_entity)):
			interrupt()
			return
		_move(landing, 1.0, delta)
		held.global_position = actor.position + actor.basis.z * 0.32 + Vector3.UP * 0.22
		if (actor.position - landing).slide(Vector3.UP).length() > 0.29:
			return
		if action == "drag":
			_begin("lay", 0.56)
		elif elapsed >= 0.33:
			if held.has_meta(&"outdoor_wood"):
				if not _original_parent.deliver_wood(held, self, _wood_entity):
					interrupt()
					return
			else:
				held.remove_meta("wetland_carrier")
			held.reparent(pile)
			held.transform = Transform3D(home.transform.basis, landing)
			held.set_meta("protected", true)
			held = null
			deposits += 1
			contacts += 1
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(0.84, 0.12, 0.32)
			shape.shape = box
			shape.transform = Transform3D(home.transform.basis, landing)
			pile.add_child(shape)
			_begin("slap", 0.57)
		return
	if action == "slap" and elapsed < duration:
		return
	if not is_instance_valid(_stick) or not _available(_stick) or not sticks.has(_stick):
		_stick = null
		var best := 4.0
		for item in sticks:
			if not is_instance_valid(item) or not _available(item):
				continue
			var d: float = item.global_position.distance_to(actor.position)
			if d < best and _clear.call(actor.position, item.global_position):
				best = d
				_stick = item
		_begin("paddle", 1.2)
	if not _stick:
		if _submerged:
			_move(_path[0], 1.0, delta)
		return
	if _stick.global_position.distance_to(actor.position) > 0.55:
		_move(_stick.global_position, 1.2, delta)
		return
	if action != "gnaw":
		_begin("gnaw", 0.42)
	elif elapsed >= duration:
		if _stick.has_meta(&"outdoor_wood"):
			if not _stick.get_parent().claim_wood(_stick, self):
				interrupt()
				return
			_wood_entity = _stick.entity
		else:
			_stick.set_meta("wetland_carrier", get_instance_id())
		held = _stick
		_stick = null
		_original_parent = held.get_parent()
		_begin("drag", 1.0)


func _mud(visitor: Dictionary, distance: float, delta: float) -> void:
	if visitor.ice or visitor.hot:
		var reaction := "freeze" if visitor.ice else "crack"
		if action != reaction:
			interrupt()
			_begin(reaction, 0.8)
		return
	if action in ["freeze", "crack", "recover"]:
		_begin("reform", 0.62)
	elif action == "flatten":
		if distance <= 4.5:
			_begin("surface", 0.54)
	elif action in ["surface", "reform"]:
		if elapsed >= duration:
			_begin("lumber", 0.68)
	elif action == "lumber":
		if distance > 4.5 or actor.position.distance_to(_path[0]) > 2.6:
			_move(_path[0], 0.8, delta)
			if actor.position.distance_to(_path[0]) < 0.2:
				_begin("flatten", 0.5)
		elif elapsed >= duration and cooldown == 0:
			_aim = visitor.center
			_begin("smother" if distance < 1.1 else "lob", 0.98)
		elif distance > 1.1:
			_move(visitor.center, 0.48, delta)
	elif action in ["smother", "lob"]:
		var hand := actor.position + Vector3.UP * 0.76
		var t := clampf((elapsed - 0.31) / 0.46, 0, 1)
		if action == "lob" and not _resolved:
			_flight.visible = true
			_flight.position = hand.lerp(_aim, t) + Vector3.UP * 3.0 * t * (1.0 - t)
		if not _resolved and t >= 1.0:
			_resolved = true
			_flight.visible = false
			if _aim.distance_to(visitor.center) < 0.5 and _clear.call(hand, _aim):
				if visitor.coat.call():
					contacts += 1
		if elapsed >= duration:
			cooldown = RECOVERY
			_begin("reform", 0.66)
