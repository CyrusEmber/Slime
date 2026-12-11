extends RefCounted

const RockShader := preload("res://assets/shaders/slime_rock.gdshader")
const MATERIAL_COLORS := ["stone_color", "vein_color", "moss_color"]
const SOLE_Y := -0.62
const SOLE_BEVEL := 0.12
const FACET_COUNT := 24
const EYE_CENTER := Vector2(0.274, 0.105)
const EYE_RADII := Vector2(0.111, 0.157)
const MATERIAL_RANGES := {
	"roughness": [0.0, 1.0],
	"vein_strength": [0.0, 1.0],
	"moss_line": [0.4, 0.9],
}

static var _planes: Array[Vector4] = []


class Surface extends MeshInstance3D:
	var support_vertices: PackedVector3Array

	func align_to_support(local_up: Vector3) -> void:
		var lowest := 0.0
		for vertex in support_vertices:
			lowest = minf(lowest, vertex.dot(local_up))
		# Put the flattened silhouette on the tangent plane of the rolling collider.
		position = -local_up * (1.0 + lowest) * scale.x


static func invalid_field(config: Dictionary) -> String:
	if typeof(config.get("material")) != TYPE_DICTIONARY:
		return "material"
	var material: Dictionary = config.material
	for field: String in MATERIAL_COLORS:
		var value: Variant = material.get(field)
		if typeof(value) != TYPE_STRING or not Color.html_is_valid(value) or Color(value).a < 1.0:
			return "material." + field
	for field: String in MATERIAL_RANGES:
		var value: Variant = material.get(field)
		var bounds: Array = MATERIAL_RANGES[field]
		if not (value is float or value is int) or not is_finite(value) \
				or value < bounds[0] or value > bounds[1]:
			return "material." + field
	return ""


static func build(config: Dictionary, radius_m: float) -> Surface:
	var rock := Surface.new()
	rock.name = "RockSurface"
	rock.scale = Vector3.ONE * radius_m
	rock.mesh = _make_mesh()
	rock.support_vertices = rock.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	rock.align_to_support(Vector3.UP)
	var material := ShaderMaterial.new()
	material.shader = RockShader
	for field: String in MATERIAL_COLORS:
		material.set_shader_parameter(field, Color(config.material[field]))
	for field: String in MATERIAL_RANGES:
		material.set_shader_parameter(field, config.material[field])
	rock.material_override = material
	_add_flowers(rock)
	return rock


static func _make_mesh() -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 64
	sphere.rings = 40
	var arrays := sphere.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in vertices.size():
		var direction := vertices[i].normalized()
		var across := Vector3.UP.cross(direction).normalized() if absf(direction.y) < 0.99 else Vector3.RIGHT
		var around := direction.cross(across).normalized()
		var dx := _surface_point((direction + across * 0.003).normalized()) \
				- _surface_point((direction - across * 0.003).normalized())
		var dy := _surface_point((direction + around * 0.003).normalized()) \
				- _surface_point((direction - around * 0.003).normalized())
		var point := _surface_point(direction)
		var plane := _facet(direction)
		vertices[i] = point
		# Flat per-facet shading keeps the cut planes readable; the face of the
		# rock shades smoothly so the eye sockets are not split by a crease.
		normals[i] = dx.cross(dy).normalized().lerp(
				Vector3(plane.x, plane.y, plane.z), 1.0 - _eye_blend(point))
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _eye_blend(point: Vector3) -> float:
	if point.z <= 0.45:
		return 0.0
	var planar := Vector2(absf(point.x), point.y) - EYE_CENTER
	return 1.0 - smoothstep(0.55, 1.0, (planar / (EYE_RADII * 2.1)).length())


# Radius of the nearest convex facet: the body is the intersection of FACET_COUNT
# half spaces, so each direction lands on one broad cut plane.
static func _facet(direction: Vector3) -> Vector4:
	var nearest := Vector4(direction.x, direction.y, direction.z, 1.0)
	var reach := 8.0
	for plane in _facet_planes():
		var facing := direction.x * plane.x + direction.y * plane.y + direction.z * plane.z
		if facing > 0.02:
			var distance := plane.w / facing
			if distance < reach:
				reach = distance
				nearest = plane
	return Vector4(nearest.x, nearest.y, nearest.z, reach)


static func _facet_planes() -> Array[Vector4]:
	if not _planes.is_empty():
		return _planes
	for i in FACET_COUNT:
		var y := 1.0 - 2.0 * (float(i) + 0.5) / float(FACET_COUNT)
		var ring := sqrt(maxf(1.0 - y * y, 0.0))
		var azimuth := float(i) * 2.399963
		var normal := Vector3(cos(azimuth) * ring, y, sin(azimuth) * ring)
		normal += Vector3(_hash(i * 3 + 1), _hash(i * 3 + 2), _hash(i * 3 + 3)) * 0.42
		_planes.append(Vector4(normal.normalized().x, normal.normalized().y,
				normal.normalized().z, 1.0 + 0.030 * (_hash(i) - 0.5)))
	return _planes


static func _hash(index: int) -> float:
	var value := sin(float(index) * 12.9898 + 78.233) * 43758.5453
	return value - floorf(value)


static func _surface_point(direction: Vector3) -> Vector3:
	var cut := _facet(direction)
	var chips := sin(direction.dot(Vector3(14.0, -8.0, 13.0))) \
			* cos(direction.dot(Vector3(6.0, 12.0, 13.0)))
	var point := direction * cut.w * (1.0 + 0.006 * chips)
	var waist := 1.026 - 0.105 * direction.y
	point.x *= waist
	point.z *= waist
	# Round the shoulder into a broad, shallow sole by clipping the last part of the lower hemisphere.
	point.y = point.y * 1.16 - 0.06
	var bevel := maxf(SOLE_BEVEL - absf(point.y - SOLE_Y), 0.0) / SOLE_BEVEL
	point.y = maxf(point.y, SOLE_Y) + SOLE_BEVEL * bevel * bevel * 0.25
	var sole := 1.0 - smoothstep(SOLE_Y, SOLE_Y + 0.08, point.y)
	point.y += 0.020 * sole * Vector2(point.x, point.z).length_squared()
	# Pinch the contact patch so the silhouette narrows into the ground.
	var taper := 1.0 - 0.15 * (1.0 - smoothstep(SOLE_Y, SOLE_Y + 0.34, point.y))
	point.x *= taper
	point.z *= taper
	if point.z > 0.45:
		var eye := (Vector2(absf(point.x), point.y) - EYE_CENTER) / EYE_RADII
		point.z -= 0.031 * (1.0 - smoothstep(0.24, 1.0, eye.length()))
	return point


static func _add_flowers(rock: MeshInstance3D) -> void:
	var petals: Array[Transform3D] = []
	var leaves: Array[Transform3D] = []
	var hearts: Array[Transform3D] = []
	var spread_by_flower: Array[float] = [0.61, 0.39, 0.49, 0.64]
	var size_by_flower: Array[float] = [0.138, 0.083, 0.103, 0.073]
	for i in spread_by_flower.size():
		var azimuth := -0.68 + float(i) * 2.18
		var spread := spread_by_flower[i]
		var size := size_by_flower[i]
		var normal := Vector3(spread * sin(azimuth), sqrt(1.0 - spread * spread), spread * cos(azimuth))
		var up := Basis(Quaternion(Vector3.UP, normal))
		var anchor := _surface_point(normal)
		for j in 3:
			var turn := up.rotated(normal, azimuth + float(j) * TAU / 3.0)
			var at := anchor + turn.z * size * 0.75 + normal * size * 0.14
			var leaf := turn.rotated(turn.x, -0.18).scaled_local(Vector3(0.38, 0.12, 0.66) * size)
			leaves.append(Transform3D(leaf, at))
		for j in 5:
			var turn := up.rotated(normal, azimuth + float(j) * TAU / 5.0)
			var at := anchor + turn.z * size * 0.56 + normal * size * 0.34
			var petal := turn.rotated(turn.x, -0.25).scaled_local(Vector3(0.32, 0.16, 0.50) * size)
			petals.append(Transform3D(petal, at))
		var heart := up.scaled_local(Vector3(0.31, 0.20, 0.31) * size)
		hearts.append(Transform3D(heart, anchor + normal * size * 0.35))
	_add_buds(rock, "Leaves", leaves, Color("707b45"))
	_add_buds(rock, "Petals", petals, Color("eadfcd"))
	_add_buds(rock, "FlowerCenters", hearts, Color("c49648"))


static func _add_buds(rock: MeshInstance3D, label: String, poses: Array[Transform3D], color: Color) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 12
	sphere.rings = 5
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.78
	sphere.material = material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = sphere
	multimesh.instance_count = poses.size()
	for i in poses.size():
		multimesh.set_instance_transform(i, poses[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = label
	instance.multimesh = multimesh
	rock.add_child(instance)
