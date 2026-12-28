@tool
extends RefCounted

## Rings in metres. The two end rings of each load-bearing stroke also define its hull.
const BARK := Color("604638")
const RIDGE := Color("ab8666")
const MOSS := Color("96a452")
const SHADE := Color("38462e")
const INK := Color("231a15")
const WIND := preload("res://assets/models/biomes/forest/leaves.gdshader")
var _surface := SurfaceTool.new()
var _count := 0
var cached := false


func _init() -> void:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)


func _vertex(p: Vector3, color: Color) -> void:
	_surface.set_color(color.srgb_to_linear())
	_surface.add_vertex(p)
	_count += 1


func _strip(lower: PackedVector3Array, upper: PackedVector3Array, color: Color) -> void:
	for i in lower.size():
		var j := (i + 1) % lower.size()
		var tint := color.darkened(0.06 * sin(i * 6.8))
		if lower[i] != lower[j]:
			_vertex(lower[i], tint)
			_vertex(lower[j], tint)
			_vertex(upper[i], tint)
		if upper[i] != upper[j]:
			_vertex(upper[i], tint)
			_vertex(lower[j], tint)
			_vertex(upper[j], tint)


func _ring(at: Vector3, x: Vector3, z: Vector3, sides: int) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in sides:
		var angle := TAU * i / sides
		points.append(at + x * cos(angle) + z * sin(angle))
	return points


func stroke(a: Vector3, b: Vector3, r: float, tip: float, tint: Color,
		body: StaticBody3D = null, sides := 9) -> void:
	if cached and not body:
		return
	var y := a.direction_to(b)
	var x := y.cross(Vector3.BACK if absf(y.z) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	var low := _ring(a, x * r, z * r, sides)
	var high := _ring(b, x * tip, z * tip, sides)
	if not cached:
		_strip(_ring(a, Vector3.ZERO, Vector3.ZERO, sides), low, tint)
		_strip(low, high, tint)
		_strip(high, _ring(b, Vector3.ZERO, Vector3.ZERO, sides), tint)
	if body:
		var shape := ConvexPolygonShape3D.new()
		shape.points = low + high
		var node := CollisionShape3D.new()
		node.shape = shape
		body.add_child(node)


func oval(at: Vector3, radii: Vector3, tint: Color, pitch := 0.0, sides := 10) -> void:
	if cached:
		return
	var frame := Basis(Vector3.RIGHT, pitch).scaled_local(radii)
	var prev := _ring(at - frame.y, Vector3.ZERO, Vector3.ZERO, sides)
	for i in range(1, 7):
		var angle := PI * (i / 6.0 - 0.5)
		var width := cos(angle) if i != 6 else 0.0
		var ring := _ring(at + frame.y * sin(angle), frame.x * width, frame.z * width, sides)
		_strip(prev, ring, tint.darkened(0.16 * (1.0 - i / 6.0)))
		prev = ring


func finish(wind := false) -> ArrayMesh:
	_surface.generate_normals()
	_surface.index()
	var mesh := _surface.commit()
	if wind:
		var material := ShaderMaterial.new()
		material.shader = WIND
		mesh.surface_set_material(0, material)
	else:
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.roughness = 0.9
		mesh.surface_set_material(0, material)
	mesh.set_meta("triangles", _count / 3)
	return mesh
