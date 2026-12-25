extends "res://tests/test_phase_three.gd"

const Animal := preload("res://scripts/ai/meadow_animal.gd")


func _run() -> void:
	var entry := _start_at_den()
	await _ticks(5)
	var island := entry.get_node("Islet")
	var region: Node3D = island.valley_region
	var wildlife: Node3D = region.wildlife
	var field: Node3D = island.course.colony.foraging
	var body: RID = island.course.player_state.body.body_rid()
	var fruit: Node3D = field.fruit
	var before: Vector3 = field.rabbit
	var groups: Dictionary = wildlife.ranges
	for group in wildlife.survey.groups:
		print("WILDLIFE ", group.id, " ", group.at, " ", group.land, " ", group.homes.keys())
		for id: String in group.homes:
			var resident: Node3D = groups[group.id].animals[id]
			_check(group.id + "_" + id, resident.position == group.homes[id] and resident._clear(resident.position))
	_check("ranges", groups.size() == 8 and wildlife.get_child_count() == groups.size())
	if not groups.has_all(["farm", "grove"]):
		quit(1)
		return
	var farm: Dictionary = groups.farm
	var hen: Node3D = farm.animals.hen
	var rabbit: Node3D = farm.animals.rabbit
	_check("wild_rabbit_tree", rabbit.brain.behavior_tree == hen.brain.behavior_tree
			and rabbit.brain.behavior_tree != field.rabbit_brain.behavior_tree
			and rabbit.ai != field.rabbit_ai and rabbit.ai != hen.ai)
	var start: Vector3 = rabbit.position
	var step := 1.0 / 60.0
	for i in 40:
		Animal.step_group(farm.animals, farm.locations, Vector3.INF, body, step)
	_check("reciprocal", hen.ai.current == &"greet" and rabbit.ai.current == &"greet"
			and hen.basis.z.dot(rabbit.basis.z) < -0.95 and hen.pose._greeting == 1.0)
	var close: Vector3 = hen.position + rabbit.position.direction_to(hen.position) * 1.15
	Animal.step_group(farm.animals, farm.locations, close, body, step)
	_check("alarm", hen.ai.current == &"flee" and rabbit.ai.current == &"warned"
			and not rabbit._signal.is_finite())
	Animal.step_group(farm.animals, farm.locations, start + Vector3.RIGHT, body, step)
	_check("direct_danger", rabbit.ai.current == &"flee" and rabbit.pose.position.y > 0.0)
	for i in 100:
		Animal.step_group(farm.animals, farm.locations, Vector3.INF, body, step)
	_check("cooldown", rabbit.ai.current != &"greet" and hen.ai.current != &"greet")
	var grove: Dictionary = groups.grove
	var fox: Node3D = grove.animals.red_fox
	var scent: Vector3 = grove.animals.red_squirrel.position
	Animal.step_group(grove.animals, grove.locations, Vector3.INF, body, step)
	_check("track", fox.ai.current == &"track" and fox._focus == scent)
	for i in 100:
		Animal.step_group(grove.animals, grove.locations, Vector3.INF, body, step)
	_check("stop_tracking", fox.ai.current != &"track" and fox._focus == scent)
	_check("island_separate", field.rabbit == before and field.fruit == fruit and field.cargo == null)
	var pos: Vector3 = fox.position
	var updates := []
	var record := func(status: int): updates.append(status)
	fox.brain.updated.connect(record)
	wildlife.advance(step, Vector3.ZERO, body)
	_check("sleep", not grove.host.visible and fox.position == pos and updates.is_empty())
	wildlife.advance(step, pos + Vector3.RIGHT, body)
	_check("wake", grove.host.visible and fox.ai.current == &"flee" and updates == [BTTask.SUCCESS])
	fox.brain.updated.disconnect(record)
	wildlife.sync(island, island.pcg_plan, region.cells, region.cover.harvest, true)
	_check("refresh", wildlife.get_child_count() == groups.size() and wildlife.ranges.farm.animals.hen == hen)
	quit(0 if _passed else 1)
