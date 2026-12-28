@tool
extends RefCounted

## Flat-shaded rings with per-face pigment. Cache one baked mesh per pivot,
## share only immutable resources between independent articulated rigs.
var meshes := {}
var material := StandardMaterial3D.new()
var _tool: SurfaceTool
var _key: String
var _node: MeshInstance3D


func _init() -> void:
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.86


func part(parent: Node3D, key: String, label: String, at := Vector3.ZERO) -> MeshInstance3D:
	finish()
	_node = MeshInstance3D.new()
	_node.name = label
	parent.add_child(_node)
	_node.position = at
	_key = key + "/" + label
	if meshes.has(_key):
		_node.mesh = meshes[_key]
	else:
		_tool = SurfaceTool.new()
		_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tool.set_material(material)
	return _node


func finish() -> void:
	if _tool:
		_tool.generate_normals()
		_node.mesh = _tool.commit()
		meshes[_key] = _node.mesh
		_tool = null
	_node = null


func _face(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_tool.set_color(color)
	_tool.add_vertex(a)
	_tool.add_vertex(b)
	_tool.add_vertex(c)


func band(a: Vector3, b: Vector3, ra: float, rb: float, color: Color, sides := 8,
		wide := 1.0, cap := true) -> PackedVector3Array:
	var points := PackedVector3Array()
	var up := a.direction_to(b)
	var x := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.UP).normalized()
	var z := x.cross(up)
	for j in sides:
		var angle := TAU * j / sides
		var offset := x * cos(angle) * wide + z * sin(angle)
		points.append(a + offset * ra)
		points.append(b + offset * rb)
	if _tool:
		for j in sides:
			var i := 2 * j
			var k := 2 * ((j + 1) % sides)
			var tint := color.darkened(0.025 * (j % 3)).srgb_to_linear()
			_face(points[i], points[k], points[i + 1], tint)
			_face(points[k], points[k + 1], points[i + 1], tint)
			if cap:
				_face(a, points[k], points[i], tint)
				_face(b, points[i + 1], points[k + 1], tint)
	return points


func oval(center: Vector3, size: Vector3, color: Color, sides := 9, rings := 5) -> void:
	if not _tool:
		return
	var last := center - Vector3.UP * size.y
	var radius := 0.001
	for i in range(1, rings + 1):
		var phi := PI * i / rings
		var next := center - Vector3.UP * cos(phi) * size.y
		var r := maxf(0.001, sin(phi) * size.z)
		band(last, next, radius, r, color.darkened(0.12 * (1.0 - float(i) / rings)), sides, size.x / size.z, false)
		last = next
		radius = r
