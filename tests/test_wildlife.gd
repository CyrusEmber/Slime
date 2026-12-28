extends "res://tests/den_probe.gd"

const Animal := preload("res://scripts/ai/meadow_animal.gd")
const Batch := preload("res://scripts/activity/distance_batch.gd")


func _probe(entry: Node) -> bool:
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
	var named := ["farm", "timber", "arrival", "kilns", "bank", "grove", "glade", "ridge"]
	_check("ranges", groups.has_all(named) and groups.size() > named.size()
			and wildlife.get_child_count() == groups.size())
	if not groups.has_all(["farm", "grove"]):
		return false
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
	# Include teleports across negative grid coordinates and a return after sync.
	var matches := true
	var before_prepare: Vector3 = fox.position
	var decisions: int = fox.lod.decisions
	if OS.get_environment("SLIME_REQUIRE_ACTIVITY_NATIVE") == "1":
		_check("native_habitats", wildlife._batch.native != null)
	var edge := Vector3(grove.at.x + wildlife.ACTIVE_M, 500, grove.at.y)
	var centers := [Vector3(-128.1, 0, -64.1), Vector3(-127.9, 0, -63.9), pos,
			edge, edge + Vector3.RIGHT * 0.01, Vector3(800, 0, 800), pos]
	for mode in [Batch.Backend.SCRIPT, Batch.Backend.NATIVE, Batch.Backend.PARALLEL, Batch.Backend.AUTO]:
		wildlife._batch.backend = mode
		for center: Vector3 in centers:
			wildlife.prepare_visibility(center)
			var at := Vector2(center.x, center.z)
			var expected := []
			for group in wildlife.ranges.values():
				var active: bool = at.distance_squared_to(group.at) <= wildlife.ACTIVE_M * wildlife.ACTIVE_M
				matches = matches and group.host.visible == active
				if active:
					expected.append(group.host)
			var actual := []
			for group in wildlife._nearby:
				if group.host.visible:
					actual.append(group.host)
			matches = matches and actual == expected
	_check("no_simulation_on_prepare", fox.position == before_prepare and fox.lod.decisions == decisions)
	_check("range_boundary", matches)
	if OS.get_environment("SLIME_PROFILE_ACTIVITY") == "1":
		_profile(wildlife, island.course.player_state.body.body_center())
	return _passed


## Compare the same live hosts without advancing their AI or generating new ones.
func _profile(wildlife: Node3D, start: Vector3) -> void:
	var groups: Dictionary = wildlife.ranges
	var origin := Vector3(floorf(start.x / 64.0) * 64.0, 0.0, start.z)
	for route in ["stationary", "moving", "crossing"]:
		var path := PackedVector3Array()
		for i in 120:
			if route == "stationary":
				path.append(start)
			elif route == "moving":
				path.append(origin + Vector3.RIGHT * (1.0 + i * 0.1))
			else:
				path.append(origin + Vector3.RIGHT * (0.1 if i % 2 else -0.1))
		for mode in [-1, Batch.Backend.SCRIPT, Batch.Backend.NATIVE, Batch.Backend.PARALLEL]:
			if mode >= 0:
				wildlife._batch.backend = mode
			var samples := PackedFloat64Array()
			for run in 6:
				var begin := Time.get_ticks_usec()
				for center in path:
					if mode == -1:
						var at := Vector2(center.x, center.z)
						for group in groups.values():
							group.host.visible = at.distance_squared_to(group.at) <= 64.0 * 64.0
					else:
						wildlife.prepare_visibility(center)
				if run:
					samples.append(float(Time.get_ticks_usec() - begin) / path.size())
			samples.sort()
			print("HABITAT ", route, " mode=", mode, " groups=", groups.size(),
					" median_us=", samples[2])
