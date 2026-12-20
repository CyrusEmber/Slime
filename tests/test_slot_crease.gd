extends SceneTree
## A concave ring of particles can crease without flipping any surface triangle.
const Course := preload("res://scripts/gen/phase_one.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var course := Course.new()
	course.with_view = false
	course.slot_fixture = true
	root.add_child(course)
	var water := course.player
	var slime: SoftBody3D = water.get_node("Slime")
	var rest: PackedVector3Array = slime.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for tick in 60:
		await physics_frame
	Input.action_press("move_forward")
	var peak := 0.0
	var sum := 0.0
	var samples := 0
	for tick in 240:
		await physics_frame
		if tick < 60:
			continue
		var center: Vector3 = water.body_center()
		var points: PackedVector3Array = water.body_surface_points()
		var worst := 0.0
		for i in slime._crawl_vertices:
			var radial := points[i] - center
			if radial.y < -0.12 or radial.z > -0.25:
				continue
			var delta := Vector3.ZERO
			var neighbors: PackedInt32Array = slime._crawl_neighbors[i]
			for j in neighbors:
				delta += points[j] - points[i]
			worst = maxf(worst, delta.dot(radial.normalized()) / neighbors.size())
		peak = maxf(peak, worst)
		sum += worst
		samples += 1
	Input.action_release("move_forward")
	var end_z: float = water.body_center().z
	var metrics: Dictionary = slime.get_metrics()
	# Require contact at the entrance and positive cell volumes throughout.
	var passed := end_z > 0.0 and end_z < 0.85 and peak < 0.005 and sum / samples < 0.003
	passed = passed and metrics.min_volume > 0.0 and metrics.min_total_volume > 0.85
	print("peak_mm=%.3f mean_mm=%.3f end_z=%.3f min_cell=%.3f" % [
			peak * 1000.0, sum * 1000.0 / samples, end_z, metrics.min_volume])
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_pre_draw
		var skin = water.get_node("GelSkin")
		var bound := _matches_skin(skin, slime, rest)
		print("PASS_slot_skin=", bound)
		passed = passed and bound
	print("PASS_slot_crease=", passed)
	quit(0 if passed else 1)


func _matches_skin(skin: MeshInstance3D, slime: SoftBody3D, rest: PackedVector3Array) -> bool:
	if slime.visible or not skin.is_visible_in_tree() or not skin.mesh:
		return false
	var visual := skin.mesh.surface_get_arrays(0)
	var ids: PackedFloat32Array = visual[Mesh.ARRAY_CUSTOM0]
	var image: Image = skin._positions
	if ids.size() != 729 or rest.size() != 642 or image.get_width() != rest.size():
		return false
	var used := {}
	for i in ids.size():
		var id := int(ids[i])
		if id < 0 or id >= rest.size():
			return false
		var v: Vector3 = visual[Mesh.ARRAY_VERTEX][i]
		if v.normalized().distance_to(rest[id].normalized()) > 0.001:
			return false
		used[id] = true
	for id in rest.size():
		var pixel := image.get_pixel(id, 0)
		if not Vector3(pixel.r, pixel.g, pixel.b).is_equal_approx(slime.get_point_transform(id)):
			return false
	return used.size() == rest.size()
