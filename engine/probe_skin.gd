extends MeshInstance3D
## CPU reference for the round probe. Adapted from PBD TetModel's surface
## attachments (see PBD-LICENSE.txt). Bind once in the undeformed mesh.
var body: SoftBody3D
var faces: PackedInt32Array
var rest: PackedVector3Array
var weights := PackedVector3Array()
var triangles := PackedInt32Array()
var offsets := PackedFloat32Array()
var seams := PackedInt32Array()
var visual: Array
var refined := false
var gpu
var bound_rid := RID()


func bind(source: SoftBody3D, points: PackedVector3Array) -> void:
	body = source
	faces = source.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	rest = points
	material_override = body.material_override
	body.visible = false


func refine() -> void:
	# The isolated test project uses a copy of the existing Godot import.
	var path := "res://assets/models/slime_soft.obj"
	if FileAccess.file_exists("res://skin.mesh"):
		path = "res://skin.mesh"
	var high: Mesh = load(path)
	visual = high.surface_get_arrays(0)
	var vertices: PackedVector3Array = visual[Mesh.ARRAY_VERTEX]
	var scale_factor := rest[0].length() / high.get_aabb().size.y * 2.0
	var unique := {}
	for i in vertices.size():
		var v := vertices[i] * scale_factor
		seams.append(unique.get_or_add(vertices[i], i))
		# For this spherical reference the interpolated normal follows
		# the ray. Solve the triangle coordinates and signed offset together.
		for f in range(0, faces.size(), 3):
			var basis := Basis(rest[faces[f]], rest[faces[f+1]], rest[faces[f+2]])
			var ray := basis.inverse() * v
			if minf(ray.x, minf(ray.y, ray.z)) < -0.00001:
				continue
			var bary := ray / (ray.x + ray.y + ray.z)
			triangles.append(f)
			weights.append(bary)
			offsets.append(v.length() - (basis * bary).length())
			break
		if weights.size() != i + 1:
			push_error("Unbound water skin vertex %d" % i)
			return
	print("SKIN bindings=", weights.size(), " triangles=", visual[Mesh.ARRAY_INDEX].size() / 3,
			" duplicated=", vertices.size() - unique.size())
	refined = true
	if DisplayServer.get_name() != "headless" and not "cpu_skin" in OS.get_cmdline_user_args():
		gpu = load(get_script().resource_path.get_base_dir().path_join("gpu_skin.gd")).new()
		add_child(gpu)
		if not gpu.attach(body, rest, faces, visual, triangles, weights, offsets):
			push_error("GPU skin binding failed")
			return
		bound_rid = gpu.mesh.get_rid()
		mesh = null
		print("GPU skin bytes per update ", gpu.positions.get_width() * 16)


func update_vertices() -> bool:
	if gpu != null:
		return bound_rid.is_valid() and gpu.mesh.get_rid() == bound_rid and gpu.upload()
	var p := PackedVector3Array()
	for i in rest.size():
		p.append(body.get_point_transform(i))
	var normals := PackedVector3Array()
	normals.resize(p.size())
	for f in range(0, faces.size(), 3):
		var a := faces[f]
		var b := faces[f+1]
		var c := faces[f+2]
		var n := (p[c] - p[a]).cross(p[b] - p[a])
		normals[a] += n
		normals[b] += n
		normals[c] += n
	for i in normals.size():
		normals[i] = normals[i].normalized()
	var result := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	if not refined:
		arrays[Mesh.ARRAY_VERTEX] = p
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_INDEX] = faces
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh = result
		return visual.is_empty()
	var vertices := PackedVector3Array()
	var shading := PackedVector3Array()
	for i in weights.size():
		var f := triangles[i]
		var a := faces[f]
		var b := faces[f+1]
		var c := faces[f+2]
		var w := weights[i]
		var n := (normals[a]*w.x + normals[b]*w.y + normals[c]*w.z).normalized()
		var v := p[a]*w.x + p[b]*w.y + p[c]*w.z + n*offsets[i]
		if not v.is_finite() or not n.is_normalized():
			return false
		vertices.append(v)
		shading.append(n)
		if not vertices[seams[i]].is_equal_approx(v):
			return false
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = shading
	arrays[Mesh.ARRAY_TEX_UV] = visual[Mesh.ARRAY_TEX_UV]
	arrays[Mesh.ARRAY_INDEX] = visual[Mesh.ARRAY_INDEX]
	var output := SurfaceTool.new()
	output.create_from_arrays(arrays)
	output.generate_tangents()
	mesh = output.commit()
	return mesh.surface_get_array_len(0) == weights.size() and weights.size() > rest.size()
