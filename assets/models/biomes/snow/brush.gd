@tool
extends RefCounted

## Tapered rings shared by the alpine draft builders. Local +Z is the nose.
var tool := SurfaceTool.new()


func _init() -> void:
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)


func tube(a: Vector3, b: Vector3, width: float, tip: float, color: Color, sides := 7) -> void:
	var axis := (b - a).normalized()
	var right := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.UP).normalized()
	var up := axis.cross(right)
	_band(a, b, right * width, up * width, right * tip, up * tip, color, sides)


func oval(c: Vector3, r: Vector3, color: Color, pitch := 0.0, sides := 10, rings := 6) -> void:
	var frame := Basis(Vector3.RIGHT, pitch)
	var x := frame.x * r.x
	var y := frame.y * r.y
	var z := -frame.z * r.z
	for i in rings:
		var lo := PI * (float(i) / rings - 0.5)
		var hi := PI * (float(i + 1) / rings - 0.5)
		_band(c + y * sin(lo), c + y * sin(hi), x * cos(lo), z * cos(lo),
				x * cos(hi), z * cos(hi), color.lightened(0.045 * i / rings), sides)


func _band(a: Vector3, b: Vector3, x: Vector3, y: Vector3, u: Vector3, v: Vector3,
		color: Color, sides: int) -> void:
	for i in sides:
		var t := TAU * i / sides
		var s := TAU * (i + 1) / sides
		var p := a + x * cos(t) + y * sin(t)
		var q := a + x * cos(s) + y * sin(s)
		var r := b + u * cos(t) + v * sin(t)
		var w := b + u * cos(s) + v * sin(s)
		tool.set_color(color)
		if x.length_squared() > 0.00000001:
			tool.add_vertex(p)
			tool.add_vertex(r)
			tool.add_vertex(q)
		if u.length_squared() > 0.00000001:
			tool.add_vertex(q)
			tool.add_vertex(r)
			tool.add_vertex(w)


func bake() -> ArrayMesh:
	tool.generate_normals()
	tool.index()
	var mesh := tool.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.88
	mesh.surface_set_material(0, mat)
	return mesh
