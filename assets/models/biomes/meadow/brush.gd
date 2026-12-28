@tool
extends RefCounted

## Draft builder in model metres, +Z forward. Bake pigment into one surface per pivot.
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()
var _primitives := {}


func oval(at: Vector3, size: Vector3, tint: Color, tilt := Basis.IDENTITY, sides := 12) -> void:
	if not _primitives.has(sides):
		var unit := SphereMesh.new()
		unit.radius = 1.0
		unit.height = 2.0
		unit.radial_segments = sides
		unit.rings = maxi(2, sides / 2 - 1)
		_primitives[sides] = unit.get_mesh_arrays()
	_append(_primitives[sides], Transform3D(tilt.scaled_local(size), at), tint)


func limb(a: Vector3, b: Vector3, base: float, tip: float, tint: Color) -> void:
	var tube := CylinderMesh.new()
	tube.radial_segments = 10
	tube.rings = 0
	tube.height = a.distance_to(b)
	tube.bottom_radius = base
	tube.top_radius = tip
	var frame := Basis(Quaternion(Vector3.UP, a.direction_to(b)))
	_append(tube.get_mesh_arrays(), Transform3D(frame, a.lerp(b, 0.5)), tint)


## A raised bark ridge, tapered towards the thinner end of the branch.
func ridge(low: Vector3, high: Vector3, outward: Vector3, width: float, tint: Color) -> void:
	var edge := outward.cross(low.direction_to(high)) * width
	var start := vertices.size()
	for p in [low - edge, high, low + edge, low.lerp(high, 0.43) + outward * width]:
		vertices.append(p)
		normals.append(outward)
		colors.append(tint.srgb_to_linear())
	for i in [0, 1, 3, 1, 2, 3, 2, 0, 3]:
		indices.append(start + i)


## Fold each blade about its midrib.
func leaf(start: Vector3, span: Vector3, width: float, tint: Color) -> void:
	var side := Vector3.UP.cross(span).normalized() * width
	var mid := start + span * 0.46
	var normal := span.cross(side).normalized()
	var index := vertices.size()
	for point in [start, mid - side, start + span, mid + side]:
		vertices.append(point)
		normals.append(normal)
		colors.append(tint.srgb_to_linear())
	vertices.append(mid + Vector3.UP * width * 0.33)
	normals.append(Vector3.UP)
	colors.append(tint.lightened(0.09).srgb_to_linear())
	for j in 4:
		indices.append(index + j)
		indices.append(index + (j + 1) % 4)
		indices.append(index + 4)


func _append(arrays: Array, pose: Transform3D, tint: Color) -> void:
	var start := vertices.size()
	var normal := pose.basis.inverse().transposed()
	var pigment := tint.srgb_to_linear()
	for point: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		vertices.append(pose * point)
		colors.append(pigment)
	for n: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
		normals.append((normal * n).normalized())
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		indices.append(start + i)


func bake() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.82
	mesh.surface_set_material(0, material)
	mesh.set_meta("triangles", indices.size() / 3)
	return mesh


static func mount(parent: Node3D, mesh: Mesh, at := Vector3.ZERO) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.position = at
	parent.add_child(piece)
	return piece
