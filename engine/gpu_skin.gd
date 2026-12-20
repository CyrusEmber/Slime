extends MeshInstance3D
## Bind a static render surface once. The per-frame input is one position
## per cage boundary vertex. The upload and culling bounds use world space.
var body: SoftBody3D
var positions: Image
var stream: ImageTexture
var max_offset := 0.0
var max_extrapolation := 0.0
var uploads := 0


## Bind arbitrary surface geometry in cage-local rest space. A duplicated
## visual vertex always gets the same support, even across UV islands.
func bind_surface(source: SoftBody3D, points: PackedVector3Array, render: Mesh) -> bool:
	if not is_inside_tree() or render.get_surface_count() != 1 or points.is_empty():
		return false
	var boundary := source.mesh.surface_get_arrays(0)
	if points.size() != boundary[Mesh.ARRAY_VERTEX].size():
		return false
	var faces: PackedInt32Array = boundary[Mesh.ARRAY_INDEX]
	var arrays := render.surface_get_arrays(0)
	var triangles := PackedInt32Array()
	var weights := PackedVector3Array()
	var offsets := PackedFloat32Array()
	var shared := {}
	for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		if shared.has(p):
			var i: int = shared[p]
			triangles.append(triangles[i])
			weights.append(weights[i])
			offsets.append(offsets[i])
			continue
		var best := INF
		var face := -1
		var bary := Vector3.ZERO
		var height := 0.0
		for f in range(0, faces.size(), 3):
			var a := points[faces[f]]
			var b := points[faces[f+1]]
			var c := points[faces[f+2]]
			var n := (c - a).cross(b - a).normalized()
			var basis := Basis(b-a, c-a, n)
			var local := basis.inverse() * (p-a)
			var q := p - local.z*n
			if local.x < 0 or local.y < 0 or local.x + local.y > 1.0:
				q = Geometry3D.get_closest_point_to_segment(p, a, b)
				for edge in [Geometry3D.get_closest_point_to_segment(p, b, c),
						Geometry3D.get_closest_point_to_segment(p, c, a)]:
					if p.distance_squared_to(edge) < p.distance_squared_to(q):
						q = edge
			var distance := p.distance_squared_to(q)
			if distance < best:
				best = distance
				face = f
				# Store the exact planar projection even outside the face.
				bary = Vector3(1.0-local.x-local.y, local.x, local.y)
				height = local.z
		if face < 0:
			return false
		shared[p] = weights.size()
		triangles.append(face)
		weights.append(bary)
		offsets.append(height)
	return attach(source, points, faces, arrays, triangles, weights, offsets, true)


func _adjacency(count: int, indices: PackedInt32Array) -> ImageTexture:
	var ring := []
	for i in count:
		ring.append([])
	for f in range(0, indices.size(), 3):
		for j in 3:
			ring[indices[f+j]].append(Vector2i(indices[f+(j+1)%3], indices[f+(j+2)%3]))
	var image := Image.create(count, 1 + ceili(float(indices.size()) / count), false, Image.FORMAT_RGF)
	var cursor := 0
	for i in count:
		image.set_pixel(i, 0, Color(cursor, cursor + ring[i].size(), 0))
		for pair in ring[i]:
			image.set_pixel(cursor % count, 1 + cursor / count, Color(pair.x, pair.y, 0))
			cursor += 1
	return ImageTexture.create_from_image(image)


func attach(source: SoftBody3D, points: PackedVector3Array, faces: PackedInt32Array,
		visual: Array, triangles: PackedInt32Array, weights: PackedVector3Array,
		offsets: PackedFloat32Array, face_offset := false) -> bool:
	if triangles.size() != visual[Mesh.ARRAY_VERTEX].size() or points.is_empty() or (
			weights.size() != triangles.size() or offsets.size() != triangles.size()):
		return false
	body = source
	top_level = true
	global_transform = Transform3D.IDENTITY
	var support := PackedFloat32Array()
	var coords := PackedFloat32Array()
	var frames := PackedFloat32Array()
	max_offset = 0
	max_extrapolation = 0
	var tangents: PackedFloat32Array = visual[Mesh.ARRAY_TANGENT] if visual[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	for i in triangles.size():
		var f := triangles[i]
		var a := faces[f]
		var b := faces[f+1]
		var c := faces[f+2]
		var w := weights[i]
		max_offset = maxf(max_offset, absf(offsets[i]))
		max_extrapolation = maxf(max_extrapolation, maxf(0,-w.x) + maxf(0,-w.y) + maxf(0,-w.z))
		support.append_array([a, b, c, offsets[i]])
		coords.append_array([w.x, w.y, w.z, float(face_offset)])
		var t := Vector3(1, 0, 0)
		var sign_uv := 1.0
		if not tangents.is_empty():
			var u := points[b] - points[a]
			var v := points[c] - points[a]
			var j := 4*i
			t = Basis(u, v, u.cross(v).normalized()).inverse() * Vector3(tangents[j], tangents[j+1], tangents[j+2])
			sign_uv = tangents[j+3]
		frames.append_array([t.x, t.y, sign_uv, 0])
	var arrays := visual.duplicate()
	arrays[Mesh.ARRAY_CUSTOM0] = support
	arrays[Mesh.ARRAY_CUSTOM1] = coords
	arrays[Mesh.ARRAY_CUSTOM2] = frames
	var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (
			Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) | (
			Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
	var bound := ArrayMesh.new()
	bound.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	if bound.get_surface_count() != 1:
		return false
	positions = Image.create(points.size(), 1, false, Image.FORMAT_RGBAF)
	stream = ImageTexture.create_from_image(positions)
	var mat := ShaderMaterial.new()
	var path: String = get_script().resource_path.get_base_dir().path_join("skin.gdshader")
	var shader := Shader.new()
	shader.code = FileAccess.get_file_as_string(path)
	mat.shader = shader
	var base := source.material_override as StandardMaterial3D
	mat.set_shader_parameter("tint", base.albedo_color if base else Color.WHITE)
	mat.set_shader_parameter("surface_roughness", base.roughness if base else 0.5)
	mat.set_shader_parameter("cage_positions", stream)
	mat.set_shader_parameter("cage_faces", _adjacency(points.size(), faces))
	material_override = mat
	mesh = bound
	body.visible = false
	return true


func upload() -> bool:
	var bounds := AABB(body.get_point_transform(0), Vector3.ZERO)
	for i in positions.get_width():
		var p := body.get_point_transform(i)
		if not p.is_finite():
			return false
		bounds = bounds.expand(p)
		positions.set_pixel(i, 0, Color(p.x, p.y, p.z, 1.0))
	custom_aabb = bounds.grow(max_offset + max_extrapolation * bounds.size.length() + 0.001)
	stream.update(positions)
	uploads += 1
	return true


# Called by the correctness probes at frame_pre_draw, outside timed uploads.
func matches_draw_pose() -> bool:
	for i in positions.get_width():
		var texel := positions.get_pixel(i, 0)
		var p := Vector3(texel.r, texel.g, texel.b)
		if not p.is_equal_approx(body.get_point_transform(i)):
			return false
	return true
