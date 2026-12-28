extends RefCounted

## Build each recipe variant once from Blender's indexed parts, in Godot metres.
const ShoreRock = preload("res://scripts/environment/shore_rock.gd")
const Cards = preload("res://scripts/environment/tree_cards.gd")
const SOURCE := "res://assets/models/beach_parts.json"
# Bark UV2.x selects the painted grain. Root dimensions are relative to stem radius.
const TIMBER := {
	"oak": {"tag": 4, "dark": "604638", "light": "ab8666", "width": 1.17, "flare": 0.62, "roots": Vector3(1.12, 3.5, 3.7)},
	"pine": {"tag": 5, "dark": "502f28", "light": "9c5c3b", "width": 0.91, "flare": 0.33, "roots": Vector3(0.89, 2.3, 2.5)},
	"shore_pine": {"tag": 6, "dark": "625043", "light": "b69976", "width": 1.04, "flare": 0.52, "roots": Vector3(1.24, 2.8, 3.1)},
	"willow": {"tag": 7, "dark": "655648", "light": "bda68a", "width": 0.98, "flare": 0.42, "roots": Vector3(1.09, 2.4, 2.7)},
	"cypress": {"tag": 8, "dark": "412e26", "light": "795040", "width": 0.86, "flare": 0.23, "roots": Vector3(0.72, 2.0, 2.1)},
}
const TYPES := {
	"tree": ["oak", "pine", "cypress", "willow", "shore_pine"],
	"stone": ["rock", "ledge", "split", "worn"], "grass": ["fan", "meadow", "reed"],
	"palm": ["palm"], "shell": ["shell"], "deadwood": ["log"],
}
const RANGES := {
	"tree": {"height": [2, 14], "radius": [0.05, 0.8], "span": [0.3, 5],
			"lean": [0, 1], "branches": [4, 14]},
	"deadwood": {"height": [0.4, 6.0], "radius": [0.02, 0.5]},
	"shell": {"width": [0.01, 0.5], "length": [0.01, 0.5], "height": [0.003, 0.2]},
	"stone": {"width": [0.05, 8], "height": [0.05, 8], "depth": [0.05, 8], "roughness": [0, 0.15]},
	"palm": {"height": [0.4, 12], "radius": [0.02, 1], "lean": [-1, 1], "bow": [-1, 1],
			"fronds": [5, 28], "span": [0.2, 5], "droop": [0, 0.8]},
	"grass": {"height": [0.03, 1.5], "width": [0.003, 0.25], "arch": [0.01, 1.5]},
}
const ROCK_OPTIONS := {
	"beds": [1, 6], "rise": [0, 0.75], "dip": [-0.35, 0.35],
	"gap": [0, 0.35], "lean": [-0.4, 0.55], "shard_height": [0.4, 1.25],
	"roundness": [0, 1], "waist": [0, 0.32], "moss": [0, 1], "joint_depth": [0, 0.16],
	"edge_chips": [0, 1],
}

const TREE_ROOT_COUNT := 5

var _parts: Dictionary
var _rng := RandomNumberGenerator.new()
var native_grass := false
var _surfaces: Array[SurfaceTool] = []
var _forest_wood := false
var _part_ranges := {}
var _vertex_count := 0
var _saturation := 1.0


static func invalid_field(kind: String, shape: Variant) -> String:
	if not shape is Dictionary or shape.get("type") not in TYPES[kind]:
		return "type"
	var limits: Dictionary = RANGES[kind].duplicate()
	limits["value"] = [0.2, 1.5]
	if shape.has("saturation"):
		limits["saturation"] = [0.0, 1.0]
	if kind == "tree" and shape.has("card_scale"):
		limits["card_scale"] = [0.5, 1.5]
	if shape.type in ["pine", "shore_pine"]:
		var controls := {"droop": [0.0, 0.4], "spray_spread": [0.18, 0.5],
				"taper": [0.0, 1.0], "needle_aspect": [0.25, 1.0]}
		for key in controls:
			if shape.has(key):
				limits[key] = controls[key]
	if kind == "grass":
		if shape.has("blooms"):
			limits["blooms"] = [0, 4]
		if shape.has("droop"):
			limits["droop"] = [0.0, 1.0]
		if shape.has("bloom_size"):
			limits["bloom_size"] = [0.05, 0.30]
	if kind == "palm":
		if shape.has("fibres"):
			limits["fibres"] = [0.0, 1.0]
		if shape.has("bark_relief"):
			limits["bark_relief"] = [0.0, 1.5]
		if shape.has("root_span"):
			limits["root_span"] = [0.06, 2.0]
		if shape.has("leaflet_span"):
			limits["leaflet_span"] = [0.4, 1.8]
	if kind == "stone":
		# Old names remain valid. All rock controls compose on any preset.
		for key: String in ROCK_OPTIONS:
			if shape.has(key):
				limits[key] = ROCK_OPTIONS[key]
	for key: String in shape:
		if key != "type" and not limits.has(key):
			return key
	for key: String in limits:
		var number: Variant = shape.get(key)
		if not _is_number(number):
			return key
		if number < limits[key][0] or number > limits[key][1]:
			return key
		if key in ["beds", "fronds", "blooms", "branches"] and floorf(number) != number:
			return key
	return ""


func load_parts() -> bool:
	var field := decode_parts(JSON.parse_string(FileAccess.get_file_as_string(SOURCE)))
	if not field.is_empty():
		push_error("%s: invalid %s" % [SOURCE, field])
		return false
	return true


# Check the exported channels before packing them. Packing would truncate fractional indices.
# Return the first broken field and keep the last complete set on a failed reload.
func decode_parts(source: Variant) -> String:
	if not source is Dictionary:
		return "part table"
	var parts := {}
	for id: String in ["rock", "bark", "fibres", "root", "frond", "blade", "daisy", "shell"]:
		var part: Variant = source.get(id)
		if not part is Dictionary:
			return id
		var vertices := _vectors(part.get("points"))
		if vertices.is_empty():
			return id + ".points"
		var indices: Variant = part.get("indices")
		if not indices is Array or indices.is_empty() or indices.size() % 3 != 0:
			return id + ".indices"
		for index in indices:
			if not _is_number(index) or index < 0 or index >= vertices.size() or floorf(index) != index:
				return id + ".indices"
		parts[id] = {"vertices": vertices, "indices": PackedInt32Array(indices)}
		if id not in ["rock", "shell"]:
			var levels: Variant = part.get("lods")
			if not levels is Array or levels.size() != 2:
				return id + ".lods"
			var previous: int = indices.size()
			var lower: Array[PackedInt32Array] = []
			for level in levels:
				if not level is Array or level.is_empty() or level.size() >= previous or level.size() % 3 != 0:
					return id + ".lods"
				for index in level:
					if not _is_number(index) or index < 0 or index >= vertices.size() or floorf(index) != index:
						return id + ".lods"
				lower.append(PackedInt32Array(level))
				previous = level.size()
			parts[id]["lods"] = lower
		if id in ["blade", "frond"]:
			var leaf := _vectors(part.get("leaf"))
			if leaf.size() != vertices.size():
				return id + ".leaf"
			parts[id]["leaf"] = leaf

	var count: Variant = source.fibres.get("strand_count")
	var index_count: int = parts.fibres.indices.size()
	if not _is_number(count) or count < 1 or count > index_count or floorf(count) != count:
		return "fibres.strand_count"
	if index_count % (int(count) * 3) != 0:
		return "fibres.strand_count"
	parts.fibres["strand_count"] = int(count)
	for level in parts.fibres.lods:
		if level.size() % (int(count) * 3) != 0:
			return "fibres.lods"

	var size := 6 * ShoreRock.STRIDE * ShoreRock.STRIDE
	var triangles := 6 * ShoreRock.GRID * ShoreRock.GRID * 2
	if parts.rock.vertices.size() != size or parts.rock.indices.size() != triangles * 3:
		return "rock grid"
	var coords: Variant = source.rock.get("uv")
	var chips: Variant = source.rock.get("chips")
	if not coords is Array or coords.size() != size:
		return "rock.uv"
	if not chips is Array or chips.size() != size:
		return "rock.chips"
	var uv := PackedVector2Array()
	for pair in coords:
		if not _valid_row(pair, 2) or pair[0] < 0 or pair[0] > 1 or pair[1] < 0 or pair[1] > 1:
			return "rock.uv"
		uv.append(Vector2(pair[0], pair[1]))
	for chip in chips:
		if not _is_number(chip) or chip < 0 or chip >= 1:
			return "rock.chips"
	parts.rock["uv"] = uv
	parts.rock["chips"] = PackedFloat32Array(chips)
	_parts = parts
	return ""


static func _vectors(rows: Variant) -> PackedVector3Array:
	var result := PackedVector3Array()
	if rows is Array:
		for row in rows:
			if not _valid_row(row, 3):
				return PackedVector3Array()
			var point := Vector3(row[0], row[1], row[2])
			if not point.is_finite():
				return PackedVector3Array()
			result.append(point)
	return result


static func _valid_row(row: Variant, size: int) -> bool:
	if not row is Array or row.size() != size:
		return false
	for value in row:
		if not _is_number(value):
			return false
	return true


static func _is_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(value)


func _begin(levels: int, forest_wood := false) -> void:
	_forest_wood = forest_wood
	if forest_wood:
		levels += 2
	_surfaces.clear()
	_part_ranges = {}
	_vertex_count = 0
	for i in levels:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surfaces.append(surface)


func _commit(tangents := false) -> Array[ArrayMesh]:
	var meshes: Array[ArrayMesh] = []
	for surface in _surfaces:
		if tangents:
			surface.generate_tangents()
		meshes.append(surface.commit())
	if _forest_wood:
		# Keep the source level used for collisions intact.
		var far: ArrayMesh = meshes.pop_back()
		var mid: ArrayMesh = meshes.pop_back()
		meshes.back().set_meta(&"forest_trunks", [mid, far])
	if not _part_ranges.is_empty():
		meshes[0].set_meta(&"part_ranges", _part_ranges)
	return meshes


func build(entry: Dictionary, seed_value: int, index: int) -> Dictionary:
	return build_variant(entry, seed_value, index, false)


func build_variant(entry: Dictionary, seed_value: int, index: int, forest: bool) -> Dictionary:
	_rng.seed = seed_value
	_saturation = entry.shape.get("saturation", 1.0)
	if entry.kind == "stone":
		return {"body": ShoreRock.new().build(_parts.rock, entry.shape, seed_value)}
	var indexed: bool = native_grass and entry.kind == "grass"
	_begin(1 if indexed or entry.kind == "shell" else 3, forest and entry.kind == "tree")
	match entry.kind:
		"tree":
			return _tree(entry.shape, forest)
		"deadwood":
			_deadwood(entry.shape)
			return {"body": _commit(true)}
		"shell":
			_shell(entry.shape)
		"grass":
			if entry.shape.type == "meadow":
				_meadow_grass(entry.shape, int(entry.blades))
			else:
				_grass(entry.shape, int(entry.blades))
				if entry.shape.type == "reed" and index == 0:
					_reed_plume(entry.shape)
			if index == 0:
				var heading := _rng.randf() * TAU
				for i in int(entry.shape.get("blooms", 0)):
					_daisy(entry.shape, heading + 2.39996 * i, i)
		"palm":
			return _palm(entry.shape)
	if indexed:
		var mesh := preload("res://scripts/render/grass_indices.gd").commit(_surfaces[0], _parts, _part_ranges, _vertex_count)
		if not mesh.has_meta(&"part_ranges"):
			mesh.set_meta(&"part_ranges", _part_ranges)
		return {"body": [mesh] as Array[ArrayMesh]}
	return {"body": _commit()}


func _add(id: String, deform: Callable, paint: Callable, smoothness: float, grain := -1.0,
		adjust_normal := Callable(), samples: Cards.Samples = null) -> void:
	# The plume reuses the blade template but has its own range, above the leaves.
	var template: Dictionary = _parts["blade" if id == "reed_plume" else id]
	var points: PackedVector3Array = template.vertices
	var indices: PackedInt32Array = template.indices
	if id == "fibres":
		var count: int = _parts.fibres.strand_count
		indices = indices.slice(0, roundi(count * grain) * (indices.size() / count))
		if indices.is_empty():
			return
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	var leaf: PackedVector3Array = template.get("leaf", PackedVector3Array())
	normals.resize(points.size())
	for i in points.size():
		var p := points[i]
		vertices.append(deform.call(p))
		var color: Color = paint.call(p)
		if not leaf.is_empty() and leaf[i].z > 0.0:
			color *= leaf[i].z * lerpf(0.83, 1.24, leaf[i].x)
		var gray := color.get_luminance()
		color = Color(gray, gray, gray).lerp(color, _saturation)
		if grain >= 0.0:
			color.a = grain
			# Unbent coordinates keep the grain running along a curved stem or root.
			if id == "root" and not template.get("axial", false):
				uvs.append(Vector2(p.z * 0.65, -p.x * 0.5))
			else:
				uvs.append(Vector2(atan2(-p.z, p.x) / TAU, -p.y * 1.65))
		colors.append(color)
	var faces := PackedVector3Array()
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i + 1]]
		var c := vertices[indices[i + 2]]
		var normal := (c - a).cross(b - a).normalized()
		faces.append(normal)
		for j in 3:
			normals[indices[i + j]] += normal
	if adjust_normal.is_valid():
		for i in vertices.size():
			normals[i] = adjust_normal.call(vertices[i], normals[i].normalized())
	# Share the deformation and smooth normals across LODs. Recompute the wrap
	# per emitted triangle so coarser bark rings still cross the short UV arc.
	# LOD0 emits one vertex per index. Keep each blade, root and frond identifiable.
	if samples:
		samples.blade(vertices, indices)
	else:
		if not _part_ranges.has(id):
			_part_ranges[id] = []
		_part_ranges[id].append(Vector2i(_vertex_count, indices.size()))
		_vertex_count += indices.size()
	var levels := _surfaces.size()
	if _forest_wood:
		levels -= 2
		# Beach trees reuse the root tube for forks after the five ground roots.
		# Adult oak has separate limb, branch and twig templates. Both grow bottom up.
		var limb := -1
		if id == "limb":
			limb = _part_ranges[id].size() - 1
		elif id == "root" and not template.get("axial", false):
			limb = _part_ranges[id].size() - 1 - TREE_ROOT_COUNT
		if id == "bark" or (limb >= 0 and limb < 4):
			if not template.has("trunks"):
				template.trunks = [_trunk_indices(template, id, false), _trunk_indices(template, id, true)]
			var proxy := _proxy_stem(vertices) if id == "bark" else vertices
			for tier in (2 if limb < 2 else 1):
				_emit(_surfaces[levels + tier], template.trunks[tier], proxy, uvs, colors, leaf,
						normals, PackedVector3Array(), smoothness, false)
	for level in range(2 if samples else 0, levels):
		var selected: PackedInt32Array = indices if level == 0 else template.lods[level - 1]
		if level > 0 and id == "fibres":
			var count: int = _parts.fibres.strand_count
			selected = selected.slice(0, roundi(count * grain) * (selected.size() / count))
		_emit(_surfaces[level], selected, vertices, uvs, colors, leaf, normals,
				faces if level == 0 else PackedVector3Array(), smoothness, id == "daisy")


func _proxy_stem(vertices: PackedVector3Array) -> PackedVector3Array:
	return vertices


# Reuse the deformed template rings, including the collar and both branch ends.
# The beach templates append separate bark flakes and rootlets after the main tube.
static func _trunk_indices(template: Dictionary, id: String, far: bool) -> PackedInt32Array:
	var axial: bool = template.get("axial", false)
	var points: PackedVector3Array = template.vertices
	var axis := 0 if not axial and id == "root" else 1
	var sides := 1
	while sides < points.size() and points[sides][axis] == points[0][axis]:
		sides += 1
	var last := 0
	while (last + 1) * sides < points.size() and points[last * sides][axis] < 1.0:
		last += 1
	# Preserve the flared base and sample both bends of the original stem.
	# At distance a single tapered segment connects each low fork to the crown.
	var rows := [0.0, 1.0] if far else [0.0, 0.5, 1.0]
	var radial := 3 if far else 4
	if id == "bark":
		rows = [0.0, 0.2, 0.67, 1.0] if far else [0.0, 0.12, 0.25, 0.42, 0.6, 0.78, 1.0]
		radial = 4 if far else 6
	var rings := PackedInt32Array()
	for t: float in rows:
		rings.append(roundi(t * last) * sides)
	var count := mini(sides, radial)
	var indices := PackedInt32Array()
	for row in range(1, rings.size()):
		for i in count:
			var a := roundi(float(i * sides) / count)
			var b := roundi(float((i + 1) * sides) / count) % sides
			if not axial:
				var swap := a
				a = b
				b = swap
			indices.append_array(PackedInt32Array([rings[row - 1] + a, rings[row - 1] + b,
					rings[row] + a, rings[row] + a, rings[row - 1] + b, rings[row] + b]))
	return indices


func _emit(surface: SurfaceTool, indices: PackedInt32Array, vertices: PackedVector3Array,
		uvs: PackedVector2Array, colors: PackedColorArray, leaf: PackedVector3Array,
		normals: PackedVector3Array, faces: PackedVector3Array, smoothness: float, flower: bool) -> void:
	for i in indices.size():
		var k := indices[i]
		if not uvs.is_empty():
			var uv := uvs[k]
			# Cross the repeating angle seam along the short arc of each triangle.
			uv.x -= roundf(uv.x - uvs[indices[i - i % 3]].x)
			surface.set_uv(uv)
		elif flower:
			surface.set_uv(Vector2(-1, 0))
		elif not leaf.is_empty():
			surface.set_uv(Vector2(leaf[k].x, leaf[k].y) if leaf[k].z > 0.0 else Vector2(-1, 0))
		var normal := normals[k].normalized()
		if not faces.is_empty():
			normal = faces[i / 3].lerp(normal, smoothness).normalized()
		surface.set_normal(normal)
		surface.set_color(colors[k])
		surface.add_vertex(vertices[k])


## Keep the fork positions for both the wood and the foliage pass. All
## dimensions are local to the recipe, before PCG applies its placement.
func _tree(s: Dictionary, forest: bool) -> Dictionary:
	var oak: bool = s.type in ["oak", "willow"]
	var height := float(s.height) * _rng.randf_range(0.96, 1.04)
	var span := float(s.span) * _rng.randf_range(0.91, 1.08)
	var radius := float(s.radius)
	var bend := float(s.lean) * _rng.randf_range(-1.0, 1.0)
	var style: Dictionary = TIMBER[s.type]
	var dark := Color(style.dark).srgb_to_linear()
	var light_bark := Color(style.light).srgb_to_linear()
	var spine := func(t: float) -> Vector3:
		if s.type == "willow":
			var lean := float(s.lean) * (1.9 * t + 0.38 * sin(t * TAU))
			return Vector3(lean, t * height, bend * sin(t * PI))
		if s.type == "shore_pine":
			var sweep := smoothstep(0.04, 0.81, t) * float(s.lean) * 1.68
			return Vector3(sweep + 0.22 * sin(t * TAU), t * height, bend * t * 0.38)
		return Vector3(t * bend, t * height, sin(t * TAU) * float(s.lean) * 0.35)
	var stem := func(p: Vector3) -> Vector3:
		var t := p.y * (0.83 if oak else 0.96)
		var foot := 1.0 - smoothstep(0.0, 0.23, p.y)
		var angle := atan2(p.z, p.x)
		var radial := Vector2(p.x, p.z)
		var width := radius * float(style.width) * (1.0 - smoothstep(0.14, 1.0, p.y) * 0.89)
		var flare := float(style.flare) * foot * foot * (1.0 + 0.26 * cos(5.0 * angle))
		var relief := 0.13 if s.type == "pine" else 0.045
		var flute := 0.056 * sin(7.0 * angle + p.y * (12.0 if s.type == "willow" else 2.5))
		radial = radial.normalized() * width * (1.0 + flare + flute + relief * (_bark_ridge(p) - 0.5))
		var center: Vector3 = spine.call(t)
		if s.type == "shore_pine":
			center.x -= 0.11 * sin(PI * clampf(t / 0.29, 0.0, 1.0))
		return center + Vector3(radial.x, minf(p.y, 0.0) * 4.0, radial.y)
	var bark := func(p: Vector3) -> Color:
		var grain := sin(7.0 * atan2(p.z, p.x) + 3.4 * p.y)
		var tone := dark.lerp(light_bark, 0.42 + 0.22 * grain + 0.25 * _bark_ridge(p))
		return tone * lerpf(0.71, 1.0, smoothstep(0.0, 0.13, p.y))
	var wood := func(p: Vector3) -> Color:
		return dark.lerp(light_bark, 0.31 + 0.3 * p.y + 0.09 * sin(p.z * 39))
	for surface in _surfaces:
		surface.set_uv2(Vector2(style.tag, height))
	_add("bark", stem, bark, 0.64, 0.72)
	for surface in _surfaces:
		surface.set_uv2(Vector2(style.tag, radius * 3.0))
	for i in TREE_ROOT_COUNT:
		var turn := Basis(Vector3.UP, i * TAU / TREE_ROOT_COUNT + _rng.randf_range(-0.32, 0.32))
		var size: Vector3 = style.roots * radius
		size.x *= _rng.randf_range(2.7, 4.1)
		if s.type == "shore_pine":
			size.x *= 1.0 - 0.24 * turn.x.x
		var root := func(p: Vector3) -> Vector3:
			var point := p * size
			# Follow the bent stem at the collar, then settle into the ground.
			var collar := 1.0 - smoothstep(0.0, 0.68, p.x)
			point.y += radius * (0.32 * collar - 0.08 - 0.48 * p.x * p.x)
			point.z *= 1.0 + 0.42 * collar
			point.z += sin(p.x * PI) * radius * (0.39 if s.type == "willow" else 0.18)
			var axis: Vector3 = spine.call(maxf(point.y, 0.0) / height)
			return turn * point + Vector3(axis.x, 0, axis.z) * collar
		var root_paint := func(p: Vector3) -> Color:
			return wood.call(p) * lerpf(0.97, 0.68, smoothstep(0.25, 0.76, p.x))
		_add("root", root, root_paint, 0.78, 0.52)
	var forks := PackedVector3Array()
	if oak:
		for i in int(s.branches):
			var tier: float = float(i) / (s.branches - 1)
			var turn := Basis(Vector3.UP, i * 2.4 + _rng.randf_range(-0.27, 0.27))
			var reach := span * (0.61 - 0.56 * tier * tier) * _rng.randf_range(0.78, 1.1)
			var base: Vector3 = spine.call(0.29 + 0.38 * tier)
			var joint: Vector3 = spine.call(0.56 + 0.3 * tier + _rng.randf_range(-0.05, 0.05))
			if s.type == "willow":
				reach = span * (0.73 - 0.58 * tier * tier) * (1.0 + turn.x.x * 0.14)
				joint = spine.call(0.63 + 0.19 * tier + _rng.randf_range(-0.04, 0.04))
			joint += turn.x * reach
			var limb := func(p: Vector3) -> Vector3:
				var arc := sin(p.x * PI)
				var offset := Vector3(arc * reach * 0.22, (p.y - 0.42 + p.x * 0.5) * radius * 2.2,
						p.z * radius * 2.45 + arc * bend * 0.46)
				return base.lerp(joint, p.x) + turn * offset
			_add("root", limb, wood, 0.73, 0.55)
			forks.append(joint)
	var trunk := _commit(true)
	var light := float(s.value) * _rng.randf_range(0.89, 1.12)
	if oak or s.type in ["pine", "shore_pine"]:
		var generator := preload("res://scripts/environment/woodland_crown.gd").new()
		return {"trunk": trunk, "crown": generator.build(s, forks, spine, span, height, light, _rng, forest)}
	_begin(3)
	var samples := Cards.Samples.new() if forest else null
	_cypress(s, spine, span, height, light, samples)
	if samples:
		var coarse := _surfaces[2].commit()
		samples.attach(coarse)
		return {"trunk": trunk, "crown": [coarse] as Array[ArrayMesh]}
	return {"trunk": trunk, "crown": _commit()}


func _cypress(s: Dictionary, spine: Callable, span: float, height: float, light: float,
		samples: Cards.Samples) -> void:
	for tier in int(s.branches):
		var f: float = float(tier) / (s.branches - 1)
		var reach := span * (1.0 - 0.9 * pow(f, 2.2))
		var count := 9 - int(f * 3)
		for i in count:
			var angle := tier * 2.4 + TAU * (i + _rng.randf_range(-0.23, 0.23)) / count
			var t := lerpf(0.13, 0.9, f) + _rng.randf_range(-0.035, 0.035)
			var base: Vector3 = spine.call(t)
			var length := reach * _rng.randf_range(0.74, 1.1)
			var lift := height * (0.23 - f * 0.11)
			for j in range(-1, 2):
				var turn := Basis(Vector3.UP, angle + 0.31 * j)
				var value := light * _rng.randf_range(0.87, 1.39)
				var spray := func(p: Vector3) -> Vector3:
					var u := 0.81 * p.x + 0.4 * p.y
					var width := (0.29 + 0.14 * sin(36.0 * u)) * p.z
					var y := lift * u - length * 0.13 * absf(j)
					return base + turn * Vector3(u * length, y, width * length)
				var tint := func(p: Vector3) -> Color:
					return Color("293523").srgb_to_linear().lerp(Color("748044").srgb_to_linear(),
							0.13 + f * 0.43 + p.x * 0.41) * value
				_add("blade", spray, tint, 0.72, -1.0, Callable(), samples)


func _palm(s: Dictionary) -> Dictionary:
	var relief := float(s.get("bark_relief", 1.0))
	var spine := func(t: float) -> Vector3:
		return Vector3(t * s.lean + 4.0 * t * (1.0 - t) * s.bow, t * s.height, 0)
	var stem := func(p: Vector3) -> Vector3:
		var slope: float = (s.lean + 4.0 * s.bow * (1.0 - 2.0 * p.y)) / s.height
		var normal := Vector3(1.0, -slope, 0).normalized()
		var projection := 1.0 + (relief - 1.0) * maxf(0, _bark_ridge(p) - 0.45) * 0.55
		return spine.call(p.y) + (normal * p.x + Vector3.BACK * p.z) * float(s.radius) * projection
	var bark := func(p: Vector3) -> Color:
		var ridge := _bark_ridge(p)
		var a := atan2(p.x, p.z)
		var fibre := 0.91 + 0.09 * sin(a * 17.0 + 8.0 * p.y)
		var wood := Color("52362a").srgb_to_linear().lerp(Color("b98355").srgb_to_linear(), ridge)
		var moss := smoothstep(0.17, 0.83, sin(5.0 * a + 8.0 * p.y) + 0.5 * cos(a * 13))
		moss *= 1.0 - smoothstep(0.085, 0.32, p.y)
		return wood.lerp(Color("647024").srgb_to_linear(), moss) * fibre
	var grain := float(s.get("fibres", 0.0))
	_add("bark", stem, bark, 0.56, grain)
	var straw := func(p: Vector3) -> Color:
		return bark.call(p).lerp(Color("d39a62").srgb_to_linear(), 0.48)
	_add("fibres", stem, straw, 0.38, grain)
	var root_paint := func(p: Vector3) -> Color:
		var top := smoothstep(0.02, 0.26, p.y) + 0.12 * cos(27 * p.z)
		return Color("533324").srgb_to_linear().lerp(Color("aa744b").srgb_to_linear(), top)
	for i in 9:
		var length := float(s.get("root_span", s.radius * 4.3)) * _rng.randf_range(0.58, 1.18)
		var basis := Basis(Vector3.UP, i * TAU / 9.0 + _rng.randf_range(-0.2, 0.2))
		var root := func(p: Vector3) -> Vector3:
			var cross_section := float(s.radius) * 4.1
			var offset := p * Vector3(length, cross_section, cross_section)
			offset.y += cross_section * 0.13 * sin(PI * p.x)
			return basis * offset + spine.call(offset.y / s.height) * Vector3(1, 0, 1)
		_add("root", root, root_paint, 0.65, grain * 0.64)
	var trunk := _commit(true)
	_begin(3)
	var origin: Vector3 = spine.call(1.0)
	var spread := float(s.get("leaflet_span", 1.0))
	for i in int(s.fronds):
		var tier := float(i) / (int(s.fronds) - 1)
		var yaw := i * 2.39996 + _rng.randf_range(-0.14, 0.14)
		var length := float(s.span) * (0.89 + 0.19 * sin(PI * tier) - 0.19 * tier) * _rng.randf_range(0.88, 1.13)
		var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, -0.20 + tier * 0.91)
		var light := float(s.value) * _rng.randf_range(0.82, 1.18) * (0.65 + 0.61 * tier)
		var curl := 0.36 * sin(i * 4.6)
		var leaf := func(p: Vector3) -> Vector3:
			p.z = (p.z + 0.036 * sin(p.x * 4.0)) * spread - 0.036 * sin(p.x * 4.0)
			p.y += curl * p.z * p.x
			p.y -= s.droop * (1.0 - tier) * p.x * p.x
			return origin + basis * p * length
		var pigment := func(p: Vector3) -> Color:
			return Color("21461f").srgb_to_linear().lerp(
					Color("8da63b").srgb_to_linear(), smoothstep(0.11, 1.12, p.x)) * light
		_add("frond", leaf, pigment, 0.82)
	return {"trunk": trunk, "crown": _commit()}


func _deadwood(s: Dictionary) -> void:
	# Reuse the bark relief without the palm root fan. The first ring is at -1/22.
	var bend := _rng.randf_range(0.36, 0.72)
	var wood := func(p: Vector3) -> Vector3:
		var t := (22.0 * p.y + 1.0) / 23.0
		var flare := 1.0 + 0.68 * pow(maxf(0.0, 1.0 - 5.0 * p.y), 2)
		var offset := Vector3(p.x / flare + bend * sin(PI * t), 0, p.z / flare)
		return Vector3.UP * t * float(s.height) + offset * float(s.radius)
	var paint := func(p: Vector3) -> Color:
		var a := atan2(p.z, p.x)
		var ridge := _bark_ridge(p)
		var brown := Color("52362a").srgb_to_linear().lerp(Color("aa744b").srgb_to_linear(), ridge)
		var moss := smoothstep(0.36, 1.18, sin(4.0 * a + 9.0 * p.y) + 0.42 * sin(19.0 * a))
		return brown.lerp(Color("647024").srgb_to_linear(), moss * smoothstep(0.0, 0.65, -p.z)) * s.value
	_add("bark", wood, paint, 0.72, 0.84)
	# Reconstruct the end disks from the unmodified inner bark rings. Concentric
	# strips expose heartwood at both breaks and keep the grain out of the end face.
	var vertices: PackedVector3Array = _parts.bark.vertices
	const RADII := [0.0, 0.32, 0.60, 0.82, 1.0]
	const WOOD := ["a16b40", "c18a54", "ab7142", "573924"]
	for height in [vertices[0].y, 1.0]:
		var normal := Vector3.DOWN if height < 0.0 else Vector3.UP
		var center := Vector3.ZERO if height < 0.0 else Vector3.UP * float(s.height)
		var rim: Array[Vector3] = []
		for p in vertices:
			if p.y == height:
				rim.append(wood.call(p) - center)
		if height > 0.0:
			rim.reverse()
		for i in rim.size():
			var a := rim[i - 1]
			var b := rim[i]
			for surface in _surfaces:
				surface.set_normal(normal)
				for ring in 4:
					var outer: float = RADII[ring + 1]
					var inner: float = RADII[ring]
					var color := Color(WOOD[ring]).srgb_to_linear()
					color.a = 0.0
					surface.set_color(color)
					var corners := [a * inner, a * outer, b * outer]
					if ring > 0:
						corners.append_array([a * inner, b * outer, b * inner])
					for p: Vector3 in corners:
						surface.set_uv(Vector2(p.x, p.z))
						surface.add_vertex(center + p)


func _bark_ridge(p: Vector3) -> float:
	var taper := 1.0 - 0.29 * p.y + 0.68 * pow(maxf(0.0, 1.0 - 5.0 * p.y), 2)
	return smoothstep(0.85, 1.18, Vector2(p.x, p.z).length() / taper)


func _meadow_grass(s: Dictionary, blades: int) -> void:
	var base := Color("725127").srgb_to_linear()
	var green := Color("42591c").srgb_to_linear()
	var tip := Color("9dae39").srgb_to_linear()
	var arch := float(s.arch)
	var droop := float(s.get("droop", 0.40))
	for i in blades:
		# Spread roots across the contact footprint. Outer blades are shorter and arch farther.
		var radius := sqrt((i + _rng.randf()) / blades)
		var yaw := i * 2.39996 + _rng.randf_range(-0.32, 0.32)
		var foot := Vector3.RIGHT.rotated(Vector3.UP, yaw) * (arch * 0.34 * radius)
		var axis := Basis(Vector3.UP, yaw + _rng.randf_range(-1.28, 1.28))
		var height := float(s.height) * _rng.randf_range(0.74, 1.12) * (1.0 - 0.36 * radius * radius)
		var width := float(s.width) * _rng.randf_range(0.32, 0.60)
		var bend := arch * (0.32 * radius + _rng.randf_range(0.12, 0.48))
		var curl := droop * radius * _rng.randf_range(0.25, 1.10)
		var twist := _rng.randf_range(-1.1, 1.1)
		var light := float(s.value) * _rng.randf_range(0.75, 1.18)
		var curve := func(p: Vector3) -> Vector3:
			# Template x follows the arch, y includes the downturned tip. Keep the folded midrib.
			var t := sqrt(p.x)
			var rise := height * lerpf(t, p.y, curl) - 0.62 * foot.length() * (1.0 - t)
			var across := width * p.z * lerpf(0.57, 1.0, smoothstep(0.0, 0.14, p.x))
			var forward := bend * lerpf(t, p.x, 0.68) - 0.24 * absf(across)
			var side := Vector3(sin(twist * t), 0, cos(twist * t))
			var lean := Vector3.RIGHT * (0.22 * arch * t)
			return foot + axis * (Vector3(forward, rise, 0) + side * across) + lean
		var pigment := func(p: Vector3) -> Color:
			var stem := base.lerp(green, smoothstep(0.0, 0.065, p.x))
			return stem.lerp(tip, smoothstep(0.04, 0.88, p.x)) * light
		_add("blade", curve, pigment, 0.72)


func _grass(s: Dictionary, blades: int) -> void:
	var droop := float(s.get("droop", 0.74))
	for i in blades:
		var u := float(i) / blades
		var axis := Basis(Vector3.UP, i * 2.39996 + _rng.randf_range(-0.24, 0.24))
		var height := float(s.height) * (1.0 - u * 0.48) * _rng.randf_range(0.72, 1.12)
		var width := float(s.width) * _rng.randf_range(0.32, 0.58)
		var straw := smoothstep(0.78, 1.0, u)
		height *= 1.0 - straw * 0.57
		width *= 1.0 - straw * 0.55
		var light := float(s.value) * _rng.randf_range(0.69, 1.19)
		var twist := _rng.randf_range(-1.25, 1.25)
		var upright := 1.0 - smoothstep(0.0, 0.56, u)
		var reach := _rng.randf_range(0.76, 1.20) * (1.0 - straw * 0.43)
		var curve := func(p: Vector3) -> Vector3:
			var t := p.x
			var lift := (0.52 - droop * (0.33 + 0.54 * u)) * t * t
			var roll := twist * t * 1.29
			var spine := lerpf(p.y + lift, sqrt(t) * (1.16 - droop * 0.13), upright)
			p.y = height * spine + width * p.z * sin(roll)
			p.x = s.arch * (0.16 * u + (0.27 + u) * lerpf(t, sqrt(t), 0.61)) * reach
			p.z = width * p.z * cos(roll) + 0.19 * twist * t * t * s.arch
			return axis * p
		var pigment := func(p: Vector3) -> Color:
			var base := Color("725127").srgb_to_linear()
			var green := Color("42591c").srgb_to_linear()
			var tip := Color("9dae39").srgb_to_linear()
			var c := base.lerp(green, smoothstep(0.0, 0.38, p.y))
			c = c.lerp(tip, smoothstep(0.31, 1.02, p.x + p.y * 0.43))
			return c.lerp(Color("a07c3a").srgb_to_linear(), straw) * light
		_add("blade", curve, pigment, 0.72)


func _reed_plume(s: Dictionary) -> void:
	# Cross two folded blades for the stem. The loose panicle bends with the stem tip.
	var axis := Basis(Vector3.UP, _rng.randf() * TAU)
	var height := float(s.height) * 1.24
	var curve := func(t: float) -> Vector3:
		return axis * Vector3(0.19 * t * t * t, t, 0.0) * height
	for i in 2:
		var side := axis.x if i == 0 else axis.z
		var stem := func(p: Vector3) -> Vector3:
			return curve.call(p.x) + side * p.z * 0.007
		_add("reed_plume", stem, func(_p): return Color("88742d").srgb_to_linear(), 0.8)
	for i in 11:
		var base := 0.76 + 0.019 * i
		var spray := axis * Vector3.RIGHT.rotated(Vector3.UP, i * 2.39996)
		var length := 0.17 - 0.006 * i
		var spike := func(p: Vector3) -> Vector3:
			var t := sqrt(p.x)
			return (curve.call(base + length * t)
					+ length * height * (spray * t * 0.40 + spray.cross(Vector3.UP) * p.z * 0.081))
		var straw := func(p: Vector3) -> Color:
			return Color("a07c3a").srgb_to_linear().lerp(Color("ffe2a6").srgb_to_linear(), sqrt(p.x))
		_add("reed_plume", spike, straw, 0.8)


func _shell(s: Dictionary) -> void:
	var scale := Vector3(s.width, s.height, s.length)
	var stretch := func(p: Vector3) -> Vector3: return p * scale
	var base := Color("d6b4a1").srgb_to_linear()
	var rim := Color("ede2c8").srgb_to_linear()
	var pigment := func(p: Vector3) -> Color:
		return base.lerp(rim, smoothstep(0.0, 0.84, Vector2(p.x, p.z - 0.39).length())) * s.value
	_add("shell", stretch, pigment, 0.34)


func _daisy(s: Dictionary, angle: float, index: int) -> void:
	var height := float(s.height) * (1.23 - 0.12 * index) * _rng.randf_range(0.96, 1.07)
	var radius := float(s.height) * float(s.get("bloom_size", 0.15)) * _rng.randf_range(0.8, 1.12)
	var axis := Basis(Vector3.UP, angle + _rng.randf_range(-0.25, 0.25))
	var head := axis * Vector3(_rng.randf_range(0.18, 0.39), 1.0, 0.0) * height
	var tilt := axis * Basis(Vector3.BACK, _rng.randf_range(-0.89, -0.26))
	var flower := func(p: Vector3) -> Vector3:
		if p.y < 0.0:
			var t := 1.0 + p.y
			return head * t + axis * Vector3(p.x * radius, 0, p.z * radius + height * sin(t * PI) * 0.09)
		return head + tilt * p * radius
	var pigment := func(p: Vector3) -> Color:
		if p.y < 0:
			return Color("53662a").srgb_to_linear()
		var r := Vector2(p.x, p.z).length()
		if r < 0.36:
			return Color("a6631e").srgb_to_linear().lerp(Color("f5b537").srgb_to_linear(), p.y * 4)
		return Color("d4bda1").srgb_to_linear().lerp(Color("fff8df").srgb_to_linear(), r)
	_add("daisy", flower, pigment, 0.7)
