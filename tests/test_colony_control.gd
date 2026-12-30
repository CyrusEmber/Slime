extends "res://tests/test_phase_three.gd"

const Snapshot := preload("res://scripts/slime_forms/survival_snapshot.gd")
const Objects := preload("res://scripts/world/world_object.gd")


func _run() -> void:
	var previous := OS.get_environment("SLIME_ECS_CROWD")
	OS.set_environment("SLIME_ECS_CROWD", "mixed")
	var route: Node3D = _start_at_den(null, "primitive").get_node("Islet").course
	var family: Node3D = route.colony
	var bag: Node3D = route.resources
	var player: Node3D = route.player_state
	var trip: RefCounted = family.outing
	var group: RefCounted = family.crowd
	var hud := route.get_node("InventoryHUD")
	await _ticks(45)
	var child: Node3D = family.add_resident(family._den)
	child.grow(1.2 - child.volume)
	var binding: Objects = Objects.lookup(child)
	var id := binding.entity
	var precision: int = player.body._slime.simulation_precision
	await _ticks(12)
	group.budget.full_body_distance = 0.0
	trip.cycle()
	await _ticks(55)
	_check("traveler", trip.adult == child and child.ai.current == &"Travel" and child.motor != null)
	print("approach=", child.global_position, " leader=", player.body.body_center(), " grid=", group.budget.ground.occupants.positions)
	if not child.motor:
		quit(1)
		return
	var actor: RefCounted = child.motor
	var original: Node3D = player.body
	_check("one_row", id == actor.handle and actor.body == null and group._store.count(group._query) == 1)
	group.budget.max_transitions_per_tick = 0
	_check("prepare", family.request_control(child) and not family.request_control(child))
	await _ticks(2)
	_check("denied", not player.controlled_resident and route.camera._target == original
			and not actor.body and original._slime.motion_input.uses_device() and player.accepts_actions())
	group.budget.max_transitions_per_tick = 2
	_check("cancel_preparation", family.request_control(child) and family.request_control(null) and not group.pending)
	_check("request_before_rebuild", family.request_control(child))
	player.rebuild_body()
	original = player.body
	await _ticks(3)
	_check("reject_replaced_source", not group.pending and not player.controlled_resident
			and original._slime.motion_input.uses_device())
	var own: Node3D = bag.add_item("berry", player.body.body_center())
	var other: Node3D = bag.add_item("grain", child.global_position)
	_check("separate_cargo", bag.collect_item(own) and trip.pickup(other))
	var key: String = other.object_key
	var owner_key: String = own.object_key
	var deferred: Node3D = bag.add_item("wood", player.body.body_center())
	deferred.freeze = true
	var old_pickup: Callable = bag.pickup_request(deferred)
	Input.action_press("move_right")
	_check("moving_request", family.request_control(child))
	await _ticks(6)
	_check("controlled", player.controlled_resident == child and actor.ready())
	if not player.controlled_resident:
		print("failed=", group.budget.failed_preparations, " support=", group.budget.ground.supported_center(id))
		quit(1)
		return
	var cage: Node3D = actor.body._slime
	var at: Vector3 = actor.body.body_center()
	await _ticks(22)
	Input.action_release("move_right")
	print("camera=", route.camera._target == actor.body, " volume=", hud._energy.value, "/", child.volume,
			" dist=", actor.body.body_center().distance_to(at), " load=", actor.load_kg, "/", other.mass,
			" precision=", cage.simulation_precision, "/", precision, " flags=", player.accepts_actions(),
			original._slime.motion_input.uses_device(), cage.motion_input.uses_device())
	_check("live_motor", route.camera._target == actor.body and hud._energy.value == roundi(child.volume * 100)
			and not player.accepts_actions() and not original._slime.motion_input.uses_device()
			and cage.motion_input.uses_device() and actor.body.body_center().distance_to(at) > 0.01
			and is_equal_approx(actor.load_kg, other.mass) and cage.simulation_precision == precision)
	await _press(&"cargo_eat")
	await _press(&"cargo_collect")
	_check("blocked_inventory", not trip.pickup(null) and trip.cargo == [other] and bag.carried == [own]
			and old_pickup.is_valid() and not old_pickup.call())
	var save := Snapshot.new(route)
	var data: Dictionary = JSON.parse_string(JSON.stringify(save.capture()))
	_check("owned_save", save.valid(data) and data.traveler == 0 and data.travel_cargo.size() == 1
			and data.carried.size() == 1 and data.children.size() == 1 and data.form == player.form_id
			and route._vector(data.children[0].at).distance_to(actor.body.body_center()) < 0.001)
	await _press(&"cargo_release")
	_check("controlled_release", trip.cargo.is_empty() and other in bag.loose and bag.carried == [own]
			and actor.load_kg == 0.0)
	var velocity: Vector3 = actor.body.body_velocity()
	_check("give_back", family.request_control(null) and actor.body._slime == cage and not cage.motion_input.uses_device()
			and actor.body.body_velocity() == velocity and route.camera._target == original
			and original._slime.motion_input.uses_device() and Objects.lookup(child) == binding)
	await _ticks(3)
	deferred.global_position = player.body.body_center()
	var fresh_pickup: Callable = bag.pickup_request(deferred)
	_check("expire_old_action", not old_pickup.call() and fresh_pickup.is_valid() and fresh_pickup.call()
			and bag.consume_items([deferred]))
	_check("resume", actor.goal.is_finite() and child.ai.current == &"Travel" and id == actor.handle)
	_check("reacquire", family.request_control(child))
	await _ticks(3)
	_check("reacquired", player.controlled_resident == child)
	family.residents.erase(child)
	family.home = null
	child.free()
	await _ticks(2)
	_check("return_on_removal", original._slime.motion_input.uses_device() and not player.controlled_resident
			and route.camera._target == original and not group._store.alive(id)
			and not is_instance_valid(cage) and trip.adult == null)
	current_scene.queue_free()
	await process_frame
	await process_frame
	var fresh: Node3D = _start_at_den().get_node("Islet").course
	await _ticks(8)
	Snapshot.new(fresh).restore(data)
	await _ticks(8)
	var traveler: RefCounted = fresh.colony.outing
	_check("original_roles", not fresh.player_state.controlled_resident and traveler.adult == fresh.colony.home
			and fresh.camera._target == fresh.player_state.body and traveler.cargo.size() == 1
			and traveler.cargo[0].object_key == key and fresh.resources.carried.size() == 1
			and fresh.resources.carried[0].object_key == owner_key and traveler.adult.motor != null)
	OS.set_environment("SLIME_ECS_CROWD", previous)
	quit(0 if _passed else 1)
