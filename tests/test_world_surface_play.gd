extends "res://tests/den_probe.gd"

const Surface := preload("res://scripts/environment/world_surface.gd")


func _same_land_faces(land: MeshInstance3D, body: StaticBody3D) -> bool:
	var owners := body.get_shape_owners()
	if owners.size() != 1 or body.shape_owner_get_shape_count(owners[0]) < 2 \
			or body.collision_layer != PhysicsLayers.SOLID_WORLD \
			or body.transform != Transform3D.IDENTITY:
		return false
	# Count oriented triangles, including repeats. A split, missing face,
	# flipped winding or duplicate at a seam must fail this check.
	var faces := land.mesh.get_faces()
	var remaining := {}
	for i in range(0, faces.size(), 3):
		var tri := faces.slice(i, i + 3)
		remaining[tri] = remaining.get(tri, 0) + 1
	var id := owners[0]
	if body.shape_owner_get_transform(id) != Transform3D.IDENTITY or body.is_shape_owner_disabled(id):
		return false
	for index in body.shape_owner_get_shape_count(id):
		var shape := body.shape_owner_get_shape(id, index) as ConcavePolygonShape3D
		if not shape or shape.backface_collision:
			return false
		var points := shape.get_faces()
		if points.is_empty():
			return false
		var bounds := AABB(points[0], Vector3.ZERO)
		for point in points:
			bounds = bounds.expand(point)
		if bounds.grow(0.45).has_point(Vector3(-3.2, -0.42, 2.8)):
			push_error("A terrain chunk spans the swimming spawn")
			return false
		for i in range(0, points.size(), 3):
			var tri := points.slice(i, i + 3)
			if not remaining.has(tri):
				return false
			remaining[tri] -= 1
			if remaining[tri] == 0:
				remaining.erase(tri)
	return remaining.is_empty()


func _lake_rays(land: MeshInstance3D, body: StaticBody3D) -> bool:
	var mesh := land.mesh.generate_triangle_mesh()
	var space := land.get_world_3d().direct_space_state
	for x in [-1.5, -0.5, 0.0, 0.5, 1.5]:
		for dx in [-0.01, 0.0, 0.01]:
			var top := Vector3(-3.2 + x + dx, -0.1, 2.87)
			var end := top + Vector3.DOWN * 2.0
			var expected := mesh.intersect_segment(top, end)
			var ray := PhysicsRayQueryParameters3D.create(land.to_global(top), land.to_global(end), PhysicsLayers.WORLD)
			var hit := space.intersect_ray(ray)
			if expected.is_empty() or hit.get("collider") != body \
					or land.to_global(expected.position).distance_to(hit.position) > 0.002:
				return false
	return true


func _probe(entry: Node) -> bool:
	var island := entry.get_node("Islet")
	var course: Node3D = island.course
	var sand := island.get_node("SandPoint").get_child(0) as StaticBody3D
	_check("island_faces", _same_land_faces(island.get_node("SandPoint"), sand))
	_check("lake_rays", _lake_rays(island.get_node("SandPoint"), sand))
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
	return _passed
