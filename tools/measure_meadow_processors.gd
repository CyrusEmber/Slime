extends SceneTree

## Time the actual region callback without encounter AI, rendering or a moving body.
const Meadow := preload("res://scripts/biomes/meadow/runtime.gd")
const Activity := preload("res://scripts/activity/runtime.gd")
const DT := 1.0 / 60.0


class Probe extends Node3D:
	var course := {}
	var weather := {"state": {"air": {"wind_speed": 3.0}}}
	var body: Node3D

	func body_center() -> Vector3:
		return position

	func body_velocity() -> Vector3:
		return Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(2485)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	var island := entry.get_node("Islet")
	var live: Meadow = island.valley_region.biomes.meadow
	var probe := Probe.new()
	probe.body = probe
	probe.course.player_state = probe
	probe.position = island.course.player_state.body.body_center()
	var groups := live.groups
	live.groups = {}
	live._island = probe
	var ok := not live.trees.is_empty() and _sample(live, probe, "spawn")
	probe.position = live.trees.values()[0].position
	ok = ok and _sample(live, probe, "site")
	live.groups = groups
	live._island = island
	unload_current_scene()
	for i in 5:
		await process_frame
	for count in [1000, 10000, 100000]:
		if not ok:
			break
		ok = _scale(probe, count)
	probe.free()
	print("PASS_MEADOW_PROCESSORS=", ok)
	quit(0 if ok else 1)


func _scale(probe: Probe, count: int) -> bool:
	var meadow := Meadow.new()
	meadow._growth = Activity.new_store()
	meadow._island = probe
	var store := meadow._growth
	meadow._timers = store.compile_query([&"region", &"regrow"], [], [], [], [&"regrow"])
	for i in count:
		var tree := Meadow.MeadowTree.new()
		meadow.add_child(tree)
		tree.crown = MeshInstance3D.new()
		tree.add_child(tree.crown)
		tree.species = "apple"
		tree.position = Vector3(0 if i % 10 == 0 else 100, 0, 0)
		var row := {&"region": meadow.get_instance_id(), &"regrow": 0.0, &"view": tree.get_instance_id()}
		if meadow.has_method("_prepare_trees"):
			row[&"tree_position"] = tree.position
			row[&"tree_order"] = i
			row[&"tree_shake"] = 0.0
		tree.entity = store.spawn(row)
		tree._growth = store
		meadow.trees[i] = tree
	if meadow.has_method("_prepare_trees"):
		meadow.call("_prepare_trees")
	var ok := true
	for x in [-100, 0, 50]:
		probe.position = Vector3(x, 0, 0)
		ok = ok and _sample(meadow, probe, "scale")
	meadow.free()
	return ok


func _sample(meadow: Meadow, probe: Probe, site: String) -> bool:
	var count := meadow.trees.size()
	var near := 0
	var initial := PackedFloat64Array()
	for tree in meadow.trees.values():
		near += int(tree.position.distance_squared_to(probe.position) <= Meadow.Schedule.FAR_SQ)
		initial.append(tree._phase)
	var steps := clampi(int(100000.0 / count), 2, 1000)
	var times := []
	for trial in 6:
		var start := Time.get_ticks_usec()
		for i in steps:
			meadow._physics_process(DT)
		times.append(float(Time.get_ticks_usec() - start) / steps)
	var advanced := 0
	var index := 0
	for tree in meadow.trees.values():
		advanced += int(tree._phase != initial[index])
		index += 1
	print("MICRO ", JSON.stringify({"site": site, "trees": count, "near": near, "advanced": advanced,
			"steps": steps, "us_per_tick": times, "column_bytes": meadow._growth.stats().column_bytes}))
	if advanced != near:
		push_error("Unexpected pose count")
		return false
	return true
