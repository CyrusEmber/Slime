extends "res://tests/den_probe.gd"


class Sea extends Node:
	var crest_preview := preload("res://scripts/environment/crest_preview.gd").new()
	var presentation_interval := 1
	var upper := 1.0
	var remote := true

	func surface_upper_bound() -> float:
		return upper

	func remote_floater(_body: RigidBody3D) -> bool:
		return remote


class Field extends Node:
	var sea := Sea.new()
	var level := 0.0

	func submit_body() -> void:
		pass


func _water() -> void:
	var field := Field.new()
	field.add_child(field.sea)
	root.add_child(field)
	var body := RigidBody3D.new()
	field.add_child(body)
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	body.add_child(shape)
	body.position.y = 2.0
	body.sleeping = true
	var motion := preload("res://scripts/environment/rigid_water_body.gd").new()
	motion.passive = true
	motion.configure(body, shape, {}, 1.0, 3.0, field)
	var preview := field.sea.crest_preview
	preview.ready = true
	var id := body.get_instance_id()
	field.sea.remote = false
	motion.pickup_touches_water()
	_check("near_probe", preview._requests.has(id))
	field.sea.remote = true
	motion.pickup_touches_water()
	_check("dry_rest", motion._resting and not preview._requests.has(id))
	field.sea.upper = 1.5
	motion.pickup_touches_water()
	_check("rising_water", not motion._resting and preview._requests.has(id))
	field.sea.upper = 1.0
	motion.pickup_touches_water()
	body.sleeping = false
	motion.pickup_touches_water()
	_check("moving_probe", not motion._resting and preview._requests.has(id))
	body.position.x = 3.0
	motion.pickup_touches_water()
	_check("probe_position", preview._requests[id].position == Vector2(3, 0))
	field.free()


func _probe(entry: Node) -> bool:
	_water()
	var route: Node3D = entry.get_node("Islet").course
	var full_detail := not has_meta(&"play_fixture") or DisplayServer.get_name() != "headless"
	_check("prop_detail", entry.get_node("Islet/PropLod").is_processing() == full_detail)
	_check("garden_detail", full_detail or not route.colony.garden._view.is_processing())
	_check("simulation_active", route.colony.is_physics_processing() and route.resources.is_physics_processing())
	var bag: Node3D = route.resources
	var crops: RefCounted = route.colony.garden.crops
	var plot: RefCounted = crops.plots.filter(func(p): return p.id == "fungi").front()
	var delta := 1.0 / 60.0
	crops.step(delta)
	var count: int = bag.loose.size()
	var original: Array = plot.items.duplicate()
	var changed: int = crops._dirty.committed
	for i in 2:
		var order: Array = bag.loose.duplicate()
		order.reverse()
		var moved := true
		for item in order:
			moved = bag.hold_loose(item, self) and bag.return_held(item, self) and moved
		_check("reorder_%d" % i, moved and bag.loose == order)
		crops._sync_seats()
	_check("unrelated", changed == crops._dirty.committed)
	crops._dirty.mark(plot.order)
	crops._dirty.mark(plot.order)
	crops._dirty.cancel(plot.order)
	crops._sync_seats()
	_check("undo", changed == crops._dirty.committed)
	var notified: int = crops._dirty.notifications
	for item in original:
		_check("take_for_swap", bag.consume_loose(item))
		var replacement: RigidBody3D = bag.add_item("stone", item.position)
		replacement.freeze = true
	if crops.notify_seats:
		_check("swap_notified", crops._dirty.pending() and crops._dirty.notifications == notified + original.size()
				and crops._last_loose.is_empty() and plot.items == original)
	crops.step(delta)
	_check("swap", bag.loose.size() == count and plot.items.is_empty() and plot.wait == plot.period)
	_check("coalesced", changed + 1 == crops._dirty.committed and plot.seats.is_empty())
	_ownership(crops)
	plot.wait = delta * 2.0
	plot.visual.hide()
	crops.step(delta)
	_check("still_growing", plot.items.is_empty() and is_equal_approx(plot.wait, delta))
	crops.step(delta)
	crops.step(delta)
	_check("ripe_once", plot.items.size() == original.size() and bag.loose.size() == count + original.size())
	var dropped: RigidBody3D = plot.items.front()
	dropped.freeze = false
	crops.step(delta)
	_check("detached", dropped in bag.loose and dropped not in plot.items)
	var nearby: Array = bag._light_candidates(dropped.global_position)
	_check("lit", dropped in nearby)
	dropped.position.x += 40.0
	_check("relocated", dropped in bag._light_candidates(dropped.global_position))
	var oil: Dictionary = route.colony.settings.oil_reaction
	var pair: RefCounted = crops.plots.filter(func(p): return p.id == oil.habitat_id).front()
	var fruit: Array = pair.items.duplicate()
	notified = crops._dirty.notifications
	_check("stale_harvest", not bag.hold_loose(fruit[0], self, fruit[1].entity)
			and crops._dirty.notifications == notified and not crops._dirty.pending())
	_check("first_harvest", bag.hold_loose(fruit[0], self))
	notified = crops._dirty.notifications
	_check("held_thaw", not bag.thaw_loose(fruit[0]) and fruit[0].freeze and crops._dirty.notifications == notified)
	crops.step(pair.period)
	_check("partial_harvest", pair.items == [fruit[1]] and pair.wait == 0.0 and not fruit[0]._seat)
	_check("final_harvest", bag.hold_loose(fruit[1], self))
	crops.step(0.0)
	_check("full_period", is_equal_approx(pair.wait, pair.period) and not fruit[1]._seat)
	crops.step(pair.period * 0.5)
	_check("regrowth", pair.items.is_empty())
	crops.step(pair.period * 0.5)
	_check("regrown_pair", pair.items.size() == 2 and pair.items[0] not in fruit and pair.items[1] not in fruit)
	crops._sync_seats()
	_ownership(crops)
	for item in fruit:
		item.queue_free()
	_mid_step_save(route, pair)
	_quota(crops, bag)
	_indexed_pickups(bag, route.player_state.body.body_center())
	_deadline_beds(route.colony, crops, bag)
	if RenderingServer.get_rendering_device():
		await _crop_visibility(crops, route.player_state.body.body_center())
	return _passed


func _mid_step_save(route: Node3D, plot: RefCounted) -> void:
	var crops: RefCounted = route.colony.garden.crops
	var bag: Node3D = route.resources
	var snapshot := preload("res://scripts/slime_forms/survival_snapshot.gd").new(route)
	var fruit: Array = plot.items.duplicate()
	var changed: int = crops._dirty.committed
	_check("thaw_first", bag.thaw_loose(fruit[0]) and snapshot._plot(plot).wait == 0.0)
	_check("thaw_last", bag.thaw_loose(fruit[1]) and not bag.thaw_loose(fruit[1]))
	var saved := snapshot._plot(plot)
	_check("save_after_thaw", saved.wait == plot.period and saved.duration == plot.period
			and plot.items == fruit and (not crops.notify_seats or crops._dirty.pending()))
	crops.step(plot.period)
	_check("thaw_commit", crops._dirty.committed == changed + 1 and plot.items.is_empty()
			and is_equal_approx(plot.wait, plot.period) and not crops._dirty.pending())
	for item in fruit:
		_check("detach_once", bag.is_loose(item) and not item._seat and bag.consume_loose(item))
	crops.step(plot.period)
	crops.step(0.0)
	_check("thaw_regrow", plot.items.size() == 2 and crops._dirty.committed == changed + 2)
	_ownership(crops)


func _quota(crops: RefCounted, bag: Node3D) -> void:
	var group: Dictionary = crops.quotas.front()
	var fixed := []
	for item in bag.loose:
		if item.kind == "berry" and item.freeze and group.sockets.has(item.position):
			fixed.append(item)
	_check("quota_loaded", fixed.size() == group.spots.size() and not fixed.is_empty())
	if fixed.is_empty():
		return
	var berry: RigidBody3D = fixed.front()
	var count: int = bag.loose.size()
	var committed: int = crops._dirty.committed
	_check("quota_thaw", bag.thaw_loose(berry))
	berry.position += Vector3.LEFT * 150.0
	group.wait = 0.0
	crops.step(0.0)
	_check("quota_remote", bag.loose.size() == count and group.wait == group.period)
	_check("quota_consume", bag.consume_loose(berry))
	group.wait = 0.0
	crops.step(0.0)
	_check("quota_replaced", bag.loose.size() == count and crops._dirty.committed == committed
			and bag.loose.back().kind == "berry" and group.sockets.has(bag.loose.back().position))


func _ownership(crops: RefCounted) -> void:
	var count := 0
	var valid := true
	for plot in crops.plots:
		count += plot.items.size()
		valid = valid and plot.seats.size() == plot.items.size()
		for slot in plot.seats:
			valid = valid and crops._owners[slot] == plot and crops._seated[slot] in plot.items
			valid = valid and crops._seated[slot]._seat == (plot if crops.notify_seats else null)
	_check("sockets", valid and crops._seated.size() == count and crops._owners.size() == count)


func _indexed_pickups(bag: Node3D, center: Vector3) -> void:
	var at := center + Vector3.UP * 0.05
	var a: RigidBody3D = bag.add_item("berry", at)
	var b: RigidBody3D = bag.add_item("berry", at)
	a.freeze = true
	b.freeze = true
	_check("tie", bag._nearby(["berry"]) == b and b in bag._light_candidates(center))
	var reach: float = bag.settings.reach_m
	bag.settings.reach_m = 0.01
	_check("light_only", bag._nearby(["berry"]) != b and b in bag._light_candidates(center))
	bag.settings.reach_m = reach
	_check("reach_restored", bag._nearby(["berry"]) == b)
	_check("hold_b", bag.hold_loose(b, self))
	_check("storage", bag._nearby(["berry"]) == a and b not in bag._light_candidates(center))
	_check("return_b", bag.return_held(b, self))
	b.global_position.x += 0.4
	_check("same_cell", bag._nearby(["berry"]) == a)
	var old: int = a.handle
	_check("withdraw_a", bag.hold_loose(a, self))
	a.free()
	_check("removed", bag._pickup_index.slot(old) < 0 and bag._nearby(["berry"]) == b)
	_check("withdraw_b", bag.hold_loose(b, self))
	b.free()


func _deadline_beds(family: Node3D, crops: RefCounted, bag: Node3D) -> void:
	var source: Dictionary = family.catalog.structures.mycelium_bed
	var at: Vector3 = family.garden._bed
	var first: RefCounted = crops.plant_plot(source, at, false)
	var second: RefCounted = crops.plant_plot(source, at + Vector3.RIGHT * 2, false)
	first.visual.hide()
	second.visual.hide()
	first.wait = 8.0
	second.wait = 8.0
	crops.step(2.0)
	crops.mill_culture = true
	crops.step(0.0)
	_check("rate_remaining", is_equal_approx(first.wait, 6.0) and first.items.is_empty())
	crops.step(2.99)
	_check("before_deadline", first.items.is_empty() and second.items.is_empty())
	crops.step(0.01)
	var count: int = first.items.size()
	_check("simultaneous", count > 0 and second.items.size() == count
			and bag.loose.find(first.items[0]) < bag.loose.find(second.items[0]))
	crops.step(4.0)
	_check("no_replay", first.items.size() == count and second.items.size() == count)
	var sample: Dictionary = bag.observe_environment()
	crops._sample = null
	crops._show_growth(first)
	_check("shared_environment", is_same(sample, crops._sample) and sample.is_read_only())
	print("ENV captures=", bag.environment.captures, " reuses=", bag.environment.reuses)


func _crop_visibility(crops: RefCounted, player: Vector3) -> void:
	var distant: RefCounted
	for candidate in crops.plots:
		if candidate.visual.has_node("Heads") and candidate.visual.global_position.distance_to(player) > 65:
			distant = candidate
			break
	_check("remote_crop", distant != null)
	if not distant:
		return
	var eye := Camera3D.new()
	root.add_child(eye)
	var target: Vector3 = distant.visual.global_position
	eye.position = target + Vector3.BACK * 85
	eye.look_at(eye.position + Vector3.BACK)
	eye.make_current()
	RenderingServer.render_loop_enabled = true
	crops._sample = null
	crops._show_growth(distant)
	for i in 5:
		await RenderingServer.frame_post_draw
	crops._sample = null
	var refresh: bool = crops._show_growth(distant)
	_check("hidden_crop", not refresh and distant.view_level == 3)
	eye.position = target + Vector3(0, 1, 2)
	eye.look_at(target)
	eye.make_current()
	crops._sample = null
	# Pick a non-due slot to isolate the immediate wake from routine growth.
	distant.phase = (61 - Engine.get_physics_frames() % 60) % 60
	refresh = crops._show_growth(distant)
	_check("wake_crop", refresh and distant.view_level == 0)
	eye.free()
