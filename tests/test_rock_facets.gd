extends "res://tests/batch_case.gd"

const Profile := preload("res://scripts/slime_forms/profile.gd")
const RockSurface := preload("res://scripts/slime_forms/rock_surface.gd")

const EYE_X := 0.283
const EYE_Y := 0.222
const EYE_RADII := Vector2(0.106, 0.146)
const FACE_DEPTH_TOLERANCE := 0.020
const MIN_FACE_SPAN := 0.18
const MIN_NORMAL_ALIGNMENT := 0.97

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var profile := Profile.load_form("rock")
	if not _check(not profile.is_empty(), "rock_profile_loads"):
		_case_done(1)
		return
	var rock := RockSurface.build(profile.visual.solid, profile.body.radius_m)
	root.add_child(rock)
	var arrays := rock.stone.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]

	var authored_planes := _authored_planes(profile.visual.solid.model)
	var planes := _plane_count(vertices, normals, authored_planes)
	var flat := float(planes) / maxf(float(authored_planes.size()), 1.0)
	_check(flat >= 0.90, "faceted_planes")
	_check(planes >= 12 and planes <= 26, "plane_count")

	var front := _silhouette(vertices)
	var aspect: float = front.size.x / front.size.y
	_check(aspect >= 1.15 and aspect <= 1.40, "front_aspect")
	var sole := _sole_ratio(vertices)
	_check(sole >= 0.62 and sole <= 0.88, "sole_width")

	var recess := _eye_recess(vertices) * rock.scale.x
	_check(recess >= 0.006, "eye_recess")
	_check(_flower_parts(rock) >= 3, "flower_parts_imported")

	print("rock_plane_share=%.3f planes=%d aspect=%.3f sole=%.3f eye_recess_mm=%.2f"
			% [flat, planes, aspect, sole, recess * 1000.0])
	_case_done(1 if _failed else 0)


func _authored_planes(path: String) -> Array:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_32() != 0x46546c67:
		return []
	file.seek(12)
	var length := file.get_32()
	if file.get_32() != 0x4e4f534a:
		return []
	var gltf: Variant = JSON.parse_string(file.get_buffer(length).get_string_from_utf8())
	if not gltf is Dictionary:
		return []
	for node: Dictionary in gltf.get("nodes", []):
		if node.get("name") == "StoneBody":
			var planes: Variant = JSON.parse_string(node.get("extras", {}).get("rock_facets", "[]"))
			return planes if planes is Array else []
	return []


func _plane_count(vertices: PackedVector3Array, normals: PackedVector3Array, authored: Array) -> int:
	# Check the actual mesh against the cutter planes. The rounded seams and the
	# eye wells deliberately have interpolated normals outside those planes.
	var planes := 0
	for sample: Array in authored:
		var normal := Vector3(sample[0], sample[1], sample[2])
		var plane := Plane(normal, float(sample[3]))
		var horizontal := normal.cross(Vector3.UP).normalized()
		var vertical := normal.cross(horizontal).normalized()
		var bounds := Rect2()
		var count := 0
		for i in vertices.size():
			if (absf(plane.distance_to(vertices[i])) > FACE_DEPTH_TOLERANCE
					or normals[i].dot(normal) < MIN_NORMAL_ALIGNMENT):
				continue
			var point := Vector2(vertices[i].dot(horizontal), vertices[i].dot(vertical))
			bounds = Rect2(point, Vector2.ZERO) if count == 0 else bounds.expand(point)
			count += 1
		if count >= 8 and minf(bounds.size.x, bounds.size.y) >= MIN_FACE_SPAN:
			planes += 1
	return planes


func _silhouette(vertices: PackedVector3Array) -> Rect2:
	var bounds := Rect2(Vector2(vertices[0].x, vertices[0].y), Vector2.ZERO)
	for vertex in vertices:
		bounds = bounds.expand(Vector2(vertex.x, vertex.y))
	return bounds


func _sole_ratio(vertices: PackedVector3Array) -> float:
	var bounds := Rect2(Vector2(vertices[0].x, vertices[0].y), Vector2.ZERO)
	for vertex in vertices:
		bounds = bounds.expand(Vector2(vertex.x, vertex.y))
	var lowest := bounds.position.y + 0.05 * bounds.size.y;
	var lower := Rect2(Vector2(bounds.get_center().x, lowest), Vector2.ZERO)
	var wide := 0.0
	for vertex in vertices:
		if vertex.y <= lowest:
			lower = lower.expand(Vector2(vertex.x, vertex.y))
			wide = maxf(wide, absf(vertex.x))
	return wide * 2.0 / bounds.size.x


func _eye_recess(vertices: PackedVector3Array) -> float:
	var inside := INF
	var ring := 0.0
	var ring_count := 0
	for vertex in vertices:
		if vertex.z < 0.5:
			continue
		var planar := Vector2(absf(vertex.x), vertex.y) - Vector2(EYE_X, EYE_Y)
		var scaled := planar / EYE_RADII
		var distance := scaled.length()
		if distance < 0.8:
			inside = minf(inside, vertex.z)
		elif distance > 1.6 and distance < 2.1:
			ring += vertex.z
			ring_count += 1
	if inside == INF or ring_count == 0:
		return 0.0
	return ring / float(ring_count) - inside


func _flower_parts(rock: Node3D) -> int:
	var count := 0
	for label in ["CrownLeaves", "FlowerCenters", "FlowerPetals"]:
		var part := rock.find_child(label, true, false) as MeshInstance3D
		if part != null and part.mesh != null:
			count += 1
	return count


func _check(passed: bool, label: String) -> bool:
	print("PASS_", label, "=", passed)
	_failed = _failed or not passed
	return passed
