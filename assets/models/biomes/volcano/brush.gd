@tool
extends RefCounted

## Flat-shaded pigment rings in local metres, +Z forward. One mesh per pivot.
var _surface := SurfaceTool.new()
var _triangles := 0


func _init() -> void:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)


func face(a: Vector3, b: Vector3, c: Vector3, pigment: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	if normal.is_zero_approx():
		return
	_surface.set_normal(normal)
	_surface.set_color(pigment)
	for v in [a, b, c]:
		_surface.add_vertex(v)
	_triangles += 1


func _band(bottom: PackedVector3Array, top: PackedVector3Array, pigment: Color) -> void:
	for i in bottom.size():
		var j := (i + 1) % bottom.size()
		var color := pigment.lightened(0.043 * (i % 3))
		face(bottom[i], top[i], bottom[j], color)
		face(bottom[j], top[i], top[j], color)


func oval(center: Vector3, radii: Vector3, color: Color, sides := 9) -> void:
	var previous := PackedVector3Array()
	for j in 6:
		var pitch := PI * (j / 5.0 - 0.5)
		var ring := PackedVector3Array()
		for i in sides:
			var angle := TAU * i / sides
			var unit := Vector3(cos(angle) * cos(pitch), sin(pitch), -sin(angle) * cos(pitch))
			ring.append(center + radii * unit)
		if j:
			_band(previous, ring, color.darkened((5 - j) * 0.044))
		previous = ring


func stem(a: Vector3, b: Vector3, base: float, tip: float, color: Color,
		sides := 7) -> PackedVector3Array:
	var up := (b - a).normalized()
	var cross := up.cross(Vector3.FORWARD if absf(up.z) < 0.95 else Vector3.UP).normalized()
	var lower := PackedVector3Array()
	var upper := PackedVector3Array()
	for i in sides:
		var axis := cross.rotated(up, i * TAU / sides)
		lower.append(a + axis * base)
		upper.append(b + axis * tip)
	for i in sides:
		var j := (i + 1) % sides
		face(a, lower[i], lower[j], color.darkened(0.16))
		face(b, upper[j], upper[i], color.lightened(0.09))
	_band(lower, upper, color)
	return lower + upper


func finish(parent: Node3D, label: String, pivot := Vector3.ZERO, gloss := false,
		glow := false) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.position = pivot
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.24 if gloss else 0.86
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow:
		material.emission_enabled = true
		material.emission = Color("ff530d")
		material.emission_energy_multiplier = 1.65
	_surface.set_material(material)
	part.mesh = _surface.commit()
	part.set_meta(&"triangles", _triangles)
	parent.add_child(part)
	return part
