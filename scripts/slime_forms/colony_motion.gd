extends RefCounted

## The existing resident owns the tree and the save row. Its physical
## binding may change independently of that scheduled actor.
const Budget := preload("res://scripts/slime_forms/physics_lod.gd")
const Handoff := preload("res://scripts/slime_forms/control_transfer.gd")
const Objects := Budget.Objects
const Companion := preload("res://scripts/slime_forms/companion.gd")
const INTENT := {&"direction": Vector3.ZERO}
const PHYSICS := {&"motor": 0, &"center": Vector3.ZERO, &"velocity": Vector3.ZERO}

var budget: Budget
var pending: Budget.Member
var _source: Objects
var _target: Objects
var _family: Node3D
var _player: Budget.Player
var _store: SlimeECS
var _query := 0
var _actors: Dictionary[int, Companion] = {}
var contacts: Dictionary[int, Budget.ExactContact] = {}


func setup(family: Node3D, limit: int, distance: float, transitions: int) -> bool:
	_family = family
	_player = family.player
	_store = Budget.Runtime.find(family).entities
	if not _store.define_group(&"SlimeMotionIntent", INTENT, 0, [&"agent"]) \
			or not _store.define_group(&"SlimePhysics", PHYSICS, 0, [&"SlimeMotionIntent"]):
		return false
	_query = _store.compile_query([&"SlimePhysics.center", &"SlimeMotionIntent.direction", &"SlimePhysics.velocity"])
	budget = Budget.new(_player, _player.profiles.primitive, 1.0, limit, distance, transitions, _player._water)
	budget.ground.over_water = family.resources._over_water
	return _query > 0


func attach(child: Companion) -> bool:
	var logical: Objects = Objects.lookup(child)
	if not logical or child.motor or not child.adult or child not in _family.residents:
		return false
	budget.sync_player()
	var actor := budget.add(logical, child.birth_order, child.global_position, 0.0, child.volume, child)
	if not actor:
		return false
	var landing := budget.ground.supported_center(actor.handle)
	if not landing.is_finite() or not _store.change(actor.handle, {
			&"SlimeMotionIntent": null, &"SlimePhysics.center": landing}, []):
		budget.remove(actor)
		return false
	budget.ground.occupants.relocate(actor.handle, landing)
	child.motor = actor
	child.global_position = landing
	_actors[actor.handle] = child
	return true


func retire(child: Companion) -> void:
	if child.motor:
		if child == _player.controlled_resident:
			give_back()
		if _family.outing.adult == child:
			_family.outing.adult = null
		detach(child, true)


func detach(child: Companion, exiting := false) -> bool:
	var actor: Budget.Member = child.motor
	if not actor or not budget.remove(actor, exiting):
		return false
	if pending == actor:
		_cancel_request()
	_actors.erase(actor.handle)
	contacts.erase(actor.handle)
	child.motor = null
	child._body.show()
	return not _store.alive(actor.handle) or _store.change(actor.handle, {}, [&"SlimePhysics", &"SlimeMotionIntent"])


func _cancel_request() -> void:
	pending = null
	_source = null
	_target = null


func _request_current() -> bool:
	return _source != null and _source == Objects.lookup(_player.body) and _source.valid(_player) \
			and pending.resident == _family.outing.adult and (_target == null or _target == pending.view) \
			and not _player.controlled_resident and not _family.preview and not _family.get_tree().has_group(&"open_game_menu")


func request(child: Companion) -> bool:
	if not child:
		return give_back()
	if child != _family.outing.adult or not child.motor or _player.controlled_resident or pending \
			or _family.preview or _family.get_tree().has_group(&"open_game_menu"):
		return false
	_source = Objects.lookup(_player.body)
	if not _source:
		return false
	pending = child.motor
	# A lightweight actor has no view until its requested promotion.
	_target = pending.view
	return true


func give_back() -> bool:
	if pending:
		_cancel_request()
		return true
	var child: Companion = _player.controlled_resident
	if not child or not child.motor or not Handoff.transfer(budget._world, child.motor.view, Objects.lookup(_player.body)):
		return false
	_focus(null)
	return true


func _focus(child: Companion) -> void:
	_family.outing._target = null
	_family.outing._threat = Vector3.INF
	_player.controlled_resident = child
	_player.action_epoch += 1
	_player.control_tick = Engine.get_physics_frames()
	if _family.resources.guard:
		_family.resources.guard.reset()
	_player.control_changed.emit()


func begin() -> void:
	var traveler: Companion = _family.outing.adult
	if traveler and not traveler.motor:
		attach(traveler)
	for child in _actors.values():
		var actor: Budget.Member = child.motor
		if actor.body:
			child.global_position = actor.body.body_center()
		if actor.volume != child.volume:
			if actor.controlled():
				give_back()
			budget.resize(actor, child.volume)


func step(delta: float) -> bool:
	if _actors.is_empty():
		contacts.clear()
		return true
	var trip: RefCounted = _family.outing
	if trip.adult and trip.adult.motor:
		var traveler: Budget.Member = trip.adult.motor
		var mass: float = trip.cargo[0].mass if not trip.cargo.is_empty() else 0.0
		if traveler.load_kg != mass:
			traveler.load_kg = mass
			if traveler.body:
				traveler.body.set_cargo_load(mass)
	if pending and not _request_current():
		_cancel_request()
	var request_id := pending.handle if pending else 0
	var failed := budget.failed_preparations
	budget.ground.swim_height = _player.body.body_center().y if _family.resources.touches_water(_player.body) else -INF
	var ok := budget.step(delta, request_id, contacts)
	contacts.clear()
	if not ok:
		_cancel_request()
		return false
	if pending:
		if not _request_current():
			_cancel_request()
		elif pending.ready():
			var child: Companion = pending.resident
			var acquired := Handoff.transfer(budget._world, _source, pending.view)
			_cancel_request()
			if acquired:
				_focus(child)
		elif budget.failed_preparations > failed or budget.max_transitions_per_tick == 0:
			_cancel_request()
	if not _publish():
		return false
	for batch in _store.project(_query):
		var columns: Dictionary = batch.columns
		for i in batch.ids.size():
			var child := _actors.get(batch.ids[i]) as Companion
			if not child:
				continue
			var at: Vector3 = columns[&"SlimePhysics.center"][i]
			child._body.visible = not child.motor.body
			if child.motor.body:
				child.global_position = at
				child.rotation.y = child.motor.heading
			else:
				var velocity: Vector3 = columns[&"SlimePhysics.velocity"][i]
				child.locomotion.speed = velocity.length()
				child.move_pose(_family.to_local(at),
						child.position + columns[&"SlimeMotionIntent.direction"][i], delta)
	if trip.adult and trip.adult.motor:
		trip._carry()
	return true


## Emit one column per group, independent of the number of actors.
func _publish() -> bool:
	var ids := PackedInt64Array()
	var centers := PackedVector3Array()
	var velocities := PackedVector3Array()
	var directions := PackedVector3Array()
	for actor in budget._members:
		var at := budget.center(actor)
		ids.append(actor.handle)
		centers.append(at)
		velocities.append(actor.velocity)
		var direction := (actor.goal - at).slide(Vector3.UP).normalized() if actor.goal.is_finite() else Vector3.ZERO
		if actor.body:
			direction = actor.body._slime.motion_input.direction
		directions.append(direction)
	return _store.write_many(ids, &"SlimeMotionIntent.direction", directions) \
			and _store.write_many(ids, &"SlimePhysics.center", centers) \
			and _store.write_many(ids, &"SlimePhysics.velocity", velocities)
