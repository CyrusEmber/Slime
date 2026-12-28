extends "res://tests/test_phase_three.gd"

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
	_check("late_start", field._wait > 0.0)
	for i in 600:
		await physics_frame
		if field._fox_rest > 0.0:
			break
	_check("late_catch", field._fox_rest > field._hunt.retry_s and field.rabbit == field.burrow
			and field._hide_time > 0.0 and not field._view._rabbit.visible)
	_check("late_food", is_instance_valid(fruit) and field.fruit == fruit and bag.loose.count(fruit) == 1
			and field._bite == 0.0 and field._rabbit_food == null)
	unload_current_scene()
	await _ticks(2)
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
	field.step_animals(1.0 / 60.0, _away)
	_check("catch", fox.ai.current == &"hunt" and field.rabbit == field.burrow
			and not field._view._rabbit.visible and field._hide_time > 0.0 and not field._locations.has("rabbit"))
	_check("no_theft", field.fruit == crop and bag.loose.count(crop) == 1
			and field._bite == 0.0 and field._rabbit_food == null)
	await _ticks(12)
	_check("fed", fox.ai.current != &"hunt" and field._fox_rest > field._hide_time and field.rabbit == field.burrow)
	field._hide_time = 0.02
	await _ticks(4)
	_check("new_rabbit", field.rabbit != field.burrow and field._rabbit_food == crop)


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
