extends RefCounted
## WaterBuilder.cs. Bake the rotated chunks into one draw. UV holds the tile
## centre in slice units and UV2.x carries the slice for Vertex.hlsl.
const OFFSETS := [
	Vector2(-1.5, 1.5), Vector2(-0.5, 1.5), Vector2(0.5, 1.5), Vector2(1.5, 1.5),
	Vector2(-1.5, 0.5), Vector2(1.5, 0.5), Vector2(-1.5, -0.5), Vector2(1.5, -0.5),
	Vector2(-1.5, -1.5), Vector2(-0.5, -1.5), Vector2(0.5, -1.5), Vector2(1.5, -1.5),
]
# Extra (+1) or omitted (-1) quads along local X and Z before rotation.
const SKIRTS := [
	Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, 0), Vector2i(-1, -1),
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 0),
	Vector2i(1, 1), Vector2i(1, 0), Vector2i(1, 0), Vector2i(1, -1),
]
var _vertices := PackedVector3Array()
var _centers := PackedVector2Array()
var _slices := PackedVector2Array()
var _indices := PackedInt32Array()


func build(renderer: Dictionary) -> ArrayMesh:
	var density := roundi(renderer._Resolution * 0.25 / renderer._GeometryDownSampleFactor)
	var levels := int(renderer._Slices)
	var extent := float(renderer.get("_ExtentsSizeMultiplier", 100.0)) * (16 - levels)
	_patch(0, Vector2.ZERO, Vector2i.ZERO, density, 0.0)
	for level in levels:
		var outer := level == levels - 1
		for i in OFFSETS.size():
			var offset: Vector2 = OFFSETS[i]
			var corner := absf(offset.x) == absf(offset.y)
			var skirt: Vector2i = Vector2i(1, int(corner)) if outer else SKIRTS[i]
			_patch(level, offset, skirt, density, extent if outer else 0.0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_TEX_UV] = _centers
	arrays[Mesh.ARRAY_TEX_UV2] = _slices
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _patch(level: int, offset: Vector2, skirt: Vector2i, density: int, extent: float) -> void:
	var interior := offset == Vector2.ZERO
	var count := Vector2i.ONE * density * (2 if interior else 1) + skirt
	var start := -1.0 if interior else -0.5
	var axis := Vector2.RIGHT
	if not interior:
		if skirt.y != 0 and skirt != Vector2i(-1, 1):
			var direction := offset.sign()
			axis = Vector2(direction.x + direction.y, direction.y - direction.x) * 0.5
		elif absf(offset.y) >= absf(offset.x):
			axis = Vector2(0, signf(offset.y))
		else:
			axis = Vector2(signf(offset.x), 0)
	var across := Vector2(-axis.y, axis.x)
	var base := _vertices.size()
	var stride := count.x + 1
	for j in count.y + 1:
		var z := start + float(j) / density
		if extent > 0.0 and skirt.y == 1 and j == count.y:
			z *= extent
		for i in stride:
			var x := start + float(i) / density
			if extent > 0.0 and i == count.x:
				x *= extent
			var point := axis * x + across * z
			_vertices.append(Vector3(point.x, 0, point.y))
			_centers.append(offset)
			_slices.append(Vector2(level, 0))
			if i == count.x or j == count.y:
				continue
			var a := base + j * stride + i
			var b := a + stride
			var flip := (i + j) % 2 == 1
			# Reverse Unity triangle winding for Godot.
			_indices.append(b + 1)
			_indices.append(b if flip else a)
			_indices.append(a + 1)
			_indices.append(a)
			_indices.append(a + 1 if flip else b + 1)
			_indices.append(b)
