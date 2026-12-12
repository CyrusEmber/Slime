extends RefCounted

## Build each recipe variant once from Blender's indexed parts, in Godot metres.
const SOURCE := "res://assets/models/beach_parts.json"
const TYPES := {"stone": ["ledge", "split", "worn"], "grass": ["fan"], "palm": ["palm"]}
const RANGES := {
	"stone": {"width": [0.05, 8], "height": [0.05, 8], "depth": [0.05, 8], "roughness": [0, 0.15]},
	"ledge": {"beds": [2, 6], "rise": [0, 0.75], "dip": [-0.35, 0.35]},
	"split": {"gap": [0.01, 0.35], "lean": [-0.4, 0.55], "shard_height": [0.4, 1.25]},
	"worn": {"roundness": [0, 1], "waist": [0, 0.32]},
	"palm": {"height": [0.4, 12], "radius": [0.02, 1], "lean": [-1, 1], "bow": [-1, 1],
			"fronds": [5, 28], "span": [0.2, 5], "droop": [0, 0.8]},
	"fan": {"height": [0.03, 1.5], "width": [0.003, 0.25], "arch": [0.01, 1.5]},
}

var _parts: Dictionary
var _rng := RandomNumberGenerator.new()
var _surface := SurfaceTool.new()


static func invalid_field(kind: String, shape: Variant) -> String:
	if not shape is Dictionary or shape.get("type") not in TYPES[kind]:
		return "type"
	var limits: Dictionary = RANGES[shape.type].duplicate()
	limits["value"] = [0.2, 1.5]
	if kind == "stone":
		limits.merge(RANGES.stone)
	for key: String in shape:
		if key != "type" and not limits.has(key):
			return key
	for key: String in limits:
		var number: Variant = shape.get(key)
		if typeof(number) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(number):
			return key
		if number < limits[key][0] or number > limits[key][1]:
			return key
		if key in ["beds", "fronds"] and floorf(number) != number:
			return key
	return ""


func load_parts() -> bool:
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	if not source is Dictionary:
		return false
	for id: String in ["bed", "scarp", "shard", "worn", "bark", "root", "frond", "blade"]:
		if not source.has(id):
			return false
		var vertices := PackedVector3Array()
		for point: Array in source[id].points:
			vertices.append(Vector3(point[0], point[1], point[2]))
		_parts[id] = {"vertices": vertices, "indices": PackedInt32Array(source[id].indices)}
	return true


func build(entry: Dictionary, seed_value: int) -> Dictionary:
	_rng.seed = seed_value
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	match entry.kind:
		"stone":
			_rock(entry.shape)
		"grass":
			_grass(entry.shape, int(entry.blades))
		"palm":
			return _palm(entry.shape)
	return {"body": _surface.commit()}


func _add(id: String, deform: Callable, paint: Callable, smoothness: float) -> void:
	var points: PackedVector3Array = _parts[id].vertices
	var indices: PackedInt32Array = _parts[id].indices
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	normals.resize(points.size())
	for p in points:
		vertices.append(deform.call(p))
		colors.append(paint.call(p))
	var faces := PackedVector3Array()
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i + 1]]
		var c := vertices[indices[i + 2]]
		var normal := (c - a).cross(b - a).normalized()
		faces.append(normal)
		for j in 3:
			normals[indices[i + j]] += normal
	for i in indices.size():
		var k := indices[i]
		_surface.set_normal(faces[i / 3].lerp(normals[k].normalized(), smoothness).normalized())
		_surface.set_color(colors[k])
		_surface.add_vertex(vertices[k])


func _rock(s: Dictionary) -> void:
	var size := Vector3(s.width, s.height, s.depth)
	var phase := _rng.randf_range(0, TAU)
	var slope := _rng.randf_range(-0.13, 0.13)
	var paint := func(p: Vector3) -> Color:
		return Color("736354").srgb_to_linear().lerp(
				Color("c7b39a").srgb_to_linear(), smoothstep(-0.05, 0.84, p.y)) * float(s.value)
	# The fracture halves share the same shear. Open the seam only after shaping.
	var warp := func(p: Vector3) -> Vector3:
		var wave := sin(p.x * 7.0 + phase) * cos(p.z * 5.0 + phase + p.y * 3.0)
		p.y += p.z * slope + wave * float(s.roughness)
		p.x += p.y * slope * 0.65
		return p * size
	match s.type:
		"ledge":
			var beds := int(s.beds)
			for i in beds:
				var u := float(i) / (beds - 1)
				var depth := _rng.randf_range(0.86, 1.12)
				var shift := _rng.randf_range(-0.09, 0.09)
				var step := func(p: Vector3) -> Vector3:
					p.x = (i + 0.5 + p.x * 1.18) / beds - 0.5
					p.z = p.z * depth + shift
					p.y = p.y * (1.0 - s.rise * (1.0 - u)) + p.x * s.dip
					return warp.call(p)
				_add("bed", step, paint, 0.16)
		"split":
			var lean := float(s.lean) + _rng.randf_range(-0.07, 0.07)
			for id in ["scarp", "shard"]:
				var cut := func(p: Vector3) -> Vector3:
					if id == "shard":
						p.y *= s.shard_height
					p.x += lean * (p.y - 0.3) + (0.5 if id == "shard" else -0.5) * s.gap
					return warp.call(p)
				_add(id, cut, paint, 0.16)
		"worn":
			var shoulder := _rng.randf_range(0.26, 0.46)
			var erode := func(p: Vector3) -> Vector3:
				var v := p - Vector3.UP * 0.36
				var box := v / (2.0 * v.abs()[v.abs().max_axis_index()])
				v = box.lerp(v, s.roundness)
				var band := 1.0 - float(s.waist) * exp(-55.0 * pow(p.y - shoulder, 2))
				return warp.call(Vector3(v.x * band, v.y + 0.36, v.z * band))
			_add("worn", erode, paint, 0.64)


func _palm(s: Dictionary) -> Dictionary:
	var spine := func(t: float) -> Vector3:
		return Vector3(t * s.lean + 4.0 * t * (1.0 - t) * s.bow, t * s.height, 0)
	var stem := func(p: Vector3) -> Vector3:
		return spine.call(p.y) + Vector3(p.x, 0, p.z) * float(s.radius)
	var bark := func(p: Vector3) -> Color:
		var ridge := clampf((Vector2(p.x, p.z).length() - 0.85 + 0.25*p.y) * 3.2, 0, 1)
		return Color("67422d").srgb_to_linear().lerp(Color("b48a59").srgb_to_linear(), ridge)
	_add("bark", stem, bark, 0.42)
	for i in 9:
		var length := float(s.radius) * _rng.randf_range(2.9, 4.9)
		var basis := Basis(Vector3.UP, i * TAU / 9.0 + _rng.randf_range(-0.2, 0.2))
		var root := func(p: Vector3) -> Vector3:
			return basis * p * length + spine.call(p.y * length / s.height) * Vector3(1, 0, 1)
		_add("root", root, bark, 0.55)
	var trunk := _surface.commit()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var origin: Vector3 = spine.call(1.0)
	for i in int(s.fronds):
		var tier := float(i) / (int(s.fronds) - 1)
		var yaw := i * 2.39996 + _rng.randf_range(-0.14, 0.14)
		var length := float(s.span) * (1.1 - 0.38 * tier) * _rng.randf_range(0.88, 1.13)
		var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, -0.19 + tier * 0.98)
		var light := float(s.value) * _rng.randf_range(0.83, 1.17) * (0.78 + 0.42 * tier)
		var leaf := func(p: Vector3) -> Vector3:
			p.y -= s.droop * (1.0 - tier) * p.x * p.x
			return origin + basis * p * length
		var pigment := func(p: Vector3) -> Color:
			return Color("34592b").srgb_to_linear().lerp(
					Color("a6b44c").srgb_to_linear(), clampf(p.x, 0, 1)) * light
		_add("frond", leaf, pigment, 0.72)
	return {"trunk": trunk, "crown": _surface.commit()}


func _grass(s: Dictionary, blades: int) -> void:
	for i in blades:
		var u := float(i) / blades
		var axis := Basis(Vector3.UP, i * 2.39996 + _rng.randf_range(-0.24, 0.24))
		var height := float(s.height) * (1.0 - u * 0.48) * _rng.randf_range(0.7, 1.25)
		var light := float(s.value) * _rng.randf_range(0.72, 1.24)
		var curve := func(p: Vector3) -> Vector3:
			p.y = height * (p.y - u * p.x * 0.46)
			p.x = s.arch * (u * 0.2 + (0.18 + u) * p.x)
			p.z *= 0.5 * s.width
			return axis * p
		var pigment := func(p: Vector3) -> Color:
			return Color("253d1c").srgb_to_linear().lerp(
					Color("9cae43").srgb_to_linear(), p.y * p.y) * light
		_add("blade", curve, pigment, 0.65)
