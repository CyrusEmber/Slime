extends RefCounted

## A lot is one culling unit. Rigid assemblies keep their Blender charts.
## Sized profiles are reprojected in metres before applying the lot pose.
const SOURCE := "res://assets/models/house_parts.json"
const WOOD := "outpost_wood"
const STONE := "outpost_masonry"
const GLASS := "glass"
static var _parts := {}
static var _palette := {}
var groups := {}
var contacts := PackedVector3Array()
var uses := {}
var windows: Array[Transform3D] = []
var frame := Transform3D.IDENTITY
var pose := Transform3D.IDENTITY
var unit_scale := Vector3.ONE
var id: String
var prepared_mesh: ArrayMesh


class Batch:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var colors := PackedColorArray()
	var charts := PackedVector2Array()
	var indices := PackedInt32Array()
	var far := PackedInt32Array()
	var distant := PackedInt32Array()

	func append_face(face: Dictionary, transform: Transform3D, color: Color, sized: bool, near: bool) -> void:
		var start := vertices.size()
		var points: PackedVector3Array = transform * face.points
		var normal: Vector3 = transform.basis.inverse().transposed() * face.normal
		normal = normal.normalized()
		var u: Vector3 = transform.basis * face.axis
		if sized:
			# Beams may stretch along any of the three profile axes.
			u = Vector3.ZERO
			for i in points.size():
				var edge := points[i] - points[i - 1]
				if edge.length_squared() > u.length_squared():
					u = edge
		u = u.normalized()
		var v := normal.cross(u)
		vertices.append_array(points)
		for i in points.size():
			normals.append(normal)
			colors.append(color)
			tangents.append(u.x)
			tangents.append(u.y)
			tangents.append(u.z)
			# With V = normal × U, Godot's SurfaceTool stores a negative W.
			tangents.append(-1.0)
			var local := points[i] - points[0]
			charts.append(Vector2(local.dot(u), local.dot(v)) if sized else face.uv[i])
		for index: int in face.indices:
			indices.append(start + index)
			if not near:
				far.append(start + index)

	func arrays() -> Array:
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = vertices
		data[Mesh.ARRAY_NORMAL] = normals
		data[Mesh.ARRAY_TANGENT] = tangents
		data[Mesh.ARRAY_TEX_UV] = charts
		data[Mesh.ARRAY_COLOR] = colors
		data[Mesh.ARRAY_INDEX] = indices
		return data


static func load_parts() -> bool:
	if not _parts.is_empty():
		return true
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	if not data is Dictionary or data.get("version") != 1 or not data.get("parts") is Dictionary:
		return false
	var decoded := {}
	for key: String in data.palette:
		_palette[key] = Color(data.palette[key]).srgb_to_linear()
	for key: String in data.parts:
		var faces := []
		for row: Array in data.parts[key]:
			var finish: String = row[0]
			var raw: Array = row[2]
			var indices := PackedInt32Array(row[3])
			var points := PackedVector3Array()
			var uv := PackedVector2Array()
			if not _palette.has(finish) or raw.size() % 5 or indices.size() < 3:
				return false
			for i in range(0, raw.size(), 5):
				points.append(Vector3(raw[i], raw[i+1], raw[i+2]))
				uv.append(Vector2(raw[i+3], raw[i+4]))
			var a := indices[0]
			var b := indices[2]
			var c := indices[1]
			var ab := points[b] - points[a]
			var ac := points[c] - points[a]
			var axis := ab * (uv[c].y - uv[a].y) - ac * (uv[b].y - uv[a].y)
			var material := WOOD if finish in ["wood", "wood_tint", "oak", "beam"] else STONE
			faces.append({"finish": finish, "near": bool(row[1]), "indices": indices,
					"material": GLASS if finish == GLASS else material, "points": points,
					"uv": uv, "normal": ab.cross(ac).normalized(), "axis": axis.normalized()})
		decoded[key] = faces
	_parts = decoded
	return not _parts.is_empty()


static func glazing() -> StandardMaterial3D:
	# Closed pane, back-face culling on. Looking out crosses one translucent
	# surface, with no opaque prepass to mask the opposite street.
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.51, 0.718, 0.757, 0.105)
	glass.roughness = 0.16
	glass.cull_mode = BaseMaterial3D.CULL_BACK
	return glass


func add(part: String, at: Vector3, size := Vector3.ONE, tint := Color.WHITE,
		turn := Basis.IDENTITY, solid := true, near := false) -> void:
	uses[part] = uses.get(part, 0) + 1
	var placement := frame * Transform3D(turn.scaled_local(size), at)
	if unit_scale != Vector3.ONE:
		placement = placement.scaled(unit_scale)
	var linear := tint.srgb_to_linear()
	if part.ends_with("_light"):
		windows.append(placement)
	for face: Dictionary in _parts[part]:
		var family: String = face.material
		if not groups.has(family):
			groups[family] = Batch.new()
		var batch: Batch = groups[family]
		var finish: String = face.finish
		var color: Color = _palette[finish]
		if tint != Color.WHITE and finish in ["wood_tint", "plaster", "masonry", "tile"]:
			color = linear
		var first := batch.indices.size()
		batch.append_face(face, placement, color, size != Vector3.ONE or unit_scale != Vector3.ONE, near or face.near)
		if not near and not face.near and _distant_face(part, finish):
			for i in range(first, batch.indices.size()):
				batch.distant.append(batch.indices[i])
		if solid:
			for i in range(first, batch.indices.size()):
				contacts.append(batch.vertices[batch.indices[i]])


func _distant_face(_part: String, _finish: String) -> bool:
	return false


func build_geometry() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for family: String in groups:
		var batch: Batch = groups[family]
		var lods := {}
		if not batch.far.is_empty() and batch.far.size() < batch.indices.size():
			lods[0.025] = batch.far
		if not batch.distant.is_empty() and batch.distant.size() < batch.far.size():
			lods[0.12] = batch.distant
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, batch.arrays(), [], lods)
	return mesh


func attach(parent: Node3D, materials: RefCounted, glass: Material) -> void:
	var mesh := prepared_mesh if prepared_mesh else build_geometry()
	prepared_mesh = null
	var surface := 0
	for family: String in groups:
		var material: Material = glass if family == GLASS else materials.get_material(family)
		mesh.surface_set_material(surface, material)
		surface += 1
	var node := MeshInstance3D.new()
	node.name = "House_" + id
	node.mesh = mesh
	node.transform = pose
	if not preload("res://scripts/world/world_object.gd").mount(parent, node,
			{"id": id, "species": "building", "transform": pose}):
		node.free()
