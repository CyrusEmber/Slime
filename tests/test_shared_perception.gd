extends "res://tests/test_wildlife_encounters.gd"

const PhysicsBatch := preload("res://scripts/activity/physics_batch.gd")


func _run() -> void:
	await _wall()
	_check_pairs()
	_signals()
	_actions()
	if "--profile" in OS.get_cmdline_user_args():
		_action_cost()
	_timings()
	print("PASS_shared_perception=", _passed)
	quit(0 if _passed else 1)


func _wall() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var first := _visitor(host, Encounter.Kind.HUMAN, Vector3.ZERO)
	var second := _visitor(host, Encounter.Kind.HUMAN, Vector3.BACK * 3.0)
	var slime := _visitor(host, Encounter.Kind.SLIME, Vector3(2, 0.4, 0))
	for i in 32:
		_visitor(host, Encounter.Kind.ANIMAL, Vector3(50 + i, 0.4, 0))
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.SOLID_WORLD
	host.add_child(wall)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(0.2, 3.0, 2.0)
	wall.add_child(shape)
	wall.position = Vector3.RIGHT
	await _ticks(2)
	var batch := first.begin_batch()
	for guard in [first, second]:
		guard.sense(4.1)
		var alone: Node = guard.target
		guard.sense(0.2, false)
		guard.sense(4.1, true, false, batch)
		_check("same_sight", guard.target == alone)
	_check("wall_difference", not first.target and second.target == slime
			and batch.builds == 1 and batch.requests == 2 and batch.tested == 2)
	slime.get_parent().hide()
	second.sense(0.2, true, false, batch)
	_check("visibility", not second.target and batch.builds == 2)
	slime.get_parent().show()
	var other := _visitor(host, Encounter.Kind.ANIMAL, Vector3(-25.0, 1.22, 0))
	var edge := _visitor(host, Encounter.Kind.HUMAN, Vector3.LEFT * 12.5)
	batch = first.begin_batch()
	first.sense(4.1, true, false, batch)
	edge.sense(4.1, true, false, batch)
	_check("edge", edge.target == other)
	var moved := _visitor(host, Encounter.Kind.SLIME, Vector3.LEFT * 71.0)
	first.get_parent().position.x = -70
	first.sense(4.1, true, false, batch)
	_check("cross_cell", first.target == moved)
	moved.get_parent().position.x = 90
	other.get_parent().position.x = -72
	first.sense(4.1, true, false, first.begin_batch())
	_check("same_step_teleport", first.target == other)
	other.get_parent().free()
	first.sense(4.1, true, false, batch)
	_check("gone", not first.target)
	host.free()


func _individual(members: Array) -> PackedInt32Array:
	var nearest := PackedInt32Array()
	for actor: Node3D in members:
		var index := -1
		var best := 4.5
		if actor.visible:
			for i in members.size():
				var other: Node3D = members[i]
				if actor != other and other.visible:
					var d := actor.position.distance_to(other.position)
					if d < best:
						best = d
						index = i
		nearest.append(index)
	return nearest


func _check_pairs() -> void:
	var query := PhysicsBatch.native
	if not query or not query.has_method("nearest_peers"):
		_check("optional_native", OS.get_environment("SLIME_REQUIRE_ACTIVITY_NATIVE") != "1")
		return
	var actors := []
	for at: Vector3 in [Vector3.ZERO, Vector3.LEFT, Vector3.RIGHT, Vector3.BACK * 4.5]:
		var actor := Node3D.new()
		actor.position = at
		actors.append(actor)
	_check("tie", Animal.closest_peers(actors) == PackedInt32Array([1, 0, 0, -1]))
	actors[1].hide()
	_check("hidden", Animal.closest_peers(actors) == PackedInt32Array([2, -1, 0, -1]))
	for n in [4, 8, 32, 128]:
		while actors.size() < n:
			var actor := Node3D.new()
			var i := actors.size()
			actor.position = Vector3(i % 9, i % 3, i / 9.0)
			actors.append(actor)
		_check("peer_order", _individual(actors) == Animal.closest_peers(actors))
		var samples := []
		var count := maxi(5, 800 / n)
		for method in [_individual, Animal.closest_peers]:
			var start := Time.get_ticks_usec()
			for i in count:
				method.call(actors)
			samples.append((Time.get_ticks_usec() - start) / float(count))
		print("PEERS ", n, " us=", samples)
	for actor in actors:
		actor.free()


func _signals() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var recipes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/meadow_animals.json"))
	var group := {}
	for species: String in recipes:
		if species == "red_fox":
			continue
		var animal := Animal.new()
		host.add_child(animal)
		var start: Vector3 = Vector3.RIGHT * [0.0, 2.0, 3.0][group.size()]
		animal.settle(species, recipes, start, 4.5, func(_at, _radius): return 0.0)
		animal.position = start
		animal._signal = Vector3.INF
		group[species] = animal
		if group.size() == 3:
			break
	var members := group.values()
	_check("herd", members.size() == 3)
	if members.size() == 3:
		members[0].position.x = 1.25
		members[0]._signal = Vector3.LEFT
		var nearest := Animal.closest_peers(members)
		for i in members.size():
			members[i]._encounter(group, members, STEP, nearest[i] if not nearest.is_empty() else -2)
		_check("alarm_once", members[1]._social == &"warned" and members[2]._social != &"warned")
		var member: Animal = members[0]
		member._pause = 2.0
		member.sense(Vector3.INF, {})
		member.step(STEP, RID(), {})
		var before: int = member.lod.decisions
		member.sense(member.position + Vector3.RIGHT * 0.25, {})
		member.step(STEP, RID(), {})
		_check("fresh_danger", member.ai.current == member._recipe.reaction
				and member.lod.decisions == before + 1)
	host.free()


func _timings() -> void:
	for size in [4, 24, 96]:
		var host := Node3D.new()
		root.add_child(host)
		var guards := []
		for i in 8:
			guards.append(_visitor(host, Encounter.Kind.HUMAN, Vector3(0, 0, i * 0.2)))
		for i in size:
			_visitor(host, Encounter.Kind.ANIMAL, Vector3(1.2 + i * 4.0, 0.4, 0))
		var durations := [[], []]
		var batch := Encounter.Observers.new()
		_check("small_roster", (guards[0].begin_batch() == null) == (size <= 8))
		for cycle in 8:
			for mode in [cycle % 2, 1 - cycle % 2]:
				var start := Time.get_ticks_usec()
				for i in 40:
					if mode:
						batch.begin()
					for actor in guards:
						actor.sense(0.2, true, false, batch if mode else null)
				durations[mode].append((Time.get_ticks_usec() - start) / 40.0)
		for row in durations:
			row.sort()
		print("OBSERVERS n=", size, " original=", size * 8, " broad=", batch.tested / 320.0,
				" us=", durations[0][4], " shared_us=", durations[1][4])
		host.free()

## Compare live movement and selected leaves, including interruptions in
## between routine slots. The target still moves when its leaf is reused.
func _actions() -> void:
	var recipes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/meadow_animals.json"))
	var locations: Dictionary[String, Vector3] = {}
	var view := preload("res://scripts/activity/schedule.gd").View.new()
	view.eye = Vector3.INF
	view.draw = Engine.get_frames_drawn() + 1
	view.visibility_known = true
	var totals := [0, 0]
	for species: String in recipes:
		var reference := []
		for mode in [0, 1]:
			var host := Node3D.new()
			root.add_child(host)
			var animal := Animal.new()
			host.add_child(animal)
			animal.settle(species, recipes, Vector3.ZERO, 4.5, func(_at, _radius): return 0.0)
			animal.reuse_conditions = bool(mode)
			var trace := []
			for tick in 185:
				view.tick = tick
				animal._player_center = Vector3.INF
				animal._threat = Vector3.INF
				animal._predator = Vector3.INF
				if tick in [58, 59, 61, 93]:
					animal._threat = animal.position + Vector3.RIGHT * 0.7
				if tick == 15:
					animal._begin(&"greet", Vector3.FORWARD * 2.0, 1.0)
				if tick == 71:
					animal._begin(&"warned", Vector3.BACK, 0.25)
				if tick == 111:
					animal._begin(&"track", Vector3.RIGHT * 3.0, 1.0)
				if tick == 125:
					animal._look_left = 0.25
				if tick == 162:
					animal.ai.current = &""
				animal._visitor = Vector3(1.0, 0.0, cos(tick * 0.1)) if tick >= 26 and tick < 110 else Vector3.INF
				animal.step(STEP, RID(), locations, view)
				trace.append([animal.ai.current, animal.transform, animal._pause, animal._aim,
						animal._social_left, animal._look_left, animal.locomotion.speed, animal._rng.state])
			if mode == 0:
				reference = trace
			else:
				_check(species + "_reuse", trace == reference)
			totals[mode] += animal.lod.decisions
			host.free()
	_check("fewer_reselections", totals[0] > totals[1])
	print("ANIMAL_SELECTIONS species=", recipes.size(), " decisions=", totals)


func _action_cost() -> void:
	var recipes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/meadow_animals.json"))
	var locations: Dictionary[String, Vector3] = {}
	var actors: Array[Animal] = []
	var view := preload("res://scripts/activity/schedule.gd").View.new()
	view.eye = Vector3.INF
	view.draw = Engine.get_frames_drawn() + 1
	view.visibility_known = true
	for i in 24:
		var host := Node3D.new()
		root.add_child(host)
		var animal := Animal.new()
		host.add_child(animal)
		animal.settle("hen", recipes, Vector3.RIGHT * i, 4.5, func(_at, _radius): return 0.0)
		animal._player_center = Vector3.INF
		animal._threat = Vector3.INF
		actors.append(animal)
	for active in [0, 8, 24]:
		var times := [[], []]
		for cycle in 7:
			for mode in [cycle % 2, 1 - cycle % 2]:
				for i in actors.size():
					var animal := actors[i]
					animal.reuse_conditions = bool(mode)
					animal._visitor = animal.position + Vector3.FORWARD if i < active else Vector3.INF
					animal._pause = 20.0
				var start := Time.get_ticks_usec()
				for tick in 120:
					view.tick += 1
					for animal in actors:
						animal.step(STEP, RID(), locations, view)
				if cycle:
					times[mode].append((Time.get_ticks_usec() - start) / 120.0)
		for series in times:
			series.sort()
		print("ANIMAL_US visitors=", active, " original=", (times[0][2] + times[0][3]) * 0.5,
				" reuse=", (times[1][2] + times[1][3]) * 0.5)
	for animal in actors:
		animal.get_parent().free()
