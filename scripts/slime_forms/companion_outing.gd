extends RefCounted

## One resident travels. Pickups stay in the world tree but have a single owner.
const Companion := preload("res://scripts/slime_forms/companion.gd")
const Sounds := preload("res://data/GameAudio.tres")
const CARGO_LIMIT := 1
const SEARCH_RADIUS := 2.5
const REACH := 2.2
const RECOVER := 8.0

var adult: Companion
var cargo: Array[RigidBody3D] = []
var _family: Node3D
var _bag: Node3D
var _target: RigidBody3D
var _search := 0.0
var _cooldown := 0.0
var _blocked := 0.0
var _threat := Vector3.INF


func setup(family: Node3D) -> void:
	_family = family
	_bag = family.resources
	_bag.outing = self
	_bag.died.connect(unload)


func eligible(child: Companion) -> bool:
	if not child.adult or child.oil_reaction.burning or child.thermal.ai.current == &"flee_fire" or _family.care.loaded(child):
		return false
	return child != _family.home or (_family.dinner_cargo.is_empty()
			and (_family.care.enabled or _family.foraging.cargo == null))


func cycle() -> void:
	if not _family.garden._at_original_den():
		_family._notify("Out of reach")
		return
	var next: Companion
	for child: Companion in _family.residents:
		if (not adult or child.birth_order > adult.birth_order) and eligible(child):
			next = child
			break
	if not adult and not next:
		_family._notify("No companion available")
		return
	unload()
	adult = next
	_target = null
	_threat = Vector3.INF
	_blocked = 0.0
	if adult == _family.home:
		_family._end_visit()
		_family.reunion = 0.0
	if not adult:
		_family._notify("Companions staying home")


func _near(center: Vector3) -> bool:
	return adult != null and not adult.oil_reaction.burning \
			and adult.position.distance_to(center) <= REACH and _clear(center, adult.position)


func can_take(item: RigidBody3D) -> bool:
	return cargo.size() < CARGO_LIMIT and not item.collect_only and not item.delivery_pending \
			and _near(_family.player.body.body_center()) and _clear(adult.position, item.global_position)


func pickup(item: RigidBody3D) -> bool:
	var center: Vector3 = _family.player.body.body_center()
	if item == null:
		return _near(center) and _bag.retrieve_last(cargo)
	return can_take(item) and _pack(item)


func _pack(item: RigidBody3D) -> bool:
	if cargo.size() >= CARGO_LIMIT or item not in _bag.loose or item.is_queued_for_deletion():
		return false
	if item.collect_only or item.delivery_pending:
		return false
	_bag.loose.erase(item)
	if item == _family.foraging.fruit:
		_family.foraging._picked()
	_bag._pack(item)
	item.visible = true
	cargo.append(item)
	Sounds.play_at(_family, "pack_store", adult.position)
	_target = null
	return true


func unload() -> void:
	for item in cargo:
		_bag._release(item, item.global_position, Vector3.ZERO)
	cargo.clear()


func _clear(start: Vector3, end: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(start, end, PhysicsLayers.WORLD, [_family.player.body.body_rid()])
	return _family.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _ripe(item: Variant) -> bool:
	return is_instance_valid(item) and item.kind == "berry" and item.freeze and not item.collect_only \
			and not item.delivery_pending and item in _bag.loose and not item.is_queued_for_deletion()


func _find_berry(center: Vector3) -> RigidBody3D:
	var best: RigidBody3D
	var distance := SEARCH_RADIUS
	for item in _bag.loose:
		if not _ripe(item):
			continue
		var d := center.distance_to(item.global_position)
		if d <= distance and _clear(center, item.global_position) and _clear(adult.position, item.global_position):
			best = item
			distance = d
	return best


func step(delta: float) -> void:
	var center: Vector3 = _family.player.body.body_center()
	_cooldown = maxf(0.0, _cooldown - delta)
	_search -= delta
	var gathering: bool = not _threat.is_finite() and cargo.size() < CARGO_LIMIT and not _family.garden._at_original_den() \
			and not adult.oil_reaction.burning and _cooldown <= 0.0
	if not gathering or not _ripe(_target) or center.distance_to(_target.global_position) > SEARCH_RADIUS:
		_target = null
	if gathering and _target == null and _search <= 0.0:
		_target = _find_berry(center)
		_search = 0.25
	var offset := (adult.position - center) * Vector3(1, 0, 1)
	var side := offset.normalized() if offset.length() > 0.1 else Vector3.LEFT
	var goal := center + side * clampf(offset.length(), 1.15, 1.45)
	# Only an alert guard can renew the approach on the next physics tick.
	if _threat.is_finite() and center.distance_to(_threat) < 3.0:
		goal = center + (_threat - center).normalized() * 1.15
	elif _target:
		goal = _target.global_position
		if adult.position.distance_to(goal) <= 0.86 and _clear(adult.position, goal):
			_pack(_target)
	var free := not _threat.is_finite() and not _target and cargo.is_empty() and _cooldown <= 0.0
	_threat = Vector3.INF
	_move(center, goal, delta)
	if free and adult.global_position.distance_to(center) <= REACH:
		adult.greet_visitor(delta)
	_carry()


func evade(away: Vector3, delta: float) -> void:
	_target = null
	_threat = Vector3.INF
	_move(_family.player.body.body_center(), adult.position + away, delta)
	_carry()


func _carry() -> void:
	for i in cargo.size():
		var lateral := (i - (cargo.size() - 1) * 0.5) * 0.46
		cargo[i].global_position = adult._body.global_position + adult.basis.x * lateral \
				+ Vector3.UP * (adult._body.scale.y + cargo[i].radius * 0.68)


func _move(center: Vector3, goal: Vector3, delta: float) -> void:
	var at := adult.global_position
	var next := adult.ground_step(at, goal, 5.2, delta)
	if not _clear(at, next + (goal - at).normalized() * 0.28):
		adult.locomotion.cancel()
		_target = null
		_blocked += delta
		next = at
	else:
		_blocked = 0.0
	# Use solid ground on decks and slopes. Stay level with a swimming parent.
	var ray := PhysicsRayQueryParameters3D.create(next + Vector3.UP * 0.35,
			next + Vector3.DOWN * 1.25, PhysicsLayers.WORLD, [_family.player.body.body_rid()])
	var hit: Dictionary = _family.get_world_3d().direct_space_state.intersect_ray(ray)
	var feet := next - Vector3.UP * adult._radius * 0.84
	adult.ground_y = -INF
	if not hit.is_empty() and hit.normal.y > 0.55:
		feet.y = hit.position.y
		adult.ground_y = feet.y
	if at.distance_to(center) > RECOVER or (_blocked > 1.2 and at.distance_to(center) > REACH):
		adult.ground_y = -INF
		adult.global_position = center
		adult.locomotion.cancel()
		adult.reset_physics_interpolation()
		_blocked = 0.0
		_target = null
		return
	var supported := feet + Vector3.UP * adult._radius * 0.84
	# A taller parent can keep the target above the actual resting height.
	if supported.is_equal_approx(at):
		adult.locomotion.cancel()
		adult.move_pose(at, at, delta)
	else:
		adult.move_pose(at.move_toward(supported, 5.2 * delta), goal, delta)


func assist(people: Array, center: Vector3) -> void:
	if not _near(center) or adult.thermal.ai.current == &"flee_fire":
		return
	var nearest: Area3D
	var distance := 4.5
	for person: Dictionary in people:
		var body: Area3D = person.body
		if person.state != "alert" or body.collision_layer == PhysicsLayers.NONE or not body.can_process():
			continue
		var point := body.global_position + Vector3.UP * 0.65
		var d := adult.position.distance_to(point)
		if d <= distance and center.distance_to(point) < 3.0 and _clear(adult.position, point):
			nearest = body
			distance = d
			_threat = point
	if nearest and distance <= 2.1 and _cooldown <= 0.0:
		var direction := (nearest.global_position - adult.position).normalized()
		adult.rotation.y = atan2(direction.x, direction.z)
		adult.bounce()
		nearest.impact_hit(1.0, direction)
		_cooldown = 2.0


func summary() -> String:
	if not adult:
		return ""
	return "\n" + tr("Companion #%d   ·   Cargo %d/%d") % [
			adult.birth_order + 1, cargo.size(), CARGO_LIMIT]
