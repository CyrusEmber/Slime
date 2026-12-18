extends "res://tests/test_phase_three.gd"

const HeatField := preload("res://scripts/slime_forms/heat_field.gd")


class Flame extends Node3D:
	func emit_heat(field: HeatField) -> void:
		field.add_segment(global_position, global_position, 0.25, field.settings.injury_threshold, self)


class Target extends Node3D:
	var exposure := HeatField.Exposure.new()
	var loss := 0.0
	var power := 0.0

	func sample_heat(field: HeatField, delta: float) -> void:
		field.sample(self, global_position, 0.1)
		power = field.power
		loss += exposure.step(delta, power, field.settings)


func _run() -> void:
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	await _ticks(10)
	var route: Node3D = entry.get_node("Islet").course
	var config: Dictionary = route.catalog.oil_reaction
	var target := Target.new()
	var flame := Flame.new()
	entry.add_child(target)
	entry.add_child(flame)
	target.add_to_group(HeatField.RECEIVERS)
	flame.add_to_group(HeatField.GROUP)
	target.global_position = Vector3.UP * 100
	flame.global_position = target.global_position
	for reverse in [false, true]:
		var field := HeatField.new(config)
		var offsets := [Vector3.LEFT, Vector3.RIGHT]
		if reverse:
			offsets.reverse()
		for offset: Vector3 in offsets:
			field.add_segment(offset, offset, 1.0, 2.0 + offset.x)
		field.add_segment(Vector3.ZERO, Vector3.ZERO, 1.0, 10.0, target)
		field.sample(target, Vector3.ZERO, 0.1)
		_check("strongest_%s" % reverse, field.power == 3.0 and field.point.is_equal_approx(Vector3.RIGHT * 0.1))
	await _ticks(Engine.physics_ticks_per_second + 8)
	_check("independent", is_equal_approx(target.loss, config.contact_loss) and target.exposure.heat > 0)
	var accumulated: float = target.exposure.heat
	paused = true
	await _ticks(5)
	paused = false
	_check("pause", target.exposure.heat == accumulated)
	flame.queue_free()
	await _ticks(25)
	_check("cooling", target.exposure.heat == 0 and is_equal_approx(target.loss, config.contact_loss))
	target.global_position = route.get_node("Kiln").to_global(Vector3(0, 0.26, 0.54))
	await _ticks(2)
	_check("kiln", target.power == config.kiln_heat)
	var player: Node3D = route.player_state
	var fire: Node3D = route.colony.campfire
	player.spawn("fire", fire.global_position + Vector3.UP * 0.48)
	fire.toggle()
	var initial: float = player.volume_ratio
	await _ticks(25)
	_check("immune", player.volume_ratio == initial)
	fire.toggle()
	target.global_position = player.body.body_center()
	await _ticks(2)
	_check("fire_output", is_equal_approx(target.power, config.slime_heat * player.body.get_node("Flames").intensity))
	var seed_item: Node3D = route.resources.loose.filter(func(item): return item.kind == "chia_seed" and not item.freeze).front()
	player.spawn("primitive", seed_item.global_position)
	await _ticks(8)
	var oil: RefCounted = route.resources.oil_reaction
	oil.set_carried(true)
	_check("underwater", route.resources.touches_water(player.body) and oil.ignite(Vector3.LEFT))
	await _ticks(8)
	_check("submerged_burn", oil.burning and oil.burn_elapsed > 0)
	quit(0 if _passed else 1)
