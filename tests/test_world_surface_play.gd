extends "res://tests/test_phase_three.gd"

const Surface := preload("res://scripts/environment/world_surface.gd")


func _run() -> void:
	var entry := _start_at_den()
	await _ticks(5)
	var island := entry.get_node("Islet")
	var course: Node3D = island.course
	var sand := island.get_node("SandPoint").get_child(0) as StaticBody3D
	_check("island_sampler", Surface.sample(sand, sand.to_global(Vector3.UP)).material == &"grass"
			and Surface.sample(sand, sand.to_global(Vector3(0, -0.2, 0))).water_depth > 0.19)
	var camp := course.get_node("Outpost")
	var at: Vector3 = camp.global_position + Vector3(-4, 0, -7)
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.25, at - Vector3.UP * 0.25, PhysicsLayers.WORLD)
	var hit := root.world_3d.direct_space_state.intersect_ray(query)
	_check("outpost_planks", Surface.from_hit(hit).get("material") == &"wood")
	var guard: Node3D = camp.people[3].body
	_check("guard_and_club", Surface.sample(guard, at).material == &"metal"
			and Surface.sample(guard, at, -1, true).material == &"wood")
	var decks := 0
	for deck in get_nodes_in_group("grip_ramps"):
		if island.valley_region.is_ancestor_of(deck):
			_check("timber", Surface.sample(deck, deck.global_position, 0).material == &"wood")
			decks += 1
	_check("bridge_sections", decks > 50)
	var terrain: Array[Node] = island.valley_region.find_children("Terrain", "StaticBody3D", true, false)
	var materials := {}
	for tile: StaticBody3D in terrain:
		for x in [-12, 0, 12]:
			for z in [-12, 0, 12]:
				var p := tile.to_global(Vector3(x, 0, z))
				materials[Surface.sample(tile, p, 0).material] = true
	print("Survey materials ", materials)
	_check("survey", materials.has_all([&"grass", &"rock", &"sand", &"dirt"]))
	quit(0 if _passed else 1)
