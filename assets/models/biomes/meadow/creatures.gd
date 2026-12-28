@tool
extends RefCounted

const Brush := preload("res://assets/models/biomes/meadow/brush.gd")
const CORAL := Color("d9572c")
const CREAM := Color("fff0c7")
const INK := Color("382432")


static func mushroom() -> Dictionary:
	var cap := Brush.new()
	cap.oval(Vector3.ZERO, Vector3(0.82, 0.24, 0.82), CORAL, Basis.IDENTITY, 32)
	cap.oval(Vector3.DOWN * 0.085, Vector3(0.82, 0.116, 0.82), Color("ffb761"), Basis.IDENTITY, 32)
	cap.oval(Vector3.UP * 0.232, Vector3(0.158, 0.034, 0.14), CREAM)
	for i in 14:
		var axis := Vector3.BACK.rotated(Vector3.UP, i * TAU / 14)
		var r := 0.62 if i % 2 else 0.39
		var h := 0.24 * sqrt(1.0 - pow(r / 0.82, 2.0))
		var size := 0.081 if i % 2 else 0.119
		cap.oval(axis * r + Vector3.UP * h, Vector3(size, 0.025, size),
				CREAM, Basis(axis.cross(Vector3.UP), -0.34 if i % 2 else -0.16))
		cap.oval(axis * 0.49 + Vector3.DOWN * 0.158, Vector3(0.038, 0.055, 0.26),
				CREAM, Basis(Vector3.UP, i * TAU / 14))
	var stem := Brush.new()
	stem.oval(Vector3.UP * 0.34, Vector3(0.32, 0.32, 0.29), CREAM, Basis.IDENTITY, 20)
	for side in [-1, 1]:
		stem.oval(Vector3(side * 0.112, 0.314, 0.27), Vector3(0.033, 0.063, 0.027), INK)
		stem.oval(Vector3(side * 0.113, 0.34, 0.294), Vector3.ONE * 0.011, Color.WHITE)
		stem.oval(Vector3(side * 0.19, 0.253, 0.213), Vector3(0.049, 0.026, 0.031), CORAL)
	var foot := Brush.new()
	foot.oval(Vector3(0, 0.097, 0.04), Vector3(0.164, 0.097, 0.206), Color("d36c32"))
	return {"stem": stem.bake(), "cap": cap.bake(), "foot": foot.bake()}


static func antlers() -> Mesh:
	var antler := Brush.new()
	for side in [-1, 1]:
		var a := Vector3(side * 0.073, 0.114, 0.035)
		var b := Vector3(side * 0.153, 0.312, 0.04)
		var c := Vector3(side * 0.234, 0.451, -0.112)
		antler.limb(a, b, 0.039, 0.029, Color("754133"))
		antler.limb(a.lerp(b, 0.49), b + Vector3(0, 0.046, 0.119), 0.022, 0.004, Color("ae764c"))
		antler.limb(b, c, 0.03, 0.021, Color("915838"))
		antler.limb(c, c + Vector3(side * 0.024, 0.165, -0.007), 0.022, 0.004, Color("dab37b"))
		antler.limb(c, c + Vector3(-side * 0.09, 0.104, 0.097), 0.018, 0.004, Color("dab37b"))
	return antler.bake()


## The fawn mesh already contains both ears. Bind the pinnae to two independent
## pivots without modifying the shared mesh or layering duplicate ears on top.
static func mobile_ears(source: Mesh) -> ArrayMesh:
	var result := ArrayMesh.new()
	result.add_blend_shape("left")
	result.add_blend_shape("right")
	result.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_RELATIVE
	for i in source.get_surface_count():
		var arrays := source.surface_get_arrays(i)
		var shapes := []
		for side in [-1, 1]:
			var delta := []
			delta.resize(Mesh.ARRAY_MAX)
			var positions := PackedVector3Array()
			var normals := PackedVector3Array()
			var pivot := Vector3(side * 0.105, 0.122, -0.029)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for j in points.size():
				var p := points[j]
				var weight := smoothstep(0.148, 0.225, side * p.x) * smoothstep(0.06, 0.16, p.y)
				var turn := Basis(Vector3.BACK, -0.62 * side * weight)
				positions.append(turn * (p - pivot) + pivot - p)
				var normal: Vector3 = arrays[Mesh.ARRAY_NORMAL][j]
				normals.append(turn * normal - normal)
			delta[Mesh.ARRAY_VERTEX] = positions
			delta[Mesh.ARRAY_NORMAL] = normals
			if arrays[Mesh.ARRAY_TANGENT] != null:
				var tangents := PackedFloat32Array()
				tangents.resize(4 * points.size())
				delta[Mesh.ARRAY_TANGENT] = tangents
			shapes.append(delta)
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes)
		result.surface_set_material(i, source.surface_get_material(i))
	return result
