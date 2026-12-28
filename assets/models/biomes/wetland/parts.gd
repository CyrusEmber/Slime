@tool
extends RefCounted

## Draft meshes share unit profiles. Every joint and collision shape stays local.
const BARK := "71513b"
const LEAF := "699647"
const DARK := "252321"
const CREAM := "f6e4b3"
const AMBER := "e69b3b"
const MUD := "75513e"
static var _meshes := {}
static var _colors := {}


static func joint(parent: Node3D, id: String, at: Vector3) -> Node3D:
	var part := Node3D.new()
	part.name = id
	part.position = at
	parent.add_child(part)
	return part


static func shape(parent: Node3D, at: Vector3, size: Vector3, color: String,
		profile := "round") -> MeshInstance3D:
	if not _meshes.has(profile):
		_meshes[profile] = _profile(profile)
	if not _colors.has(color):
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(color)
		material.roughness = 0.84
		_colors[color] = material
	var mesh := MeshInstance3D.new()
	mesh.mesh = _meshes[profile]
	mesh.material_override = _colors[color]
	mesh.position = at
	mesh.scale = size
	parent.add_child(mesh)
	return mesh


static func _profile(profile: String) -> Mesh:
	if profile == "wood":
		var cylinder := CylinderMesh.new()
		cylinder.height = 1.0
		cylinder.radial_segments = 8
		cylinder.rings = 0
		return cylinder
	var rings := [Vector2(0, -0.5), Vector2(0.36, -0.35), Vector2(0.5, 0),
			Vector2(0.39, 0.32), Vector2(0.22, 0.45), Vector2(0, 0.5)]
	if profile == "needle":
		rings = [Vector2(0, -0.5), Vector2(0.5, -0.38), Vector2(0.32, 0.03), Vector2(0, 0.5)]
	elif profile == "spray":
		rings = [Vector2(0, -0.5), Vector2(0.34, -0.18), Vector2(0.5, 0.23), Vector2(0, 0.5)]
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(1, rings.size()):
		for i in 9:
			var a := _vertex(rings[row - 1], i)
			var b := _vertex(rings[row - 1], i + 1)
			var c := _vertex(rings[row], i)
			var d := _vertex(rings[row], i + 1)
			if row > 1:
				for v in [a, b, c]:
					mesh.add_vertex(v)
			if row < rings.size() - 1:
				for v in [b, d, c]:
					mesh.add_vertex(v)
	mesh.index()
	mesh.generate_normals()
	return mesh.commit()


static func _vertex(ring: Vector2, index: int) -> Vector3:
	var angle := TAU * (index % 9) / 9.0
	return Vector3(cos(angle) * ring.x, ring.y, sin(angle) * ring.x)


static func branch(parent: Node3D, a: Vector3, b: Vector3, width: float,
		solid := false, color := BARK) -> MeshInstance3D:
	var axis := b - a
	var rod := shape(parent, (a + b) / 2, Vector3(width, axis.length(), width), color, "wood")
	rod.quaternion = Quaternion(Vector3.UP, axis.normalized())
	if solid:
		var collision := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = width / 2
		cylinder.height = axis.length()
		collision.shape = cylinder
		collision.position = rod.position
		collision.quaternion = rod.quaternion
		parent.add_child(collision)
	return rod
