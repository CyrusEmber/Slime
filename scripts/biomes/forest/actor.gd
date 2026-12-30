@tool
extends CharacterBody3D

## The world supplies live targets and terrain once per physics tick. No deferred hits.
signal contact(action: String, target: Node)

const Pose := preload("res://assets/models/biomes/forest/pose.gd")
const Nut := preload("res://scripts/biomes/forest/nut.gd")
const ForestTree := preload("res://assets/models/biomes/forest/tree.gd")
const HOLD := &"forest_root_holder"

var species: String
var pose := Pose.new()
var action := "idle"
var elapsed := 0.0
var held: Node3D
var cargo: Nut
var _target: Node3D
var _line := Vector3.ZERO
var _destination := Vector3.INF
var _origin := Vector3.ZERO
var _ground: Callable
var _radius: float
var _reach := 0.0
var _support: ForestTree
var _landing := Vector3.ZERO


func build(id: String, recipe: Dictionary, placement: int, cache: Dictionary, ground: Callable) -> void:
	species = id
	set_collision_mask_value(3, true)
	_ground = ground
	_radius = recipe.radius
	var hull := SphereShape3D.new()
	hull.radius = _radius
	var shape := CollisionShape3D.new()
	shape.shape = hull
	shape.position.y = _radius + 0.035
	add_child(shape)
	add_child(pose)
	pose.build(id, recipe.stride, placement, cache)
	if id == "root_sprite":
		_enter("rooted")


func _enter(next: String) -> void:
	action = next
	elapsed = 0.0


func _exit_tree() -> void:
	interrupt()


func interrupt() -> void:
	if action in ["climb", "look_down", "leap", "descend"]:
		_destination = _landing
		_enter("fall")
	else:
		_enter("recover")
	if is_instance_valid(held):
		if held.tree_exiting.is_connected(interrupt):
			held.tree_exiting.disconnect(interrupt)
		if held.get_meta(HOLD, 0) == get_instance_id():
			held.remove_meta(HOLD)
	held = null
	if is_instance_valid(cargo):
		cargo.release(self)
	cargo = null
	_target = null
	_support = null
	_reach = 0.0
	_line = Vector3.ZERO


func _live(node: Variant) -> bool:
	return is_instance_valid(node) and node.is_inside_tree() and not node.is_queued_for_deletion()


func _point(node: Node3D) -> Vector3:
	return node.body_center() if node.has_method("body_center") else node.global_position


func _clear(node: Variant, limit: float) -> bool:
	if not _live(node):
		return false
	var from := global_position + Vector3.UP * 0.43
	var to := _point(node)
	if from.distance_to(to) > limit:
		return false
	var ray := PhysicsRayQueryParameters3D.create(from, to, collision_mask, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit.collider == node


func _direction(point: Vector3) -> Vector3:
	var offset := point - global_position
	offset.y = 0.0
	return offset.normalized()


func _face(dir: Vector3, dt: float) -> void:
	if not dir.is_zero_approx():
		rotation.y = rotate_toward(rotation.y, atan2(dir.x, dir.z), dt * 7.4)


func _walk(dir: Vector3, distance: float) -> KinematicCollision3D:
	var motion := dir * distance
	if _ground.is_valid():
		var next := global_position + motion
		var y: float = _ground.call(Vector2(next.x, next.z), _radius)
		if not is_finite(y) or absf(y - next.y) > 0.2:
			interrupt()
			return null
		motion.y = y - next.y
	return move_and_collide(motion)


func _push(node: Node3D, change: Vector3) -> void:
	if node is RigidBody3D:
		node.apply_central_impulse(change * node.mass)
	elif node is SoftBody3D:
		node.apply_central_impulse(change * node.total_mass)
	elif node is CharacterBody3D:
		node.velocity += change


func step(dt: float, sense: Dictionary) -> void:
	if not is_inside_tree():
		return
	var before := global_position
	var yaw := rotation.y
	elapsed += dt
	if action == "recover":
		if elapsed >= 0.85:
			_enter("rooted" if species == "root_sprite" else "idle")
	elif species == "red_squirrel":
		_squirrel(dt, sense)
	elif species == "wild_boar":
		_boar(dt, sense)
	elif species == "brown_bear":
		_bear(dt, sense)
	else:
		_sprite(dt, sense)
	var turn := angle_difference(yaw, rotation.y)
	pose.advance(dt, before, global_position, turn, rotation.y, action, _ground, _reach)


func _boar(dt: float, sense: Dictionary) -> void:
	var player: Node3D = sense.get("player")
	match action:
		"idle", "root":
			if _clear(player, 9.0):
				_target = player
				_enter("paw")
			elif action == "idle":
				_enter("root")
			elif elapsed > 1.1:
				var tuber: Node3D = sense.get("tuber")
				if _clear(tuber, 0.95):
					contact.emit("root", tuber)
				_enter("idle")
		"paw", "lower":
			if not _clear(_target, 10.0):
				interrupt()
				return
			var dir := _direction(_point(_target))
			_face(dir, dt)
			if action == "paw" and elapsed >= 0.48:
				_enter("lower")
			elif action == "lower" and elapsed >= 0.33 and dir.dot(basis.z) > 0.99:
				_line = dir
				_enter("charge")
		"charge":
			var hit := _walk(_line, dt * 7.5)
			if hit:
				var obstacle := hit.get_collider() as Node3D
				_enter("stagger")
				if obstacle is ForestTree:
					obstacle.impact()
				elif obstacle == _target:
					_push(obstacle, _line * 3.1)
				elif obstacle and obstacle.has_method("break_on_boar_impact"):
					obstacle.break_on_boar_impact()
				contact.emit("impact", obstacle)
			elif elapsed >= 1.45:
				_enter("skid")
		"skid":
			_walk(_line, dt * maxf(0, 3.5 - elapsed * 11))
			if elapsed >= 0.34:
				interrupt()
		"stagger":
			if elapsed >= 0.65:
				interrupt()


func _bear(dt: float, sense: Dictionary) -> void:
	var sweet: Node3D = sense.get("sweet")
	var player: Node3D = sense.get("player")
	if action != "swipe" and _clear(sweet, 6.0) and not sweet.get_meta(&"protected_item", false):
		if action != "dash" or _target != sweet:
			_target = sweet
			_enter("dash")
	elif action == "dash":
		interrupt()
		return
	elif action not in ["warn", "swipe"] and _clear(player, 2.3):
		_target = player
		_enter("warn")
	match action:
		"warn":
			if not _clear(_target, 2.45):
				interrupt()
				return
			_face(_direction(_point(_target)), dt)
			if elapsed >= 0.78:
				_line = _direction(_point(_target))
				_enter("swipe")
		"swipe":
			if elapsed >= 0.18:
				if _clear(_target, 2.0) and _line.dot(_direction(_point(_target))) > 0.56:
					_push(_target, _line * 3.6 + Vector3.UP * 1.1)
					contact.emit("swipe", _target)
				interrupt()
		"dash":
			var dir := _direction(_point(_target))
			_face(dir, dt)
			if global_position.distance_to(_point(_target)) <= 1.05:
				# A world pickup must be committed before contact observers run.
				var take: Callable = sense.get("take_sweet", Callable())
				if not sense.has("take_sweet") or (take.is_valid() and take.call(_target)):
					contact.emit("feed", _target)
				interrupt()
			elif elapsed > 3.0 or _walk(dir, 3.7 * dt):
				interrupt()
		"idle":
			_enter("sleep" if sense.get("shelter", false) else "walk")
		"walk":
			if elapsed > 1.4 or _walk(basis.z, dt * 0.72):
				_enter("sit")
		"sit", "sniff", "scratch", "sleep":
			if elapsed > 1.6:
				_enter({"sit": "sniff", "sniff": "scratch", "scratch": "idle", "sleep": "idle"}[action])


func _sprite(dt: float, sense: Dictionary) -> void:
	if action == "settle" or action == "flee":
		if elapsed >= 1.2:
			interrupt()
		elif action == "flee":
			_walk(_line, dt * 2.3)
		return
	var player: Node3D = sense.get("player")
	if sense.get("water", false) or sense.get("fire", false):
		interrupt()
		_line = -_direction(_point(player)) if _live(player) else -basis.z
		_enter("settle" if sense.get("water", false) else "flee")
		return
	if action == "rooted":
		if _clear(player, 4.5):
			_target = player
			_enter("blink")
		return
	if not _clear(_target, 2.25 if action in ["reach", "bind"] else 5.0):
		interrupt()
		return
	var dir := _direction(_point(_target))
	var distance := global_position.distance_to(_point(_target))
	_face(dir, dt)
	match action:
		"blink":
			if elapsed >= 0.14:
				_enter("uproot")
		"uproot":
			if elapsed >= 0.32:
				_enter("waddle")
		"waddle":
			if distance <= 1.85:
				_enter("reach")
			elif _walk(dir, dt * 1.5):
				interrupt()
		"reach":
			_reach = minf(distance, elapsed * 5.0)
			if elapsed >= 0.44:
				if _target.has_meta(HOLD) or distance > 1.95:
					interrupt()
					return
				held = _target
				held.set_meta(HOLD, get_instance_id())
				held.tree_exiting.connect(interrupt)
				_enter("bind")
				contact.emit("bind", held)
		"bind":
			if elapsed > 1.3 or held.get_meta(HOLD, 0) != get_instance_id():
				interrupt()
				return
			_reach = distance
			_push(held, -dir * dt * clampf((distance - 0.7) * 6.0, 0, 4.0))


func _squirrel(dt: float, sense: Dictionary) -> void:
	if action in ["carry", "dig", "eat"] and (not _live(cargo) or cargo.carrier != self):
		interrupt()
		return
	if action in ["climb", "look_down", "leap", "descend"] and not _live(_support):
		interrupt()
		return
	match action:
		"idle":
			var item: Nut = sense.get("nut")
			if _clear(item, 4.0) and item.state == Nut.State.LOOSE and not item.protected_item:
				if item.take(self):
					cargo = item
					_destination = sense.get("soil", Vector3.INF)
					_enter("carry" if _destination.is_finite() else "eat")
				else:
					var dir := _direction(item.global_position)
					_face(dir, dt)
					_walk(dir, dt * 1.1)
			elif _live(sense.get("tree")):
				_support = sense.tree
				if _support.supports.size() >= 2 and global_position.distance_to(_support.global_position) < 2:
					_landing = global_position
					_destination = _support.to_global(_support.supports[0])
					_enter("climb")
		"carry":
			var dir := _direction(_destination)
			_face(dir, dt)
			if global_position.distance_to(_destination) < 0.17:
				_enter("dig")
			elif elapsed > 6 or _walk(dir, dt * 1.1):
				interrupt()
		"dig":
			if elapsed >= 0.55:
				if sense.get("soil", Vector3.INF) == _destination and cargo.release(self, _destination):
					_enter("cache")
					contact.emit("cache", cargo)
					cargo = null
				else:
					interrupt()
		"cache":
			if elapsed >= 0.32:
				interrupt()
		"eat":
			if elapsed >= 0.8:
				cargo.state = Nut.State.EATEN
				cargo.carrier = null
				contact.emit("eat", cargo)
				cargo.queue_free()
				cargo = null
				interrupt()
		"climb":
			global_position = global_position.move_toward(_destination, dt * 1.5)
			if global_position.is_equal_approx(_destination):
				_enter("look_down")
		"look_down":
			if elapsed > 0.42:
				_origin = global_position
				_destination = _support.to_global(_support.supports[1])
				_enter("leap")
		"leap":
			var t := minf(1.0, elapsed / 0.68)
			global_position = _origin.lerp(_destination, t) + Vector3.UP * 3.2 * t * (1 - t)
			if t == 1.0:
				_destination = _landing
				_enter("descend")
		"descend", "fall":
			var speed := 1.7 if action == "descend" else minf(7.0, elapsed * 9.8)
			global_position = global_position.move_toward(_destination, dt * speed)
			if global_position.is_equal_approx(_destination):
				_support = null
				_enter("recover")
	if is_instance_valid(cargo):
		cargo.global_position = to_global(Vector3(0, 0.29, 0.26))
