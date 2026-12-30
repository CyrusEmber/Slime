extends "res://tests/test_phase_three.gd"

const MotionInput := preload("res://scripts/slime/motion_input.gd")
const Schedule := preload("res://scripts/activity/schedule.gd")


class FoodDecision:
	var trip: RefCounted
	var center: Vector3
	var target: RigidBody3D
	var events := []

	func step(_delta: float) -> void:
		target = trip._find_berry(center)
		events.append("decision")


## Freeze both decisions before either claimant acts on the live entry.
func _run() -> void:
	var route: Node3D = _start_at_den(current_scene, "primitive").get_node("Islet").course
	var bag: Node3D = route.resources
	var family: Node3D = route.colony
	var trip: RefCounted = family.outing
	await _ticks(45)
	var member: Node3D = family.add_resident(family._den)
	member.grow(1.2 - member.volume)
	trip.cycle()
	_check("traveler", trip.adult == member)
	if not _passed:
		_case_done(1)
		return
	var center: Vector3 = route.player_state.body.body_center()
	var at := center + Vector3.UP * 0.05
	var fruit: RigidBody3D = bag.add_item("berry", bag.to_local(at))
	fruit.freeze = true
	var key: String = fruit.object_key
	var handle: int = fruit.entity
	var player_target: Node = bag._nearby(["berry"])
	var ai_target: Node3D = trip._find_berry(center)
	_check("same_fruit", player_target == fruit and ai_target == fruit)
	if ai_target:
		var sample := MotionInput.new(MotionInput.Source.GOAL)
		sample.follow(member.global_position, ai_target.global_position)
		var expected := (at - member.global_position).slide(Vector3.UP).normalized()
		_check("outing_goal", sample.direction.is_equal_approx(expected) and not expected.is_zero_approx())
	_check("companion_first", trip._pack(fruit) and not bag.collect_item(fruit)
			and fruit not in bag.loose and fruit not in bag.carried and trip.cargo == [fruit]
			and bag._nearby(["berry"]) != fruit and bag.pickup_entity(key) == handle)
	_check("transfer_to_player", bag.retrieve_last(trip.cargo) and trip.cargo.is_empty()
			and bag.carried.count(fruit) == 1 and not trip._pack(fruit))
	var other: RigidBody3D = bag.add_item("berry", bag.to_local(at))
	other.freeze = true
	_check("player_first", trip._find_berry(center) == other and bag.collect_item(other)
			and not trip._pack(other) and other not in bag.loose and bag.carried.count(other) == 1)
	var before: Array = bag.carried.duplicate()
	var storage := []
	_check("rejected_outputs", not bag.store_last(storage, 0) and storage.is_empty()
			and not bag.transform_cargo([other, other], "berry") and bag.carried == before
			and bag.pickup_entity(key) == handle)
	_check("clear_claims", bag.consume_items(before))
	var quiet := _observe(bag, trip, center, false)
	var watched := _observe(bag, trip, center, true)
	_check("observation_parity", quiet == watched)
	_checked_transfers(bag, member, at)
	_case_done(0 if _passed else 1)


func _checked_transfers(bag: Node3D, member: Node3D, at: Vector3) -> void:
	const Resources := preload("res://scripts/slime_forms/resources.gd")
	var item: RigidBody3D = bag.add_item("berry", bag.to_local(at))
	var old: int = item.entity
	bag.restore_identity(item, "claims/rebound")
	var current: int = item.entity
	var position: Vector3 = item.position
	_check("reject_old_generation", old != current and not bag.collect_item(item, old)
			and not bag.hold_loose(item, member, old) and not bag.consume_loose(item, old)
			and bag.is_loose(item) and item.position == position)
	var foreign := Node3D.new()
	root.add_child(foreign)
	var other_world := Resources.Activity.new()
	other_world.attach(foreign)
	var stranger := Resources.Pickup.new()
	foreign.add_child(stranger)
	stranger.assign_identity(other_world.entities, foreign, item.object_key)
	_check("reject_other_world", not bag.collect_item(stranger) and not bag.consume_loose(stranger)
			and not bag.hold_loose(item, foreign) and bag.pickup_entity(item.object_key) == current
			and other_world.entities.alive(stranger.entity))
	var carrier := Node3D.new()
	bag.add_child(carrier)
	var branch: RigidBody3D = bag.add_item("wood", bag.to_local(at))
	bag.set_branch(branch, true)
	_check("local_claim", bag.claim_wood(branch, carrier))
	carrier.reparent(foreign)
	_check("foreign_delivery", not bag.deliver_wood(branch, carrier, branch.entity)
			and bag.is_loose(branch) and not bag.can_take_loose(branch))
	_check("cleanup_only", bag.release_wood(branch, carrier, branch.entity)
			and not bag.claim_wood(branch, carrier) and bag.consume_loose(branch))
	foreign.free()
	var action: Callable = bag.pickup_request(item)
	item.global_position += Vector3.RIGHT * (bag.settings.reach_m + 1.0)
	_check("delayed_reach", action.is_valid() and not action.call() and bag.is_loose(item))
	item.position = position
	_check("one_holder", bag.hold_loose(item, member, current) and not bag.hold_loose(item, self)
			and not bag.drop_held(item, self, Vector3.ZERO) and not bag.return_held(item, self)
			and item.position == position and not bag.is_loose(item))
	_check("one_return", bag.return_held(item, member) and not bag.return_held(item, member)
			and bag.loose.back() == item and bag.loose.count(item) == 1)
	var storage := []
	_check("reject_full_storage", not bag.pack_loose(item, storage, 0)
			and storage.is_empty() and bag.is_loose(item) and item.visible)
	_check("expected_container", bag.pack_loose(item, storage, 1)
			and not bag.retrieve_last(storage.duplicate()) and storage == [item]
			and not bag.is_loose(item) and bag.retrieve_last(storage))
	var load_before: Dictionary = bag.inventory_summary()
	var roster: Array = bag.loose.duplicate()
	var keys: int = bag._pickup_index.handles.size()
	var limit: int = bag.settings.carry_slots
	bag.settings.carry_slots = 0
	var rewards := []
	_check("rollback_without_orphan", not bag.harvest_pod(at, func(): rewards.append(1)) and rewards.is_empty()
			and not bag.transform_cargo([item], "berry") and bag._pickup_index.handles.size() == keys
			and bag.loose == roster and bag.carried == [item] and not item.is_queued_for_deletion())
	bag.settings.carry_slots = limit
	_check("failed_recipe", not bag.transform_cargo([item], "missing_output")
			and bag.inventory_summary() == load_before and bag.consume_items([item]))
	var stored: RigidBody3D = bag.add_item("berry", bag.to_local(at))
	var selected: int = stored.entity
	_check("stored_meal", bag.pack_loose(stored, storage, 1))
	bag.restore_identity(stored, "claims/stored-replacement")
	_check("reject_rebound_storage", not bag.consume_stored(stored, storage, selected)
			and not bag.consume_stored(stored, storage.duplicate(), stored.entity)
			and storage == [stored] and not stored.is_queued_for_deletion())
	_check("consume_stored_once", bag.consume_stored(stored, storage, stored.entity)
			and storage.is_empty() and not bag.consume_stored(stored, storage, stored.entity))
	var wood: RigidBody3D = bag.add_item("wood", bag.to_local(at))
	bag.set_branch(wood, true)
	_check("wood_claim", bag.claim_wood(wood, member) and not bag.claim_wood(wood, bag))
	var second: RigidBody3D = bag.add_item("wood", bag.to_local(at + Vector3.RIGHT * 0.1))
	var backend: RefCounted = Resources.Queries.pickups
	for mode in [null, backend]:
		Resources.Queries.pickups = mode
		_check("skip_reserved", bag._nearby(["wood"]) == second)
		_check("authorized_release", not bag.release_wood(wood, bag, wood.entity)
				and not bag.release_wood(wood, member, old) and bag.release_wood(wood, member, wood.entity))
		_check("same_step_release", bag._nearby(["wood"]) == wood and bag.claim_wood(wood, member))
	Resources.Queries.pickups = backend
	_check("withdraw_second", bag.consume_loose(second))
	_check("exclusive_wetland_claim", not bag.collect_item(wood) and not bag.hold_loose(wood, self)
			and not bag.consume_loose(wood) and not bag.pack_loose(wood, storage, 1)
			and not bag.deliver_wood(wood, bag, wood.entity) and not bag.deliver_wood(wood, member, old)
			and bag.is_loose(wood)
			and wood.get_meta(&"wetland_carrier") == member.get_instance_id())
	var restorer := RefCounted.new()
	var prior: int = wood.entity
	_check("restore_claimed_wood", bag.hold_for_restore(wood, restorer) and not wood.has_meta(&"wetland_carrier"))
	bag.restore_identity(wood, "claims/wood")
	_check("old_carrier_rejected", bag.return_held(wood, restorer) and not bag.deliver_wood(wood, member, prior)
			and bag.loose.count(wood) == 1 and bag.claim_wood(wood, member))
	_check("one_wood_delivery", bag.deliver_wood(wood, member, wood.entity)
			and not bag.deliver_wood(wood, member, wood.entity)
			and not bag.is_loose(wood) and wood not in bag.branches and not wood.has_meta(&"wetland_carrier")
			and wood.collision_mask == 0 and wood.collision_layer == 0)
	wood.queue_free()


func _observe(bag: Node3D, trip: RefCounted, center: Vector3, watched: bool) -> Array:
	const STEP := 1.0 / 60.0
	var service: RefCounted = bag._activity
	var lod: Node = trip.adult.lod
	var decision := FoodDecision.new()
	decision.center = center
	decision.trip = trip
	var view := Schedule.View.new()
	view.tick = lod.last_tick + 1
	view.eye = center
	var item: RigidBody3D = bag.add_item("berry", bag.to_local(center + Vector3.UP * 0.05))
	item.freeze = true
	var inventory := func(_summary): decision.events.append("inventory")
	var swallowed := func(_at, _eaten): decision.events.append("swallowed")
	bag.inventory_changed.connect(inventory)
	bag.swallowed.connect(swallowed)
	service.watch(&"claims", watched)
	seed(2485)
	bag.prepare_pickup_lights(center)
	var grid: RefCounted = bag._pickup_index
	var row: int = grid.slot(item.handle)
	var before: Array = [grid.levels[row], grid.due_ticks[row], bag._sample_center,
			bag._pickup_light._lit.has(item.get_child(1)), bag._pickup_light._clock]
	var count: int = lod.decisions
	if watched:
		trip._find_berry(center + Vector3.RIGHT * 40.0)
		service.snapshot()
	if lod.begin(STEP, center, false, view):
		lod.decide(decision, STEP)
	_check("one_decision", decision.target == item and lod.decisions == count + 1
			and not lod.begin(STEP, center, false, view))
	_check("read_only_food", before == [grid.levels[row], grid.due_ticks[row], bag._sample_center,
			bag._pickup_light._lit.has(item.get_child(1)), bag._pickup_light._clock])
	_check("player_claim", bag._nearby(["berry"]) == item and bag.collect_item(item))
	if watched:
		_check("observed_once", service.snapshot().audit.routine.delivered == 1
				and service.audit.pickups.batches == 1 and trip._find_berry(center) != item)
	_check("claim_events", decision.events == ["decision", "inventory", "swallowed"]
			and not trip._pack(item) and bag.carried == [item] and item not in bag.loose)
	var trace := [before, decision.events, lod.level, lod.pose_due, lod.pose_delta, randi()]
	service.watch(&"claims", false)
	bag.inventory_changed.disconnect(inventory)
	bag.swallowed.disconnect(swallowed)
	_check("observation_closed", not service.audit and bag.consume_items([item]))
	return trace
