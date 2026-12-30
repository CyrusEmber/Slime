extends "res://tests/test_phase_three.gd"

## Fixed authored goals exercise the same movement work on all three routes.
## The normal game still invites only one resident. No population setting is changed.
const DT := 1.0 / 60.0
const Companion := preload("res://scripts/slime_forms/companion.gd")

var family: Node3D
var homes := PackedVector3Array()
var crowd: RefCounted
var harvest: Vector3
var trip: RefCounted
var player: Node3D
var mode := "mixed"
var count := 6


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg in ["production", "mixed", "full"]:
			mode = arg
		if arg.begins_with("count="):
			count = arg.trim_prefix("count=").to_int()
	if count < 3 or count > 32:
		quit(1)
		return
	OS.set_environment("SLIME_ECS_CROWD", mode)
	var start := Time.get_ticks_usec()
	var course: Node3D = _start_at_den(null, "primitive").get_node("Islet").course
	family = course.colony
	family.set_physics_process(false)
	player = course.player_state
	trip = family.outing
	crowd = family.crowd
	var fire: Node3D = family.campfire
	fire.restore(true, true)
	harvest = fire.warming
	player.spawn("primitive", fire.dinner + Vector3.UP * 0.58)
	var setup := Time.get_ticks_usec() - start
	await _ticks(48)
	var precision: int = player.body._slime.simulation_precision
	start = Time.get_ticks_usec()
	var ok := _populate()
	print("route=", mode, " setup_us=", setup, " registration_us=", Time.get_ticks_usec() - start,
			" count=", homes.size(), " homes=", hash(homes), " fire=", fire.global_position, " player=", player.body.body_center())
	if not ok:
		quit(1)
		return
	var callbacks := PackedInt64Array()
	var physics := PackedInt64Array()
	var frames := PackedInt64Array()
	var peak := 0
	var switches := 0
	var max_active := 1
	var prepared := 0
	var moved := 0
	var peak_prepared := 0
	var retreat := 0
	var mid := PackedVector3Array()
	await physics_frame
	for tick in range(-45, 120):
		var t := Time.get_ticks_usec()
		if not _step(tick):
			quit(1)
			return
		var callback := Time.get_ticks_usec() - t
		var changed: int = crowd.budget.switches if crowd else 0
		await process_frame
		var elapsed := Time.get_ticks_usec() - t
		await physics_frame
		var interval := Time.get_ticks_usec() - t
		if tick >= 0:
			callbacks.append(callback)
			physics.append(elapsed)
			frames.append(interval)
		if changed:
			switches += changed
			peak = maxi(peak, interval)
		if crowd:
			max_active = maxi(max_active, crowd.budget.full_count)
			prepared = 0
			for actor in crowd.budget._members:
				if actor.body and actor.last_switch == crowd.budget._tick:
					prepared += 1
			peak_prepared = maxi(peak_prepared, prepared)
		if tick == 59:
			for i in count:
				var at: Vector3 = family.residents[i].global_position
				mid.append(at)
				moved += int(at.distance_to(homes[i]) > 0.01)
	for i in count:
		var child: Companion = family.residents[i]
		var moved_back := mid[i].distance_to(child.global_position) > 0.01
		retreat += int(moved_back)
		if not moved_back:
			print("stopped=", i, " home=", homes[i], " at=", child.global_position, " volume=", child.volume,
					" support=", crowd.budget.ground.supported_center(child.motor.handle) if crowd else null,
					" speed=", child.motor.velocity if crowd else Vector3.ZERO, " nearby=", mid,
					" end=", crowd.budget.ground.occupants.positions if crowd else [], " full=", child.motor.body if crowd else null)
	print("route=", mode, " callback_us=", _tails(callbacks), " physics_us=", _tails(physics),
			" frame_us=", _tails(frames), " peak_us=", peak, " switches=", switches, " active_max=", max_active,
			" preparing=", peak_prepared, " overrun=", crowd.budget.peak_overrun if crowd else 0,
			" moved=", moved, " retreat=", retreat, " precision=", precision)
	_check("population", moved == count and retreat == count and player.body._slime.simulation_precision == precision
			and max_active == (1 if not crowd else (count + 1 if mode == "full" else 3))
			and (not crowd or crowd.budget.peak_overrun == 0))
	await _last_harvest()
	quit(0 if _passed else 1)


func _populate() -> bool:
	var space: PhysicsDirectSpaceState3D = family.get_world_3d().direct_space_state
	# Match the landing projection used at admission, including the packed
	# radius and the second ray's origin. Keep it outside timed movement.
	var support := preload("res://scripts/slime/ground_motion.gd").new(space, player.profiles.primitive, 1.0) if not crowd else null
	for i in count:
		var ring := 2.25 + floori(i / 8.0) * 1.45
		var at := harvest + Vector3.RIGHT.rotated(Vector3.UP, TAU * (i % 8 + 0.5) / 8) * ring
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2,
				at + Vector3.DOWN * 2, PhysicsLayers.WORLD))
		if hit.is_empty():
			print("gap=", i)
			return false
		var child: Companion = family.add_resident(hit.position)
		child.grow((1.2 if i % 2 else 1.45) - child.volume)
		child.ai.current = &"Travel"
		child.position.y += player.body_radius("primitive", child.volume) / hit.normal.y
		if support:
			var key := support.occupants.insert(null, child.global_position, player.body_radius("primitive", child.volume))
			var center := support.supported_center(key)
			if not center.is_finite():
				return false
			child.global_position = center
		if crowd and not crowd.attach(child):
			print("rejected=", i, " at=", child.position, " adult=", child.adult)
			return false
		homes.append(child.global_position)
	return true


func _step(tick: int) -> bool:
	if crowd:
		crowd.begin()
	var leader: Vector3 = player.body.body_center()
	for i in count:
		var child: Companion = family.residents[i]
		child.advance_hunger(DT)
		child.thermal.step(20.0, child.oil_reaction.burning, DT)
		trip.adult = child
		trip._move(leader, harvest if tick >= 0 and tick < 60 else homes[i], DT)
	trip.adult = family.home
	return not crowd or crowd.step(DT)


func _last_harvest() -> void:
	var bag: Node3D = family.resources
	var crops: RefCounted = family.garden.crops
	var source: Dictionary
	for habitat: Dictionary in family.catalog.habitats.values():
		if habitat.renewal == "shared_quota":
			source = habitat
			break
	var plot: RefCounted = crops.plant_plot(source, harvest, true)
	crops.step(0.0)
	while plot.items.size() > 1:
		if not bag.consume_loose(plot.items[-1]):
			_check("thin", false)
			return
		crops.step(0.0)
	var item: Node3D = plot.items[0]
	var handle: int = item.entity
	var center: Vector3 = player.body.body_center()
	var found: Node3D = trip._find_berry(center)
	_check("ordered_food", found == item and family.campfire.lit)
	if found != item:
		return
	# Let the real Travel branch acquire and pursue the retained item while
	# the remaining members converge. Commit the player's pickup first.
	if mode == "mixed":
		var target: Companion = family.home
		var pursued := false
		for tick in 30:
			crowd.begin()
			trip.adult = target
			center = player.body.body_center()
			target.advance_hunger(DT)
			target.thermal.step(20.0, target.oil_reaction.burning, DT)
			target.step_ai(DT, center)
			for i in range(1, count):
				var child: Companion = family.residents[i]
				child.advance_hunger(DT)
				child.thermal.step(20.0, child.oil_reaction.burning, DT)
				crowd.budget.submit_goal(child.motor, harvest, &"Travel")
			if not crowd.step(DT):
				_check("pursuit_step", false)
				return
			if target.ai.current == &"Travel" and trip._target == item and target.motor.goal == item.global_position:
				pursued = true
				break
			await physics_frame
		_check("live_pursuit", pursued)
	# A committed pickup invalidates the second observer's retained handle.
	_check("one_harvest", bag.collect_item(found, handle) and not trip._pack(item) and bag.carried.count(item) == 1)
	crops.step(0.0)
	if mode == "mixed":
		await physics_frame
		crowd.begin()
		trip.adult.step_ai(DT, player.body.body_center())
		_check("lost_claim", trip._target != item and trip.cargo.is_empty() and crowd.step(DT))
	var due: float = plot.deadline
	_check("empty_plot", plot.items.is_empty() and plot.wait > 0.0 and not bag.collect_item(item, handle)
			and due == plot.deadline)
	plot.visual.hide()
	crops.step(plot.wait / plot.rate + DT)
	var result: Array = plot.items.duplicate()
	crops.step(DT)
	_check("single_yield", result == plot.items and result.size() == plot.kinds.size() and item not in result)
	if crowd:
		var removed: Companion = family.residents.back()
		var member: RefCounted = removed.motor
		if not member:
			_check("retained_member", false)
			return
		var id: int = member.handle
		var cage: Node3D = member.body
		family.residents.erase(removed)
		removed.free()
		await physics_frame
		_check("removal", not is_instance_valid(cage) and not crowd._store.alive(id)
				and crowd.budget.ground.occupants.slot(id) == -1 and crowd._store.count(crowd._query) == count - 1)


func _tails(samples: PackedInt64Array) -> Array:
	samples.sort()
	return [samples[59], samples[113], samples[118]]
