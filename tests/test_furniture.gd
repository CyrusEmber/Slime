extends SceneTree

const Pool = preload("res://scripts/environment/furniture.gd")
const City = preload("res://scripts/gen/kingdom.gd")
const Plan = preload("res://scripts/pcg/ember/commoners_plan.gd")

var pool := Pool.new()
var failed := false
var triangles := 0
var max_error := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failed = true


func _run() -> void:
	var repeat := Pool.new()
	if not pool.load_config() or not repeat.load_config():
		quit(1)
		return
	var entries: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Pool.CONFIG))
	_recipe_changes(entries)
	var args := OS.get_cmdline_user_args()
	var variants := 0
	for id: String in entries:
		var count := int(entries[id].variant_count)
		for i in count:
			var mesh := pool.mesh(id, i)
			var label := "%s-%d" % [id, i]
			var before := triangles
			var size: Array = entries[id].shape.size
			_check(mesh.get_aabb().size.is_equal_approx(Vector3(size[0], size[1], size[2])), label + " dimensions")
			_check(mesh == pool.mesh(id, i + count), label + " cache")
			_check(mesh.get_faces() == repeat.mesh(id, i).get_faces(), label + " rebuild")
			_check(_audit(mesh, 0, {}), label + " topology, UV or tangent frame")
			print(label, " triangles=", triangles - before)
			if i > 0:
				_check(mesh.get_faces() != pool.mesh(id, 0).get_faces(), label + " identical geometry")
			var pose := Transform3D(Basis(Vector3.UP, 0.8), Vector3(1.9, 0.05, -2.1))
			var chunks := pool.contacts([{"asset": id, "seed": i, "transform": pose}])
			_check(chunks.size() == 1 and chunks[0] == pose * mesh.get_faces(), label + " contact")
			variants += 1
			if args.size() == 2 and args[0] == "--grid":
				await _grid(mesh, args[1] + "/" + label + ".png")
	print("variants=", variants, " triangles=", triangles, " max_metric_error=", max_error)
	_rebuild_room()
	_combinations()
	await _physics()
	print("PASS_FURNITURE=", not failed)
	quit(1 if failed else 0)


func _recipe_changes(entries: Dictionary) -> void:
	var shape: Dictionary = entries.table.shape.duplicate(true)
	var bad_values := {"top": -0.1, "boards": 2.5, "size": [0.5, 0.3, 0.8]}
	for field in bad_values:
		var invalid := shape.duplicate(true)
		invalid[field] = bad_values[field]
		_check(Pool.Recipes.FurnitureParts.invalid_field(invalid) == field, "invalid " + field)
	var edited := entries.duplicate(true)
	edited.table.shape.boards += 1
	var changed := Pool.new()
	_check(changed.recipes.configure(edited, pool.materials), "alternate top")
	_check(changed.mesh("table", 0).get_faces() != pool.mesh("table", 0).get_faces(), "board count")
	_check(changed.mesh("bed", 0).get_faces() == pool.mesh("bed", 0).get_faces(), "independent bed")


# The assembled house builds tangents directly. Compare each stored frame
# with the one Godot derives from the same vertices, normals and UVs.
func _tangent_frame(mesh: ArrayMesh, surface: int, tangents: PackedFloat32Array) -> bool:
	var tool := SurfaceTool.new()
	tool.create_from(mesh, surface)
	tool.generate_tangents()
	var expected: PackedFloat32Array = tool.commit_to_arrays()[Mesh.ARRAY_TANGENT]
	if expected.size() != tangents.size():
		return false
	for i in range(0, tangents.size(), 4):
		var u := Vector3(tangents[i], tangents[i + 1], tangents[i + 2])
		var axis := Vector3(expected[i], expected[i + 1], expected[i + 2])
		if not u.is_finite() or not axis.is_finite() or absf(u.length() - 1.0) > 0.001:
			return false
		if u.dot(axis) < 0.999 or tangents[i + 3] != expected[i + 3]:
			print("tangent mismatch surface=", surface, " vertex=", i / 4,
					" dot=", u.dot(axis), " w=", tangents[i + 3], " expected=", expected[i + 3])
			return false
	return true


func _audit(mesh: ArrayMesh, surface: int, seen: Dictionary) -> bool:
	var arrays := mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if points.is_empty() or points.size() != uvs.size() or points.size() != normals.size() \
			or indices.is_empty() or indices.size() % 3 or tangents.size() != 4 * points.size():
		return false
	for index in indices:
		if index < 0 or index >= points.size():
			return false
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		# Catch an identical triangle even across material slots or UV seams.
		var corners := [points[a], points[b], points[c]]
		corners.sort()
		if seen.has(corners):
			print("duplicate triangle surface=", surface, " index=", i, " corners=", corners)
			return false
		seen[corners] = true
		var cross := (points[c] - points[a]).cross(points[b] - points[a])
		var area := (uvs[c] - uvs[a]).cross(uvs[b] - uvs[a])
		if not cross.is_finite() or not is_finite(area) or cross.length() < 1e-9 or area < 1e-9:
			return false
		max_error = maxf(max_error, absf(area / cross.length() - 1.0))
		for k in 3:
			var m := indices[i + k]
			var n := indices[i + (k + 1) % 3]
			var j := m * 4
			var tangent := Vector3(tangents[j], tangents[j + 1], tangents[j + 2])
			if not normals[m].is_finite() or absf(tangent.dot(normals[m])) > 0.001:
				return false
			if cross.normalized().dot(normals[m]) < 0.999:
				return false
			var ratio := uvs[m].distance_to(uvs[n]) / points[m].distance_to(points[n])
			max_error = maxf(max_error, absf(1.0 - ratio))
		triangles += 1
	return max_error <= 0.005 and _tangent_frame(mesh, surface, tangents)


func _rebuild_room() -> void:
	var plan := Plan.new()
	_check(plan.build(pool, 2485, "-1_1_0", 4.9, 4.8, true)
			and plan.stair_x != 0 and plan.retries > 0, "loft repair")
	var loft := plan.furniture
	var routes := plan.reserved
	var original := loft.duplicate(true)
	var original_routes := routes.duplicate()
	# A narrow room cannot fit primary furniture beside the central aisle.
	_check(not plan.build(pool, 76, "1_0_0", 1.6, 4.8) and plan.furniture.is_empty(),
			"rejected plan returned furniture")
	var fresh := Plan.new()
	_check(fresh.build(pool, 76, "1_0_0", 4.9, 4.8) and plan.build(pool, 76, "1_0_0", 4.9, 4.8)
			and plan.stair_x == 0 and plan.partition == fresh.partition
			and plan.reserved == fresh.reserved and plan.furniture == fresh.furniture
			and plan.retries == fresh.retries, "rebuild after rejection")
	_check(loft == original and routes == original_routes, "previous loft data changed")


func _combinations() -> void:
	var found := {}
	for block in [2485, 76, 173, 2026]:
		for i in 8:
			var plan := Plan.new()
			var id := "%d_%d_%d" % [-1 if i < 4 else 1, (i >> 1) % 2, i % 2]
			_check(plan.build(pool, block, id, 4.9, 4.8), "plan " + id)
			for item in plan.furniture:
				found[item.asset] = true
				if item.has("parent_asset"):
					var parent: Dictionary = plan.furniture.filter(
							func(p): return p.asset == item.parent_asset)[0]
					var top: AABB = parent.box
					var box: AABB = item.box
					_check(is_equal_approx(top.end.y, box.position.y)
							and box.position.x >= top.position.x and box.end.x <= top.end.x
							and box.position.z >= top.position.z and box.end.z <= top.end.z, item.asset + " support")
				for other in plan.furniture:
					if item != other:
						_check(not item.box.grow(-0.0001).intersects(other.box), item.asset + " overlap")
	for id in ["chair", "ledger", "mallet", "bowl"]:
		_check(found.has(id), "missing " + id)
	print("assembled=", found.keys())


func _hit(a: Vector3, b: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(a, b, PhysicsLayers.WORLD)
	return not root.world_3d.direct_space_state.intersect_ray(query).is_empty()


func _physics() -> void:
	var host := City.new()
	root.add_child(host)
	host.add_child(host._ground)
	var samples: Array[Dictionary] = []
	for i in 2:
		var basis := Basis(Vector3.UP, PI * i)
		samples.append(pool.place("table", 0, Vector3(i * 3, 0.365, 0), basis))
	samples.append(pool.place("oven", 0, Vector3(6, 0.725, 0), Basis.IDENTITY))
	var groups := Pool.Batch.group_placements(samples, pool.recipes, pool.materials)
	_check(groups.size() == 2 and groups[0].transforms.size() == 2, "table batch")
	host._build_solids(host._ground, pool.contacts(samples))
	await physics_frame
	await physics_frame
	for i in 2:
		var pose: Transform3D = samples[i].transform
		_check(_hit(pose * Vector3(0.1, 1, 0), pose * Vector3(0.1, 0.58, 0)), "top")
		_check(_hit(pose * Vector3(-1, 0.3, 0.46), pose * Vector3(0, 0.3, 0.46)), "turned leg")
		_check(not _hit(pose * Vector3(-1, 0.3, 0), pose * Vector3(1, 0.3, 0)), "gap")
	_check(not _hit(Vector3(5, 0.84, 0), Vector3(6, 0.84, 0)), "oven mouth")
	_check(_hit(Vector3(6, 0.84, 0), Vector3(7, 0.84, 0)), "oven back")
	host.free()


func _grid(mesh: ArrayMesh, file: String, direction := Vector3(-1, 0.73, 0.55)) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded;
void fragment() {
	vec2 p = UV * 10.0;
	float check = mod(floor(p.x) + floor(p.y), 2.0);
	vec3 color = mix(vec3(0.09,0.14,0.17), vec3(0.84), check);
	if (fract(p.x) < 0.045) { color = vec3(0.85,0.12,0.08); }
	if (fract(p.y) < 0.045) { color = vec3(0.01,0.35,1.0); }
	ALBEDO = color * (0.45 + 0.55 * max(0.0, NORMAL.z));
}
"""
	var paint := ShaderMaterial.new()
	paint.shader = shader
	node.material_override = paint
	root.add_child(node)
	var camera := Camera3D.new()
	root.add_child(camera)
	var bounds := mesh.get_aabb()
	camera.position = bounds.get_center() + direction.normalized() * bounds.size.length()
	camera.look_at(bounds.get_center())
	camera.fov = 57
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(file) == OK, file)
	node.free()
	camera.free()
