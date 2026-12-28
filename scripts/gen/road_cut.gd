extends RefCounted
## Subtract convex street footprints from the original mesh in its own local
## coordinates. Keep the source pose, so the weather shader retains its grain.

var polygon: PackedVector2Array
var bounds: Rect2


func _init(points: PackedVector2Array) -> void:
	polygon = Geometry2D.convex_hull(points)
	polygon.remove_at(polygon.size() - 1)
	bounds = Rect2(polygon[0], Vector2.ZERO)
	for p in polygon:
		bounds = bounds.expand(p)


static func footprint(mesh: Mesh, pose: Transform3D) -> PackedVector2Array:
	var points := PackedVector2Array()
	for p in pose * mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		points.append(Vector2(p.x, p.z))
	return points


# Each edge releases the outside fragment. Only the inside remainder
# continues to the next edge, so even a cut through the middle keeps both sides.
func _subtract(face: PackedVector3Array, pose: Transform3D, outside: Array) -> void:
	var rest := face
	var pieces := []
	for i in polygon.size():
		var a := polygon[i - 1]
		var edge := polygon[i] - a
		# Half a millimetre accommodates quantization of instanced mesh vertices.
		a += edge.orthogonal().normalized() * 0.0005
		var inner := PackedVector3Array()
		var outer := PackedVector3Array()
		var prev := rest[-1]
		var p := pose * prev
		var d := edge.cross(Vector2(p.x, p.z) - a)
		for next in rest:
			p = pose * next
			var e := edge.cross(Vector2(p.x, p.z) - a)
			if (d < 0) != (e < 0):
				var split := prev.lerp(next, d / (d - e))
				inner.append(split)
				outer.append(split)
			if e < 0:
				outer.append(next)
			else:
				inner.append(next)
			prev = next
			d = e
		if inner.size() < 3:
			outside.append(face)
			return
		if outer.size() >= 3:
			pieces.append(outer)
		rest = inner
	outside.append_array(pieces)


static func trim(mesh: Mesh, pose: Transform3D, cuts: Array) -> Mesh:
	var nearby := []
	var box := pose * mesh.get_aabb()
	var area := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
	for cut in cuts:
		if area.intersects(cut.bounds):
			nearby.append(cut)
	if nearby.is_empty():
		return mesh
	var hull := Geometry2D.convex_hull(footprint(mesh, pose))
	hull.remove_at(hull.size() - 1)
	nearby = nearby.filter(func(c): return not Geometry2D.intersect_polygons(hull, c.polygon).is_empty())
	if nearby.is_empty():
		return mesh
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var emitted := false
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i + 1]]
		var c := vertices[indices[i + 2]]
		if (b - a).cross(c - a).length_squared() < 1e-14:
			continue
		var pieces := [PackedVector3Array([a, b, c])]
		for cut in nearby:
			var remaining := []
			for piece in pieces:
				cut._subtract(piece, pose, remaining)
			pieces = remaining
		for piece in pieces:
			for j in range(2, piece.size()):
				var u: Vector3 = piece[j - 1] - piece[0]
				var v: Vector3 = piece[j] - piece[0]
				if u.cross(v).length_squared() < 1e-14:
					continue
				for p: Vector3 in [piece[0], piece[j - 1], piece[j]]:
					var w := Geometry3D.get_triangle_barycentric_coords(p, a, b, c)
					var normal := normals[indices[i]] * w.x + normals[indices[i + 1]] * w.y + normals[indices[i + 2]] * w.z
					surface.set_normal(normal.normalized())
					surface.add_vertex(p)
				emitted = true
	if not emitted:
		return null
	return from_arrays(surface.commit_to_arrays())


static func from_arrays(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# Cache the input, before Godot quantizes the normals for rendering.
	mesh.set_meta("cut_surface", arrays)
	return mesh
