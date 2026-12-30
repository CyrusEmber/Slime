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
var _target_id := 0
var _target: RigidBody3D:
	get:
		return _bag.pickup_for(_target_id) if _target_id else null
	set(item):
		_target_id = item.entity if item else 0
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
	if not _family.player.accepts_actions():
		return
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
	if adult and adult.motor and not _family.crowd.detach(adult):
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
			and adult.global_position.distance_to(center) <= REACH and _clear(center, adult.global_position)


func can_take(item: RigidBody3D) -> bool:
	return not _family.player.controlled_resident and cargo.size() < CARGO_LIMIT and _bag.can_take_loose(item) and not item.collect_only and not item.delivery_pending \
			and _near(_family.player.body.body_center()) and _clear(adult.global_position, item.global_position)


func pickup(item: RigidBody3D) -> bool:
	if _family.player.controlled_resident:
		return false
	var center: Vector3 = _family.player.body.body_center()
	if item == null:
		return _near(center) and _bag.retrieve_last(cargo)
	return can_take(item) and _pack(item)


func _pack(item: RigidBody3D) -> bool:
	if not is_instance_valid(item) or item.collect_only or item.delivery_pending:
		return false
	if not _bag.pack_loose(item, cargo, CARGO_LIMIT):
		return false
	if item == _family.foraging.fruit:
		_family.foraging._picked()
	item.visible = true
	Sounds.play_at(_family, "pack_store", adult.position)
	_target = null
	return true


func unload() -> void:
	if not cargo.is_empty():
		_bag.drop_held(cargo[0], cargo, cargo[0].global_position)


func _clear(start: Vector3, end: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(start, end, PhysicsLayers.WORLD, [_family.player.body.body_rid()])
	return _family.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _ripe(item: Variant, checked := false) -> bool:
	return is_instance_valid(item) and item.kind == "berry" and item.freeze and not item.collect_only \
			and not item.delivery_pending and (checked or _bag.can_take_loose(item))


func _find_berry(center: Vector3, at := adult.global_position) -> RigidBody3D:
	var best: RigidBody3D
	var distance := SEARCH_RADIUS
	for item in _bag.food_candidates(center, SEARCH_RADIUS):
		if not _ripe(item, _bag.local_food):
			continue
		var d := center.distance_to(item.global_position)
		if d <= distance and _clear(center, item.global_position) and _clear(at, item.global_position):
			best = item
			distance = d
	return best


## Both motors use the same decision point. Sight and pickup use the
## current solved or committed center, never a model's last pose.
func travel_goal(child: Companion, center: Vector3, at: Vector3, delta: float) -> Vector3:
	if child != adult or not is_instance_valid(child) or not at.is_finite() or not center.is_finite():
		return Vector3.INF
	_cooldown = maxf(0.0, _cooldown - delta)
	_search -= delta
	var gathering: bool = not _threat.is_finite() and cargo.size() < CARGO_LIMIT and not _family.garden._at_original_den() \
			and not adult.oil_reaction.burning and _cooldown <= 0.0
	var target := _target
	if not gathering or not _ripe(target) or center.distance_to(target.global_position) > SEARCH_RADIUS:
		target = null
		if gathering and _search <= 0.0:
			target = _find_berry(center, at)
			_search = 0.25
		_target = target
	var offset := (at - center) * Vector3(1, 0, 1)
	var side := offset.normalized() if offset.length() > 0.1 else Vector3.LEFT
	var goal := center + side * clampf(offset.length(), 1.15, 1.45)
	# Only an alert guard can renew the approach on the next physics tick.
	if _threat.is_finite() and center.distance_to(_threat) < 3.0:
		goal = center + (_threat - center).normalized() * 1.15
	elif target:
		goal = target.global_position
		if at.distance_to(goal) <= 0.86 and _clear(at, goal) and _ripe(target):
			_pack(target)
	_threat = Vector3.INF
	return goal


func step(child: Companion, delta: float) -> void:
	if child != adult or not is_instance_valid(child):
		return
	var center: Vector3 = _family.player.body.body_center()
	var threatened := _threat.is_finite()
	var goal := travel_goal(child, center, child.global_position, delta)
	if not goal.is_finite() or child != adult:
		return
	var free := not threatened and not _target_id and cargo.is_empty() and _cooldown <= 0.0
	_move(center, goal, delta)
	if free and adult.global_position.distance_to(center) <= REACH:
		adult.greet_visitor(delta)
	if not adult.motor:
		_carry()


func evade(away: Vector3, delta: float) -> void:
	_target = null
	_threat = Vector3.INF
	_move(_family.player.body.body_center(), adult.position + away, delta)
	if not adult.motor:
		_carry()


func _carry() -> void:
	for i in cargo.size():
		var lateral := (i - (cargo.size() - 1) * 0.5) * 0.46
		cargo[i].global_position = adult._body.global_position + adult.basis.x * lateral \
				+ Vector3.UP * (adult._body.scale.y + cargo[i].radius * 0.68)


func _move(center: Vector3, goal: Vector3, delta: float) -> void:
	if adult.motor:
		_family.crowd.budget.submit_goal(adult.motor, goal, adult.ai.current)
		return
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
	if _family.player.controlled_resident or not _near(center) or adult.thermal.ai.current == &"flee_fire":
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
