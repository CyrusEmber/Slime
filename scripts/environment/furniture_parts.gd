extends RefCounted

## Bottom-centred, front along -X. UV0 is a repeating material chart in metres.
const SOURCE := "res://assets/models/furniture_parts.json"
const TYPES := ["bed", "oven", "table", "bench", "cupboard", "chest", "counter",
		"chair", "bowl", "mallet", "ledger"]
const OAK := Color("86604a")
const EDGE := Color("674535")
const BEAM := Color("39282a")
const GOLD := Color("d7a04f")
const PINE := Color("38462e")
const WINE := Color("8c3031")
const CLOTH := Color("dec499")
const ASH := Color("a69987")
const STONE := Color("80726b")

var _templates: Dictionary
var _surface: SurfaceTool
var _rng := RandomNumberGenerator.new()
var _alt := false
var _finish: Color


static func invalid_field(shape: Variant) -> String:
	if not shape is Dictionary or shape.get("type") not in TYPES:
		return "type"
	var size: Variant = shape.get("size")
	if not size is Array or size.size() != 3:
		return "size"
	for value in size:
		if typeof(value) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(value) or value <= 0 or value > 4:
			return "size"
	if shape.type in ["table", "bench", "counter"]:
		var count: Variant = shape.get("boards")
		var top: Variant = shape.get("top")
		if typeof(count) not in [TYPE_FLOAT, TYPE_INT] or count != floorf(count) or count < 2 or count > 8:
			return "boards"
		if typeof(top) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(top) or top < 0.05 or top > 0.14:
			return "top"
		if size[1] - top < 0.62 or size[0] < 0.5 or size[2] < 0.8:
			return "size"
	elif shape.type == "bowl":
		if not Vector3(size[0], size[1], size[2]).is_equal_approx(Vector3(0.246, 0.091, 0.246)):
			return "size"
	elif shape.type == "oven":
		if size[0] < 0.7 or size[1] < 1.3 or size[2] < 1.0:
			return "size"
	elif shape.type in ["mallet", "ledger"]:
		if size[0] < 0.16 or size[1] < 0.05 or size[2] < 0.24:
			return "size"
	elif shape.type == "bed" and (size[0] < 0.68 or size[2] < 1.45):
		return "size"
	elif size[0] < 0.42 or size[1] < (0.8 if shape.type == "chair" else 0.44) or size[2] < 0.42:
		return "size"
	return ""


func load_parts() -> bool:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	if not data is Dictionary:
		return false
	for name in ["leg", "bowl"]:
		var rows: Variant = data.get(name)
		if not rows is Array or rows.is_empty() or rows.size() % 15 != 0:
			return false
		for value in rows:
			if typeof(value) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(value):
				return false
	_templates = data
	return true


func build(entry: Dictionary, seed_value: int, index: int) -> Dictionary:
	var shape: Dictionary = entry.shape
	var size := Vector3(shape.size[0], shape.size[1], shape.size[2])
	_rng.seed = seed_value
	_alt = index % 2 == 1
	_finish = PINE if _alt else WINE
	_surface = SurfaceTool.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	match shape.type:
		"bed":
			_bed(size)
		"table", "bench":
			_table(size, shape)
		"counter", "cupboard", "chest":
			_storage(size, shape)
		"oven":
			_oven(size)
		"chair":
			_chair(size)
		"bowl":
			_turned("bowl", Vector3.ZERO, ASH)
		"mallet":
			_board(Vector3(0, size.y / 2, 0), Vector3(0.038, 0.038, size.z), OAK)
			_board(Vector3(0, size.y / 2, -size.z / 2 + 0.079), Vector3(size.x, size.y, 0.095), BEAM)
		"ledger":
			_board(Vector3.UP * size.y / 2, size - Vector3(0.017, 0.022, 0.019), CLOTH)
			for y in [0.0055, size.y - 0.0055]:
				_board(Vector3(0, y, 0), Vector3(size.x, 0.011, size.z), WINE)
			_board(Vector3(size.x / 2 - 0.009, size.y / 2, 0), Vector3(0.018, size.y, size.z), EDGE)
	_surface.index()
	_surface.generate_tangents()
	var mesh := _surface.commit()
	if shape.has("top"):
		mesh.set_meta("support", Rect2(-size.x / 2, -size.z / 2, size.x, size.z))
	return {"body": [mesh] as Array[ArrayMesh]}


func _vertex(p: Vector3, uv: Vector2, normal: Vector3, color: Color) -> void:
	_surface.set_color(color)
	_surface.set_normal(normal)
	_surface.set_uv(uv)
	_surface.add_vertex(p)


func _turned(name: String, origin: Vector3, tint: Color) -> void:
	var data: Array = _templates[name]
	for i in range(0, data.size(), 15):
		var points := PackedVector3Array()
		var chart := PackedVector2Array()
		for j in range(i, i + 15, 5):
			points.append(origin + Vector3(data[j], data[j + 1], data[j + 2]))
			var uv := Vector2(data[j + 3], data[j + 4])
			chart.append(Vector2(uv.y, -uv.x) if name == "leg" else uv)
		var n := (points[1] - points[0]).cross(points[2] - points[0]).normalized()
		for k in [0, 2, 1]:
			_vertex(points[k], chart[k], n, tint.srgb_to_linear())


# Extrude a chamfered section. Split at each hard edge and keep U along the grain.
func _board(p: Vector3, size: Vector3, tint: Color, turn := Basis.IDENTITY) -> void:
	var axis := size.max_axis_index()
	var along := turn[axis]
	var right := turn[(axis + 1) % 3]
	var up := turn[(axis + 2) % 3]
	var a := size[(axis + 1) % 3] / 2
	var b := size[(axis + 2) % 3] / 2
	var r := minf(0.009, minf(a, b) * 0.32)
	var length := size[axis]
	var end := along * length
	var base := p - end / 2
	var color := (tint * _rng.randf_range(0.93, 1.04)).srgb_to_linear()
	# Furniture uses vertex alpha as grain strength, independent of opacity.
	color.a = 0.08 if tint in [CLOTH, ASH, GOLD, WINE, PINE] else 1.0
	var section := PackedVector2Array([Vector2(-a+r, -b), Vector2(a-r, -b), Vector2(a, -b+r),
			Vector2(a, b-r), Vector2(a-r, b), Vector2(-a+r, b), Vector2(-a, b-r), Vector2(-a, -b+r)])
	var v := 0.0
	for i in 8:
		var s := section[i]
		var t := section[(i+1) % 8]
		var x := base + right * s.x + up * s.y
		var y := base + right * t.x + up * t.y
		var n := (y - x).cross(along).normalized()
		var next := v + s.distance_to(t)
		var corners := [x, y, y + end, x + end]
		var chart := [Vector2(0, -v), Vector2(0, -next), Vector2(length, -next), Vector2(length, -v)]
		for k in [0, 2, 1, 0, 3, 2]:
			_vertex(corners[k], chart[k], n, color)
		v = next
		_vertex(base, Vector2.ZERO, -along, color)
		_vertex(x, Vector2(s.x, -s.y), -along, color)
		_vertex(y, Vector2(t.x, -t.y), -along, color)
		_vertex(base + end, Vector2.ZERO, along, color)
		_vertex(y + end, t, along, color)
		_vertex(x + end, s, along, color)


func _top(size: Vector3, shape: Dictionary) -> void:
	var count := int(shape.boards) + int(_alt)
	var plank := size.x / count
	for i in count:
		var x := (i + 0.5) * plank - size.x / 2
		_board(Vector3(x, size.y - shape.top / 2, 0), Vector3(plank, shape.top, size.z), OAK)


func _table(size: Vector3, shape: Dictionary) -> void:
	_top(size, shape)
	var h: float = size.y - shape.top
	var x := size.x / 2 - 0.105
	var z := size.z / 2 - 0.11
	for side: int in [-1, 1]:
		for edge: int in [-1, 1]:
			var foot := Vector3(side * x, 0, edge * z)
			if shape.type == "table" and is_equal_approx(h, 0.63):
				_turned("leg", foot, EDGE)
			else:
				_board(foot + Vector3.UP * h / 2, Vector3(0.11, h, 0.11), EDGE)
		_board(Vector3(side * x, h - 0.057, 0), Vector3(0.058, 0.114, 2 * z), EDGE)
		_board(Vector3(0, h - 0.057, side * z), Vector3(2 * x, 0.114, 0.058), EDGE)
		if shape.type == "bench":
			_board(Vector3(0, 0.18, side * z), Vector3(2 * x, 0.086, 0.083), OAK)
	if shape.type == "bench":
		_board(Vector3(0, 0.18, 0), Vector3(0.084, 0.105, 2 * z), EDGE)


func _chair(size: Vector3) -> void:
	var h := size.y * 0.49
	_board(Vector3(0, h, 0), Vector3(size.x, 0.058, size.z), OAK)
	for side: int in [-1, 1]:
		var z := side * (size.z / 2 - 0.048)
		_board(Vector3(-size.x / 2 + 0.048, h / 2, z), Vector3(0.063, h, 0.063), EDGE)
		_board(Vector3(size.x / 2 - 0.033, size.y / 2, z), Vector3(0.066, size.y, 0.066), EDGE)
	if _alt:
		for i in [-1, 0, 1]:
			_board(Vector3(size.x / 2 - 0.033, (size.y + h) / 2, i * size.z * 0.21),
					Vector3(0.04, size.y - h - 0.06, 0.043), EDGE)
	for y in [size.y - 0.072, h + 0.14]:
		_board(Vector3(size.x / 2 - 0.034, y, 0), Vector3(0.045, 0.098, size.z - 0.07), _finish)


func _bed(s: Vector3) -> void:
	var x := s.x / 2
	var z := s.z / 2
	var h := s.y
	for side: int in [-1, 1]:
		for edge: int in [-1, 1]:
			var leg := h if edge < 0 else h * 0.65
			_board(Vector3(side * (x - 0.045), leg / 2, edge * (z - 0.045)), Vector3(0.09, leg, 0.09), EDGE)
		_board(Vector3(side * (x - 0.035), 0.19, 0), Vector3(0.07, 0.12, s.z - 0.12), OAK)
	_board(Vector3(0, h * 0.69, -z + 0.038), Vector3(s.x - 0.12, h * 0.48, 0.076), OAK)
	_board(Vector3(0, 0.25, 0), Vector3(s.x - 0.09, 0.13, s.z - 0.18), CLOTH)
	var pillows := 2 if _alt else 1
	for i in pillows:
		var pitch := s.x * 0.8 / pillows
		_board(Vector3((i + 0.5) * pitch - s.x * 0.4, 0.374, -s.z * 0.32),
				Vector3(pitch - 0.024, 0.118, s.z * 0.2), ASH)
	_board(Vector3(0, 0.326, s.z * 0.125), Vector3(s.x - 0.066, 0.07, s.z * 0.625), _finish)
	for end in [-0.136, 0.37]:
		_board(Vector3(0, 0.367, s.z * end), Vector3(s.x - 0.074, 0.012, 0.05), CLOTH)


func _storage(s: Vector3, shape: Dictionary) -> void:
	var h := s.y - 0.1
	var x := s.x / 2
	var z := s.z / 2
	if shape.type == "counter":
		_top(s, shape)
	elif shape.type == "chest":
		_board(Vector3(0, h + 0.041, 0), Vector3(s.x, 0.082, s.z), OAK)
	else:
		_board(Vector3(0, h + 0.05, 0), Vector3(s.x, 0.1, s.z), OAK)
	_board(Vector3(0.04, h / 2, 0), Vector3(s.x - 0.12, h, s.z - 0.07), EDGE)
	var count := (4 if _alt else 3) if shape.type == "cupboard" else 1
	for i in count:
		var y := h * (i + 0.5) / count
		var face := _finish if shape.type == "cupboard" else OAK
		_board(Vector3(-x + 0.075, y, 0), Vector3(0.05, h / count - 0.03, s.z - 0.17), face)
		for side: int in [-1, 1]:
			_board(Vector3(-x + 0.025, y, side * z * 0.43), Vector3(0.05, 0.048, 0.1), GOLD)
	for side: int in [-1, 1]:
		_board(Vector3(-x + 0.068, h / 2, side * (z - 0.054)), Vector3(0.09, h, 0.085), BEAM)
		if shape.type == "chest":
			_board(Vector3(-x + 0.028, h * 0.53, side * z * 0.72), Vector3(0.045, h, 0.055), BEAM)
			_board(Vector3(0, s.y - 0.009, side * z * 0.72), Vector3(s.x, 0.018, 0.055), BEAM)
	if shape.type == "chest" and _alt:
		_board(Vector3(-x + 0.027, h * 0.68, 0), Vector3(0.04, 0.185, 0.15), BEAM)
		_board(Vector3(-x + 0.008, h * 0.71, 0), Vector3(0.016, 0.078, 0.058), GOLD)
	if shape.type == "counter":
		for i in 5:
			_board(Vector3(-x + 0.04, h * 0.45, (i - 2) * s.z / 6),
					Vector3(0.025, h * 0.73, 0.043), EDGE)


func _oven(s: Vector3) -> void:
	var x := s.x / 2
	var z := s.z / 2
	var h := s.y
	var brick := STONE if _alt else ASH
	_board(Vector3(0, 0.24, 0), Vector3(s.x - 0.08, 0.48, s.z - 0.06), STONE)
	_board(Vector3(0, 0.53, 0), Vector3(s.x, 0.1, s.z), ASH)
	_board(Vector3(x - 0.13, 0.85, 0), Vector3(0.18, 0.54, s.z - 0.13), BEAM)
	for side: int in [-1, 1]:
		for row in 3:
			_board(Vector3(0, 0.67 + row * 0.18, side * (z - 0.14)),
					Vector3(s.x - 0.08, 0.18, 0.22), brick if row % 2 else STONE)
		_board(Vector3(-0.07, 0.628, side * 0.109), Vector3(0.39, 0.096, 0.102), BEAM)
	_board(Vector3(0, (h + 1.02) / 2, 0), Vector3(s.x - 0.09, h - 1.22, s.z - 0.07), brick)
	_board(Vector3(0, h - 0.05, 0), Vector3(s.x, 0.1, s.z), ASH)
	var count := 9 if _alt else 7
	for i in count:
		var angle := (i - (count - 1) / 2.0) * 2.66 / count
		var p := Vector3(-x + 0.044, 0.82 + 0.35 * cos(angle), 0.35 * sin(angle))
		_board(p, Vector3(0.088, 0.14, 0.917 / count), ASH if i % 2 else STONE, Basis(Vector3.RIGHT, angle))
