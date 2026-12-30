extends "res://tests/test_phase_three.gd"

const Objects := preload("res://scripts/world/world_object.gd")
const Foraging := preload("res://scripts/slime_forms/foraging.gd")

var field: Node3D
var fox: Node3D
var bag: Node3D
var route: Node3D
var _away: Vector3


func _start_hunt() -> void:
	seed(732)
	route = _start_at_den().get_node("Islet").course
	field = route.colony.foraging
	fox = field.animals.red_fox
	bag = route.resources
	_away = route.origin + Vector3(0, 0.65, -4.45)
	await _ticks(12)
	route.player_state.spawn("primitive", _away)


func _run() -> void:
	# The existing recipe alternates a late and an immediate outing. A
	# one-stride catch must not steal the uneaten berry or skip the cooldown.
	await _start_hunt()
	var fruit: Node3D = field.fruit
	var slot: Objects = field.rabbit_slot
	var handle := slot.entity
	var old: Objects = Objects.lookup(field._view._rabbit)
	var previous: WeakRef = weakref(field._view._rabbit)
	var coat_id: int = field._view._rabbit.get_instance_id()
	var surfaces = field._bag.terrain.weather.surfaces
	_check("late_start", field._wait > 0.0)
	for i in 600:
		await physics_frame
		if field._fox_rest > 0.0:
			break
	_check("late_catch", field._fox_rest > field._hunt.retry_s and field.rabbit == field.burrow
			and field._hide_time > 0.0 and field._view._rabbit == null)
	_check("burrow_survives_catch", previous.get_ref() == null and old.entity == 0
			and field.rabbit_brain == null and field.rabbit_lod == null and slot.query().entity == handle)
	_check("coat_released", not surfaces.moving.has(coat_id))
	_check("late_food", is_instance_valid(fruit) and field.fruit == fruit and bag.loose.count(fruit) == 1
			and field._bite == 0.0 and field._rabbit_food == null)
	var remaining: float = field._hide_time
	await _ticks(3)
	_check("burrow_clock", is_equal_approx(remaining - field._hide_time, 3.0 / 60.0)
			and field.rabbit_encounter == null and field._view._rabbit == null)
	await _burrow_paths(false)
	await _burrow_paths(true)
	_check("take_during_delay", bag.collect_item(fruit))
	field._hide_time = 0.1
	await _ticks(2)
	_check("no_stale_peek", field._view._rabbit == null and fruit in bag.carried)
	await _ticks(6)
	_check("new_coat", field._view._rabbit != null and surfaces.moving.has(field._view._rabbit.get_instance_id()))
	_check("stolen_food_stays_taken", field._rabbit_food != fruit and fruit in bag.carried)
	unload_current_scene()
	await _ticks(2)
	_check("burrow_released", not slot.valid())
	await _start_hunt()
	field._wait = 0.0
	await _natural_race()
	if not _passed:
		_case_done(1)
		return
	await _loose_food()
	await _pressure()
	await _three_way_race()
	_case_done(0 if _passed else 1)


## Replay the last half-second of a catch against the same live, unclaimed berry.
## No second colony, pickup, fox or automatic physics callback.
func _burrow_paths(stay: bool) -> void:
	var paths: Array[Foraging] = []
	for i in 3:
		var den := Foraging.new()
		field.add_child(den)
		den._bag = bag
		den._settings = field._settings
		den._hunt = field._hunt
		den._fox = fox
		den._rabbit_spec = field._rabbit_spec
		den.bush = field.bush
		den.burrow = field.burrow
		den.rabbit = den.burrow
		den.fruit = field.fruit
		den._hide_time = 0.5
		den.add_child(den._view)
		den._view.setup(den.burrow, field.leaf, den._rabbit_spec)
		den._register_burrow()
		den._attach_rabbit()
		paths.append(den)
	var host := paths[1]._view._rabbit
	var parts: Array[Node] = []
	for part in host.get_children():
		if part != paths[1].rabbit_brain and part != paths[1].rabbit_lod and part != paths[1].rabbit_encounter:
			parts.append(part)
			host.remove_child(part)
	paths[2]._release_rabbit()
	var matches := true
	var peeked := false
	var original := paths[0]
	for tick in 32:
		await physics_frame
		if tick == 2:
			for part in parts:
				host.add_child(part)
		var player := original.burrow if stay or tick < 2 else _away
		for den in paths:
			den.step_rabbit(1.0 / 60.0, player, tick % 2 == 0)
		if tick == 1:
			_check("offline_before_peek", not parts.is_empty() and paths[1].rabbit_brain.is_inside_tree()
					and host.find_children("*", "MeshInstance3D", true, false).is_empty() and not paths[2].rabbit_brain
					and paths[2].rabbit_slot.valid() and not original.fled)
		var pose := original._view._rabbit
		for den in paths:
			var view := den._view._rabbit
			matches = matches and den.rabbit == original.rabbit and den.fled == original.fled \
					and den._rabbit_food == original._rabbit_food and den._hide_time == original._hide_time \
					and den._can_hunt() == original._can_hunt() and den._view._cache.visible == (tick % 2 == 0)
			if pose.visible:
				matches = matches and view != null and view.visible and view.transform == pose.transform \
						and view.parts.head.transform == pose.parts.head.transform \
						and view.parts.ear_l.transform == pose.parts.ear_l.transform \
						and den.rabbit_encounter.is_in_group(&"human_visitors")
			else:
				matches = matches and (not view or not view.visible)
		peeked = peeked or (pose.visible and original.rabbit == original.burrow)
		if original._hide_time == 0.0:
			break
	_check("burrow_parity_%s" % stay, matches and peeked and original._hide_time == 0.0 and original.fled == stay
			and (original.rabbit == original.burrow) == stay
			and original._rabbit_food == (null if stay else field.fruit) and field.fruit in bag.loose)
	for den in paths:
		den.free()


func _natural_race() -> void:
	var berry: Node3D = field.fruit
	var pursuit := false
	var escape := false
	var sheltered := false
	var retry := false
	for i in 790:
		await physics_frame
		pursuit = pursuit or fox.ai.current == &"hunt"
		escape = escape or (pursuit and field.rabbit_ai.current == &"flee" and field._bite == 0.0)
		sheltered = sheltered or (escape and field.rabbit == field.burrow and field.fruit == berry
				and not field._view._rabbit.visible and field._fox_rest > 0.0)
		retry = retry or (sheltered and field._rabbit_food == berry and field._bite > 0.0)
		if field.fruit == null:
			break
	_check("predator", pursuit)
	_check("escape", escape and sheltered)
	_check("retry", retry and field.fruit == null and field._regrow > 29.0
			and (not is_instance_valid(berry) or berry.is_queued_for_deletion()))


func _loose_food() -> void:
	# Settled food shares the normal pickup list. Quest fruit and the reserve are closer.
	await _ticks(62)
	var axis: Vector3 = (field.bush - field.burrow).normalized()
	var drop: Node3D = bag.add_item("berry", field.burrow + axis * 1.65 + Vector3.UP * 0.16)
	var quest: Node3D = bag.add_item("berry", field.burrow + axis * 0.86 + Vector3.UP * 0.16)
	quest.delivery_pending = true
	var protected: Node3D = bag.add_item("berry", field.burrow + axis * 1.1 + Vector3.UP * 0.16)
	protected.collect_only = true
	field._wait = 2.5
	await _ticks(125)
	_check("settled", drop.sleeping and not drop.freeze)
	field._regrow = 0.02
	await _ticks(4)
	var crop: Node3D = field.fruit
	_check("nearer_food", field._rabbit_food == drop)
	await _ticks(132)
	_check("one_meal", not is_instance_valid(drop) and crop == field.fruit and crop in bag.loose
			and quest in bag.loose and protected in bag.loose)
	await _ticks(100)
	field._fox_rest = field._hunt.fed_s
	for i in 240:
		await physics_frame
		if field._bite > 0.0:
			break
	_check("real_bite", field._bite > 0.0 and field._rabbit_food == crop)
	_check("intercept", bag.collect_item(crop))
	await _ticks(3)
	_check("player_keeps", crop in bag.carried and field._bite == 0.0 and field._rabbit_food == null)


func _pressure() -> void:
	# Isolate contact, blocked sight and player priority on the same stretch of ground.
	var axis: Vector3 = (field.bush - field.burrow).normalized()
	field._regrow = 0.02
	await _ticks(3)
	var crop: Node3D = field.fruit
	var at: Vector3 = field.bush - axis * 0.45
	var wall := route.add_box("HuntWall", at - axis * 0.4 + Vector3.UP * 0.4,
			Vector3(0.08, 0.8, 1.0), Color.WHITE) as StaticBody3D
	await _ticks(3)
	field.rabbit = at
	fox.position = at - axis * 0.78
	field._fox_rest = 0.0
	field.step_animals(1.0 / 60.0, _away)
	_check("blocked", fox.ai.current != &"hunt" and field.rabbit == at)
	field._fox_rest = field._hunt.fed_s
	wall.queue_free()
	await _ticks(3)
	field._fox_rest = 0.0
	field.rabbit = at
	fox.position = at - axis * 0.78
	field.step_animals(1.0 / 60.0, fox.position + Vector3.BACK)
	_check("player_scared_fox", fox.ai.current == &"flee" and field.rabbit == at)
	field._wait = 0.0
	field._rabbit_food = crop
	field._bite = field._settings.bite_s * 0.5
	fox.position = at - axis * 0.82
	var slot: Objects = field.rabbit_slot
	var handle := slot.entity
	field.step_animals(1.0 / 60.0, _away)
	_check("catch", fox.ai.current == &"hunt" and field.rabbit == field.burrow
			and field._view._rabbit == null and field._hide_time > 0.0 and not field._locations.has("rabbit"))
	_check("no_theft", field.fruit == crop and bag.loose.count(crop) == 1
			and field._bite == 0.0 and field._rabbit_food == null)
	await _ticks(12)
	_check("fed", fox.ai.current != &"hunt" and field._fox_rest > field._hide_time and field.rabbit == field.burrow)
	field._hide_time = 0.48
	await _ticks(1)
	_check("still_offline", field._view._rabbit == null)
	await _ticks(1)
	var next: Objects = Objects.lookup(field._view._rabbit)
	_check("peek_rebind", next != null and next.entity == handle and slot.valid() and field._view._rabbit.visible)
	field._hide_time = 0.02
	await _ticks(4)
	_check("new_rabbit", field.rabbit != field.burrow and field._rabbit_food == crop
			and Objects.lookup(field._view._rabbit) == next)


func _three_way_race() -> void:
	# The rabbit has a head start. A new hunt buys the adult enough time to arrive.
	var crop: Node3D = field.fruit
	var family: Node3D = route.colony
	var adult: Node3D = family.add_resident(field.leaf)
	adult.grow(family.settings.initial_limit - adult.volume)
	field._fox_rest = 0.0
	var hunted := false
	var carried := false
	for i in 610:
		await physics_frame
		hunted = hunted or fox.ai.current == &"hunt"
		carried = carried or (is_instance_valid(crop) and field.cargo == crop and crop not in bag.loose)
		if field.reserve:
			break
	_check("one_delivery", hunted and carried and is_instance_valid(crop) and field.reserve == crop
			and field.cargo == null and field.fruit == null and bag.loose.count(crop) == 1)
