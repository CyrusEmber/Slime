extends RefCounted

## One opaque surface per assembly. The same split limbs serve as loose fuel.
var _surface := SurfaceTool.new()
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 317
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)


func _face(a: Vector3, b: Vector3, c: Vector3, center: Vector3, color: Color) -> void:
	var n := (c - a).cross(b - a).normalized()
	var flip := n.dot(a - center) < 0
	_surface.set_normal(-n if flip else n)
	_surface.set_color(color)
	_surface.add_vertex(a)
	_surface.add_vertex(c if flip else b)
	_surface.add_vertex(b if flip else c)


func _piece(a: Vector3, b: Vector3, r: float, end: float, tint: Color, stone := false) -> void:
	var axis := (b - a).normalized()
	var x := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.UP).normalized()
	var z := x.cross(axis)
	var middle := (a + b) * 0.5
	var sides := 7
	var rings: Array[PackedVector3Array] = []
	for j in 3:
		var ring := PackedVector3Array()
		for i in sides:
			var angle := TAU * i / sides + _rng.randf_range(-0.13, 0.13)
			var width := lerpf(r, end, j * 0.5) * _rng.randf_range(0.89, 1.09)
			if stone:
				width *= [0.83, 1.0, 0.70][j]
			var radial := x * cos(angle) + z * sin(angle) * (0.78 if stone else 1.0)
			ring.append(a.lerp(b, j * 0.5) + radial * width + axis * r * _rng.randf_range(-0.12, 0.12))
		rings.append(ring)
	for i in sides:
		var k := (i + 1) % sides
		var bark := tint * _rng.randf_range(0.65, 1.14)
		for j in 2:
			var shade := bark
			if stone:
				# Soot on the inward faces and along the grounded edge.
				var side := (rings[j][i] + rings[j][k]) * 0.5
				var inward := side.length_squared() < middle.length_squared()
				shade = bark.darkened((0.23 if inward else 0.0) + (0.13 if j == 0 else 0.0))
			elif r > 0.05 and j == 1:
				shade = bark.darkened(0.54)
			_face(rings[j][i], rings[j][k], rings[j + 1][i], middle, shade)
			_face(rings[j][k], rings[j + 1][k], rings[j + 1][i], middle, shade)
		var cut := tint.lightened(0.035 if stone else 0.26)
		_face(a, rings[0][i], rings[0][k], middle, cut)
		_face(b, rings[2][i], rings[2][k], middle, bark.darkened(0.62) if not stone and r > 0.05 else cut)


func _finish() -> ArrayMesh:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.96
	_surface.set_material(mat)
	_surface.index()
	return _surface.commit()


func kindling() -> ArrayMesh:
	_piece(Vector3(-0.29, 0, 0.07), Vector3(0.04, 0, 0), 0.043, 0.038, Color("995e34"))
	_piece(Vector3(0.015, 0, 0), Vector3(0.3, 0.02, 0.04), 0.039, 0.024, Color("89502c"))
	_piece(Vector3(-0.05, 0, 0.02), Vector3(0.16, 0.04, -0.16), 0.027, 0.016, Color("b67940"))
	_piece(Vector3(0.1, 0.03, -0.11), Vector3(0.24, 0.045, -0.12), 0.016, 0.009, Color("ae723e"))
	var mesh := _finish()
	mesh.set_meta("cargo_tile", -2)
	return mesh


func pit() -> ArrayMesh:
	_piece(Vector3.DOWN * 0.01, Vector3.UP * 0.032, 0.54, 0.52, Color("342d2c"), true)
	for i in 11:
		var angle := TAU * i / 11.0
		var at := Vector3(_rng.randf_range(0.42, 0.46), -0.012, 0).rotated(Vector3.UP, angle)
		var height := _rng.randf_range(0.10, 0.18)
		var top := at + Vector3.UP * height - at * _rng.randf_range(0.0, 0.09)
		var radius := _rng.randf_range(0.127, 0.17)
		_piece(at, top, radius, radius * 0.77, Color("786e68") * _rng.randf_range(0.7, 1.16), true)
	for i in 42:
		var at := Vector3(_rng.randf_range(0.04, 0.38), 0.018, 0).rotated(Vector3.UP, i * 2.4)
		var r := _rng.randf_range(0.016, 0.067)
		_piece(at, at + Vector3.UP * r, r, r, Color("625854") if i % 3 else Color("262123"), true)
	for i in 19:
		var at := Vector3(_rng.randf_range(0.48, 0.55), 0.002, 0).rotated(Vector3.UP, i * 2.4)
		var r := _rng.randf_range(0.015, 0.047)
		_piece(at, at + Vector3.UP * r * 0.75, r, r * 0.88, Color("605854"), true)
	return _finish()


func embers() -> ArrayMesh:
	for i in 22:
		var at := Vector3(0.065 + 0.011 * i, 0.054, 0).rotated(Vector3.UP, i * 2.4)
		_piece(at, at + Vector3.UP * 0.023, 0.033, 0.019, Color.WHITE, true)
	return _finish()


func logs() -> ArrayMesh:
	for i in 3:
		var angle := 0.58 + i * 2.09
		var a := Vector3(0.34, 0.092, 0).rotated(Vector3.UP, angle)
		var b := Vector3(-0.19, 0.205 + i * 0.062, 0.09).rotated(Vector3.UP, angle)
		_piece(a, b, 0.081, 0.052, Color("693e27"))
		_piece(a.lerp(b, 0.33), a.lerp(b, 0.62) + Vector3(0, 0.053, 0.125).rotated(Vector3.UP, angle),
				0.038, 0.022, Color("563221"))
	return _finish()
