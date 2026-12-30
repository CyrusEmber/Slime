extends "res://tests/test_build_menu.gd"

const Snapshot := preload("res://scripts/slime_forms/survival_snapshot.gd")


func _run() -> void:
	seed(732)
	if current_scene:
		var course: Node3D = current_scene.get_node("Islet").course
		_check("empty_arrival", course.resources.carried.is_empty() and course.colony.residents.is_empty())
		course.player_state.volume_ratio = course.colony.settings.player_start_volume
	var route: Node3D = _start_at_den(current_scene, "primitive").get_node("Islet").course
	family = route.colony
	bag = route.resources
	var garden: Node3D = family.garden
	sites = garden.sites
	var field: Node3D = family.foraging
	await _ticks(16)
	for structure in ["gel_nest", "storage_sac"]:
		_give("gel")
		_check(structure, garden.build(structure))
	_give("fired_shell")
	family._use_bowl()
	_check("bowl", family.bowl_ready)
	var adult: Node3D = family.add_resident(family._den)
	adult.grow(family.settings.initial_limit - adult.volume)
	var baby: Node3D = family.add_resident(family._den)
	# Start the real late-rabbit round, shortening only the wait between crops.
	for i in 2:
		_check("picked", bag.collect_item(field.fruit))
		await _ticks(2)
		if i == 0:
			field._regrow = 0.02
			await _ticks(3)
	var away: Vector3 = route.origin + Vector3(0, 0.65, -4.45)
	route.player_state.spawn("primitive", away)
	await _ticks(108)
	_check("away", not family.at_den())
	var before: Array = bag.carried.duplicate()
	field._regrow = 0.02
	await _ticks(3)
	var fruit: Node3D = field.fruit
	_check("assigned_work", adult.ai.current == &"HomeWork" and baby.ai.current == &"Roam")
	var stored := false
	var served := false
	var deliveries := []
	garden.food_deposited.connect(func(item):
		deliveries.append(item.get_instance_id())
		_check("committed_before_notification", item not in garden.storage
				and not bag.consume_stored(item, garden.storage, item.entity))
	)
	var fruit_id := fruit.get_instance_id()
	var volume: float = baby.volume
	for i in 1080:
		await physics_frame
		if is_instance_valid(fruit) and fruit in garden.storage:
			stored = true
			_check("single_owner", fruit not in bag.loose and field.reserve == null and field.cargo == null)
			break
	_check("stored", stored)
	for i in 480:
		await physics_frame
		served = served or (family.bowl_full and garden.meal_kind == "berry")
		if baby.volume > volume:
			break
	_check("served_once", served and deliveries == [fruit_id] and garden.storage.is_empty())
	_check("growth", is_equal_approx(baby.volume, volume + family.settings.growth_per_berry))
	_check("meal_score", baby.ai.current == &"Eat")
	_check("independent", not family.at_den() and before == bag.carried and not family.bowl_full)
	if not _passed:
		_case_done(1)
		return
	await _interruptions(route, adult, baby)
	await _full_sac(route, adult, baby)
	await _teamwork(adult, baby)
	_case_done(0 if _passed else 1)


func _interruptions(route: Node3D, adult: Node3D, baby: Node3D) -> void:
	var garden: Node3D = family.garden
	var snapshot := Snapshot.new(route)
	_give("clay")
	_check("clay", bag.store_last(garden.storage, 3))
	_check("stock", bag.store_last(garden.storage, 3))
	var berry: Node3D = garden.storage.back()
	var at: float = baby.volume
	for i in 330:
		await physics_frame
		if berry.visible:
			break
	_check("carrying", berry.visible and family.care.courier == adult and not family.outing.eligible(adult))
	var data: Dictionary = snapshot.capture()
	_check("single_save", snapshot.valid(data) and data.den.items.size() == 2
			and not data.reserve and not data.returning)
	_check("player_first", bag.retrieve_last(garden.storage))
	await _ticks(4)
	_check("cancel", berry in bag.carried and not berry.visible and not family.bowl_full
			and baby.volume == at and garden.storage.size() == 1)
	_check("restock", bag.store_last(garden.storage, 3))
	for i in 220:
		await physics_frame
		if berry.visible:
			break
	_check("manual_meal", garden.pour())
	await _ticks(3)
	_check("food_kept", not berry.visible and berry in garden.storage and garden.storage[0].kind == "clay")
	baby.grow(family.settings.initial_limit - baby.volume)
	await _ticks(4)
	_check("all_grown", family.care.courier == null and garden.storage.size() == 2)
	_check("take_stock", bag.retrieve_last(garden.storage))


func _full_sac(route: Node3D, adult: Node3D, second: Node3D) -> void:
	var stock: Array = family.garden.storage
	var field: Node3D = family.foraging
	for i in 2:
		_give("clay")
		_check("last_slot", bag.store_last(stock, 3))
	route.player_state.spawn("primitive", route.player_state.checkpoint)
	if field.fruit == null:
		field._regrow = 0.02
	await _ticks(4)
	_check("full", stock.size() == 3 and field.can_gather() and family.care.picker == null)
	family.outing.cycle()
	_check("oldest_out", family.outing.adult == adult)
	_check("make_room", bag.retrieve_last(stock))
	await _ticks(2)
	_check("backup", family.care.picker == second and not family.care.assigned(adult))
	family.outing.cycle()
	family.outing.cycle()
	_check("both_home", family.outing.adult == null)
	_check("clear_clay", bag.retrieve_last(stock) and bag.consume_carried("clay", 2))


func _teamwork(adult: Node3D, second: Node3D) -> void:
	var garden: Node3D = family.garden
	var field: Node3D = family.foraging
	var baby: Node3D = family.add_resident(family._den)
	# Finish any manually supplied meal before the two adults receive new work.
	for i in 250:
		await physics_frame
		if not family.bowl_full and family.diner == null:
			break
	_check("restock_team", bag.store_last(garden.storage, 3))
	if field.fruit == null:
		field._regrow = 0.02
	await _ticks(4)
	var work: RefCounted = family.care
	_check("split_jobs", work.picker != null and work.courier != null and work.picker != work.courier
			and baby in family.nursery.group and adult not in family.nursery.group and second not in family.nursery.group)
	_check("adult_jobs", work.picker != null and work.courier != null and work.picker.adult and work.courier.adult)
