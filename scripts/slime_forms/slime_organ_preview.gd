extends MeshInstance3D

## Lightweight soft appendage preview for the station chamber.
## The topology is authored procedurally. Ring positions are spring-driven so
## the appendage follows the chamber surface without touching the world body.
const SIDES := 8
const RINGS := 7
const STIFFNESS := 42.0
const DAMPING := 8.5

var kind := ""
var base := Vector3.ZERO
var direction := Vector3.FORWARD
var length := 0.5
var root_radius := 0.08
var phase := 0.0
var _rest := PackedVector3Array()
var _points := PackedVector3Array()
var _velocity := PackedVector3Array()
var _material: StandardMaterial3D


func setup(organ_kind: String, root: Vector3, axis: Vector3, extent: float,
		radius: float, tint: Color) -> void:
	kind = organ_kind
	base = root
	direction = axis.normalized()
	length = extent
	root_radius = radius
	_material = StandardMaterial3D.new()
	_material.albedo_color = tint
	_material.roughness = 0.3
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.albedo_color.a = 0.86
	_material.no_depth_test = kind != "tail"
	_material.render_priority = 12
	for ring in RINGS:
		var t := float(ring) / float(RINGS - 1)
		_rest.append(base + direction * length * t)
		_points.append(_rest[ring])
		_velocity.append(Vector3.ZERO)
	_rebuild_mesh()


func step(delta: float, body_offset: Vector3, body_orientation: Basis, elapsed: float) -> void:
	if _rest.is_empty():
		return
	var sway := Vector3.ZERO
	if kind == "tentacle":
		sway = Vector3(sin(elapsed * 2.1 + phase), cos(elapsed * 1.7 + phase),
			 sin(elapsed * 1.3 + phase * 0.7)) * 0.035
	else:
		sway = Vector3(sin(elapsed * 1.4 + phase), 0.0,
			 cos(elapsed * 1.1 + phase)) * 0.045
	for i in _points.size():
		var t := float(i) / float(RINGS - 1)
		var target := body_offset + body_orientation * (_rest[i] + sway * t * t)
		if i == 0:
			target = body_offset + body_orientation * base
		var acceleration := (target - _points[i]) * STIFFNESS - _velocity[i] * DAMPING
		_velocity[i] += acceleration * delta
		_points[i] += _velocity[i] * delta
	_rebuild_mesh()


func _rebuild_mesh() -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for ring in RINGS:
		var center := _points[ring]
		var tangent := direction
		if ring > 0:
			tangent = (_points[ring] - _points[ring - 1]).normalized()
		if tangent.is_zero_approx():
			tangent = direction
		var side := tangent.cross(Vector3.UP)
		if side.length_squared() < 0.01:
			side = tangent.cross(Vector3.RIGHT)
		side = side.normalized()
		var up := side.cross(tangent).normalized()
		var t := float(ring) / float(RINGS - 1)
		var radius := lerpf(root_radius, root_radius * 0.28, t)
		for side_id in SIDES:
			var angle := TAU * float(side_id) / float(SIDES)
			var normal := (side * cos(angle) + up * sin(angle)).normalized()
			vertices.append(center + normal * radius)
			normals.append(normal)
			uvs.append(Vector2(float(side_id) / SIDES, t))
	for ring in RINGS - 1:
		for side_id in SIDES:
			var a := ring * SIDES + side_id
			var b := ring * SIDES + (side_id + 1) % SIDES
			var c := (ring + 1) * SIDES + (side_id + 1) % SIDES
			var d := (ring + 1) * SIDES + side_id
			indices.append_array([a, b, c, a, c, d])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	result.surface_set_material(0, _material)
	mesh = result
