extends "res://tests/test_phase_three.gd"

const OilReaction := preload("res://scripts/slime_forms/oil_reaction.gd")


func _check_clocks(config: Dictionary) -> void:
	var first := OilReaction.new(config)
	var other := OilReaction.new(config)
	_check("meal", first.start_meal() and not first.start_meal())
	first.step(config.film_onset_s - 0.1)
	_check("internal", not first.ignite(Vector3.RIGHT) and other.start_meal())
	first.step(0.1)
	_check("independent", first.exposed() and not other.exposed())
	other.step(config.digestion_s)
	_check("safe", other.can_eat() and not other.ignite(Vector3.UP) and not other.scorched)
	first.step(config.digestion_s - first.elapsed - 0.1)
	_check("single_contact", first.ignite(Vector3.UP) and not first.ignite(Vector3.LEFT)
			and first.contact_local == Vector3.UP and not first.exposed())
	_check("late_burn", first.step(0.2) == 0.0 and not first.digesting and not first.start_meal())
	_check("catch_up", is_equal_approx(first.step(20.0), 0.08) and first.step(1.0) == 0.0
			and first.scorched and first.start_meal() and first.scorched)
	first.leave_primitive()
	first.step(config.film_onset_s)
	_check("spent", first.digesting and not first.exposed())


func _run() -> void:
	var entry := current_scene
	if entry:
		var course: Node3D = entry.get_node("Islet").course
		_check("unload_fire_berry", course.resources.consume_carried("berry", 1)
				and course.resources.carried.is_empty())
		var course_state: Node3D = course.player_state
		course_state.spawn("primitive", course_state.checkpoint)
	else:
		entry = _start_play()
	await _ticks(45)
	var route: Node3D = entry.get_node("Islet").course
	# This test advances the reaction manually at exact time boundaries.
	route.colony.heat_pass.set_physics_process(false)
	var bag: Node3D = route.resources
	var state: Node3D = route.player_state
	_check("full_volume", state.resize(1.0))
	var oil: OilReaction = bag.oil_reaction
	var config: Dictionary = route.catalog.oil_reaction
	_check_clocks(config)
	var center: Vector3 = state.body.body_center()
	var fruit: Node = bag.add_item(config.item_id, center)
	fruit.freeze = true
	fruit.collect_only = true
	var berry: Node = bag.add_item("berry", center)
	bag.collect_item(berry)
	await _ticks(3)
	_check("collect_only", bag.eat_target == berry and bag.collect_item(fruit))
	await _ticks(3)
	_check("stale", bag.eat_target == fruit and bag.exchange_space_item(fruit.get_instance_id(), 0)
			and not bag.eat_resource() and bag.carried.has(berry) and oil.can_eat())
	var storage := []
	_check("transport", bag.exchange_space_item(0, 0) and bag.store_last(storage, 1)
			and bag.retrieve_last(storage) and oil.can_eat())
	await _ticks(3)
	var updates := []
	bag.inventory_changed.connect(func(summary): updates.append(summary))
	var old_body: RID = state.body.body_rid()
	bag.settings.maximum_volume = 1.05
	var obstacle := StaticBody3D.new()
	obstacle.collision_layer = PhysicsLayers.SOLID_WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	obstacle.add_child(shape)
	obstacle.position = state.body.body_center()
	entry.add_child(obstacle)
	_check("blocked_growth", not bag.eat_resource() and oil.can_eat() and fruit in bag.carried
			and updates.is_empty() and state.body.body_rid() == old_body)
	obstacle.free()
	_check("growth", bag.eat_resource() and oil.digesting and updates.size() == 1
			and is_equal_approx(state.volume_ratio, 1.05) and bag.carried == [berry])
	await _ticks(4)
	_check("ordinary_cap", not bag.eat_resource() and bag.carried.has(berry))
	var second: Node = bag.add_item(config.item_id, state.body.body_center() + Vector3.UP * 0.3)
	second.freeze = true
	await _ticks(3)
	paused = true
	bag.step_oil(4.0)
	_check("pause", oil.elapsed == 0.0 and not bag.eat_resource())
	paused = false
	_check("old_sample", not bag.step_oil(config.film_onset_s, Vector3.LEFT, old_body) and oil.exposed())
	_check("busy", bag.eat_target == second and not bag.eat_resource() and second in bag.loose
			and oil.elapsed == config.film_onset_s)
	bag.step_oil(config.digestion_s)
	_check("full_meal", bag.eat_resource() and second not in bag.loose and state.volume_ratio == 1.05)
	_check("ignition", bag.step_oil(config.film_onset_s, Vector3.RIGHT, state.body.body_rid()))
	for i in 4:
		bag.step_oil(config.damage_tick_s, Vector3.LEFT, state.body.body_rid())
		await _ticks(4)
		_check("tick_%d" % i, is_equal_approx(state.volume_ratio, 1.05 - (i + 1) * config.loss_per_tick)
				and oil.contact_local == Vector3.RIGHT and oil.burning == (i < 3))
	_check("scorch", oil.scorched and oil.digesting and not oil.exposed())
	state.spawn("stone", state.checkpoint)
	await _ticks(4)
	_check("other_form", oil.scorched and oil.digesting)
	bag.take_damage(state.volume_ratio)
	await _ticks(4)
	_check("death", oil.can_eat() and not oil.scorched and berry in bag.loose
			and is_equal_approx(state.volume_ratio, 0.2))
	_case_done(0 if _passed else 1)
