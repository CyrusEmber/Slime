extends RefCounted

## A patch and a flowering shrub can both append blossoms to one mesh.
## The socket is the base of the short pedicel. Local +Y faces out of the
## flower, local +X sets petal roll. Use a uniform basis scale.
const Parts := preload("res://scripts/gen/kingdom_parts.gd")
const UP := Vector3.UP
const RADIUS := 0.061

var _st := SurfaceTool.new()
var _indices: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
var _count := 0


func _init(surface: SurfaceTool = null, levels: Array[PackedInt32Array] = [], first := 0) -> void:
	if surface != null:
		_st = surface
		_indices = levels
		_count = first
		# Use the solid part of the frond shader, outside the card atlas.
		_st.set_custom(0, Color(0, 0, 0, 0))
		_st.set_uv2(Vector2(-1, 0)) # Optional blossom on a thicket.
		_st.set_uv(Vector2(0, 0.25))
		return
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Sedge's two-sided, vertex-colour path. Do not paint grass veins on petals.
	_st.set_uv(Vector2(0.0, -1.0))


func _point(p: Vector3, normal: Vector3, tint: Color) -> void:
	_st.set_normal(normal.normalized())
	_st.set_color(tint)
	_st.add_vertex(p)
	_count += 1


func _faces(first: int, corners: Array, level: int) -> void:
	for index: int in corners:
		_indices[level].append(first + index)


func finish() -> ArrayMesh:
	var arrays := _st.commit_to_arrays()
	arrays[Mesh.ARRAY_INDEX] = _indices[0]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [],
			{0.018: _indices[1], 0.044: _indices[2]})
	return mesh


func append_blossom(socket: Transform3D, pigment: Color, pedicel := 0.031) -> void:
	var scale := socket.basis.y.length()
	var up := socket.basis.y.normalized()
	var head := socket.origin + socket.basis.y * pedicel
	var rim := Parts.GOLD.darkened(0.12).srgb_to_linear()
	var pollen := Parts.GOLD.lightened(0.30).srgb_to_linear()
	var petal := pigment.srgb_to_linear()
	var green := Parts.MOSS.srgb_to_linear()
	var core := _count
	_point(head + up * 0.014 * scale, up, pollen)
	for i in 5:
		var ray := socket.basis.x.normalized().rotated(up, TAU * i / 5)
		_point(head + (ray * 0.015 + up * 0.001) * scale, up + ray * 0.52, rim)
	for i in 5:
		var a := i + 1
		var b := (i + 1) % 5 + 1
		for level in 2:
			_faces(core, [0, a, b], level)
	# Tapered green calyx joins the stem to the underside of the bowl.
	var cup := _count
	_point(socket.origin, up, green)
	for i in 3:
		var ray := socket.basis.x.rotated(up, TAU * i / 3)
		_point(head + ray * 0.013 + up * 0.003 * scale, ray - up, green.lightened(0.045))
	_faces(cup, [0, 1, 2, 0, 2, 3, 0, 3, 1], 0)
	_faces(cup, [0, 1, 2], 1)
	_faces(cup, [0, 1, 2], 2)
	for i in 5:
		var ray := socket.basis.x.normalized().rotated(up, TAU * i / 5)
		var side := ray.cross(up)
		var length := scale * RADIUS * (1.0 + 0.047 * sin(i * 4.3))
		var end := head + (ray + up * (0.24 + 0.06 * cos(i * 2.4))) * length
		var n := up - ray * 0.29
		var first := _count
		_point(head, up, rim)
		for sign_value: int in [-1, 1]:
			var wing := side * sign_value
			_point(head + (ray * 0.55 + wing * 0.34 + up * 0.105) * length,
					n - wing * 0.26, petal.lerp(rim, 0.23))
			_point(end + (wing * 0.29 - ray * 0.14) * length, n - wing * 0.14, petal)
			_point(end + wing * 0.147 * length, up - ray * 0.45, petal.lightened(0.055))
		_faces(first, [0, 1, 4, 1, 2, 4, 4, 2, 5, 2, 3, 5, 5, 3, 6], 0)
		_faces(first, [0, 2, 5, 2, 3, 5], 1)
		_faces(first, [0, 2, 5], 2)


func _stalk(foot: Vector3, socket: Vector3, ray: Vector3) -> void:
	var green := Parts.PINE.lerp(Parts.MOSS, 0.53).srgb_to_linear() * 2.5
	var shade := Parts.PINE.srgb_to_linear()
	var mid := foot.lerp(socket, 0.53) - ray * 0.024
	var first := _count
	for axis: Vector3 in [ray, ray.cross(UP)]:
		var side := axis * 0.0031
		for p: Vector3 in [foot, mid, socket]:
			var tint := shade if p == foot else green
			_point(p - side, UP - axis, tint)
			_point(p + side, UP + axis, tint)
		_faces(first, [0, 1, 2, 2, 1, 3, 2, 3, 4, 4, 3, 5], 0)
		for level in [1, 2]:
			_faces(first, [0, 1, 4, 4, 1, 5], level)
		first += 6
	for i in 4:
		var axis := ray.rotated(UP, 2.40 * i + 0.58)
		var base := mid if i == 3 else foot
		var reach: float = [0.14, 0.117, 0.102, 0.083][i]
		var tip := base + (axis + UP * (0.48 + 0.16 * i)) * reach
		var ridge := base.lerp(tip, 0.36) + UP * 0.22 * reach
		var shoulder := base.lerp(tip, 0.71) + UP * 0.16 * reach
		var side := axis.cross(UP) * reach * 0.24
		var n := UP - axis * 0.46
		first = _count
		_point(base, n, shade)
		_point(ridge - side, n - side * 14.0, green)
		_point(ridge + side, n + side * 14.0, green)
		_point(shoulder - side * 0.71, UP - side * 9.0, green)
		_point(shoulder + side * 0.71, UP + side * 9.0, green)
		_point(tip, UP + axis * 0.3, green.lightened(0.08))
		_faces(first, [0, 1, 2, 1, 3, 2, 2, 3, 4, 3, 5, 4], 0)
		if i < 2:
			_faces(first, [0, 1, 2, 1, 5, 2], 1)


static func patch() -> ArrayMesh:
	var flowers := new()
	for i in 4:
		var angle := i * 2.4
		var ray := Vector3.RIGHT.rotated(UP, angle)
		var foot := ray * sqrt(i * 0.011)
		var height: float = [0.47, 0.345, 0.408, 0.295][i]
		var socket := foot + ray * 0.09 + UP * height
		flowers._stalk(foot, socket, ray)
		var tilt: float = [0.42, 0.64, 0.49, 0.71][i]
		var scale: float = [1.0, 0.85, 0.96, 0.77][i]
		var basis := Basis(UP, angle) * Basis(Vector3.FORWARD, tilt) * Basis(UP, i * 1.76)
		flowers.append_blossom(Transform3D(basis.scaled(Vector3.ONE * scale), socket),
				Parts.GOLD.lightened(0.14) if i == 1 else Parts.PARCHMENT.lightened(0.62))
	return flowers.finish()
