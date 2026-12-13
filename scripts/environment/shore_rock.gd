extends RefCounted

## One six-chart Blender sculpt. Beds, a fault and erosion can act on the same block.
const GRID := 14
const STRIDE := GRID + 1

var _mesh := SurfaceTool.new()
var _middle := PackedInt32Array()
var _far := PackedInt32Array()
var _tufts := 0
var _offset := 0
var _rng := RandomNumberGenerator.new()


func build(part: Dictionary, shape: Dictionary, seed_value: int) -> Array[ArrayMesh]:
	_rng.seed = seed_value
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var beds := int(shape.get("beds", 1))
	var halves := 2 if shape.get("gap", 0.0) > 0.0 else 1
	var phase := _rng.randf_range(0, TAU)
	var seam := _rng.randf_range(0.52, 0.61)
	for layer in beds:
		var h := float(layer) / maxi(1, beds - 1)
		for side in halves:
			_block(part, shape, h, side if halves > 1 else -1, phase, seam, layer == beds - 1)
	_mesh.generate_tangents()
	var arrays := _mesh.commit_to_arrays()
	var levels: Array[ArrayMesh] = []
	if part.has("moss_samples"):
		var master := ArrayMesh.new()
		master.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		levels.append(master)
		return levels
	for surface in [arrays, _compact(arrays, _middle), _compact(arrays, _far)]:
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
		levels.append(result)
	return levels


static func _compact(source: Array, indices: PackedInt32Array) -> Array:
	# Remap original indices, not positions. UV seams need distinct tangent frames.
	var remap := PackedInt32Array()
	remap.resize(source[Mesh.ARRAY_VERTEX].size())
	remap.fill(-1)
	var kept := PackedInt32Array()
	var mapped := PackedInt32Array()
	for old in indices:
		if remap[old] == -1:
			remap[old] = kept.size()
			kept.append(old)
		mapped.append(remap[old])
	var result := []
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_INDEX] = mapped
	for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		var channel: Variant = source[slot].slice(0, 0)
		for old in kept:
			channel.append(source[slot][old])
		result[slot] = channel
	var tangents := PackedFloat32Array()
	var original: PackedFloat32Array = source[Mesh.ARRAY_TANGENT]
	for old in kept:
		for axis in 4:
			tangents.append(original[4 * old + axis])
	result[Mesh.ARRAY_TANGENT] = tangents
	return result


func _block(part: Dictionary, s: Dictionary, h: float, side: int, phase: float,
		seam: float, top: bool) -> void:
	var size := Vector3(s.width, s.height, s.depth)
	var roundness := float(s.get("roundness", 0))
	var waist := float(s.get("waist", 0))
	var joint_depth := float(s.get("joint_depth", 0))
	var edge_chips := float(s.get("edge_chips", 0))
	var tilt := float(s.get("dip", 0))
	var shear := float(s.get("lean", 0))
	var gap := float(s.get("gap", 0))
	var rise := float(s.get("rise", 0.42)) if s.get("beds", 1) > 1 else 0.0
	var layer_height := rise / maxi(1, int(s.get("beds", 1)) - 1)
	var base := maxf(0.0, h * rise - 0.64 * layer_height)
	var thickness := 1.0 - (1.0 - h) * rise - base
	var shoulder := 0.31 + 0.08 * sin(phase)
	var coverage := float(s.get("moss", 0)) if top else 0.0
	var sat := float(s.get("saturation", 1.0))
	var vertices := PackedVector3Array()
	var tint := PackedColorArray()
	var coat := PackedFloat32Array()
	var dark := Color("584f49").srgb_to_linear()
	var pale := Color("bca286").srgb_to_linear()
	# Change the strike of the chisel marks without mirroring the tangent frame.
	var turn := Basis(Vector3.UP, PI * 0.5 * floorf(phase + 3.0 * h + side))
	var points: PackedVector3Array = part.vertices
	var chips: PackedFloat32Array = part.chips
	for index in points.size():
		var p := turn * points[index]
		var extent := p.abs()
		var plane := maxf(extent.x, maxf(extent.y, extent.z))
		var chisel := lerpf(1.0, 0.5 / plane, 0.57)
		p *= lerpf(chisel, 0.53 / p.length(), roundness * 0.85)
		# Broad oblique cuts vary with the seed, even on the rounded end of the range.
		var bevel := absf(p.x - p.y * 0.43 + p.z * 0.27 * sin(phase))
		var corner := absf(0.66 * p.x + 0.31 * p.y + p.z)
		p *= minf(1.0, (0.57 + 0.045 * cos(phase)) / maxf(bevel, 0.01))
		p *= minf(1.0, (0.62 + 0.04 * sin(phase)) / maxf(corner, 0.01))
		# Cut after rounding, otherwise the radius adjustment fills the broken edge.
		var chip := edge_chips * chips[index]
		p *= 1.0 - chip
		# Carve a tapered joint across the crown and down the face without separating the block.
		var strike := p.x - 0.27 * p.y + (0.23 + 0.38 * cos(phase)) * p.z + 0.20 * sin(phase + h)
		strike += 0.018 * sin(p.z * 18.0 + phase) + 0.014 * sin(p.y * 22.0)
		var joint := maxf(0.0, 1.0 - absf(strike) / 0.071) * smoothstep(-0.25, 0.24, p.y)
		joint *= 0.67 + 0.33 * sin(p.z * 8.0 + p.y * 4.0 + phase)
		var notch := joint * joint_depth
		p.y -= notch
		p.z *= 1.0 - 1.65 * notch
		var t := p.y + 0.5
		var pinch := 1.0 - waist * exp(-48.0 * pow(t - shoulder, 2))
		p.x *= pinch
		p.z *= pinch
		p.z = p.z * (1.0 - 0.30 * h) - h * 0.11
		var shade := 1.0
		var outer := 0.0
		if side >= 0:
			# Shrink each shelf towards the same fault, keeping the upper blocks supported.
			var direction := -1.0 if side == 0 else 1.0
			var span := seam if side == 0 else 1.0 - seam
			var u := p.x * direction + 0.5
			outer = smoothstep(0.0, 1.0, u)
			# Retain the chipped edges but flatten the two opposing fracture faces.
			var cut := 0.5 * (u + sqrt(u * u + 0.0004)) * lerpf(0.23, 1.0, smoothstep(0, 0.4, u))
			var distance := cut * span * (1.0 - 0.32 * h)
			shade = 0.42 + 0.58 * smoothstep(0, 0.15, distance)
			p.x = seam - 0.5 - 0.08 * p.z + direction * (distance + gap * 0.5)
		else:
			p.x = p.x * (1.0 - 0.33 * h) + h * 0.115
			p.x -= p.z * h * 0.21
		var wave := sin(p.x * 6.0 + phase) * cos(p.z * 5.0 + phase + t * 2.3)
		var y := base + t * thickness - 0.10 + float(s.roughness) * wave
		if side == 1:
			y = (y + 0.10) * float(s.get("shard_height", 0.65)) - 0.10
		if side >= 0:
			y -= (y + 0.10) * outer * (0.38 if side == 1 else 0.13)
		p.y = y + tilt * p.x * smoothstep(-0.11, 0.47, y)
		p.x += (shear + 0.09 * cos(phase)) * (y - 0.28) * (1.0 - outer * 0.42)
		p.z += 0.055 * sin(phase + y * 3.0)
		var c := dark.lerp(pale, smoothstep(0.0, 0.95, p.y))
		var gray := c.get_luminance()
		var shadow := lerpf(1.0, smoothstep(0.0, 0.36, t), 0.62 if h > 0 else 0.0)
		shadow *= (1.0 - 0.68 * smoothstep(0.0, 0.088, notch))
		shadow *= 1.0 - 0.32 * smoothstep(0.05, 0.15, chip)
		c = Color(gray, gray, gray).lerp(c, sat) * shade * shadow * float(s.value)
		c.a = 1.0
		vertices.append(p * size)
		tint.append(c)
		var cover := coverage * (0.42 if side == 1 else 1.0)
		var seam_moss := 0.0
		if not top:
			var damp := sin(p.x * 16 + phase) + cos(p.z * 15 - h)
			seam_moss = smoothstep(0.5, 1.8, damp) * smoothstep(0.71, 0.94, t)
			seam_moss *= minf(1.0, float(s.get("moss", 0)) * 3.0)
		var band := exp(-98.0 * pow(t - shoulder, 2)) * smoothstep(0.0, 0.09, waist)
		var growth := smoothstep(-0.1, 1.2, sin(p.x * 11.0 + phase) + cos(p.z * 13.0))
		var patina := minf(1, cover * 4.6) * band * growth
		coat.append(maxf(patina, maxf(seam_moss, _moss(p, t, cover, phase))))
	_mesh.set_uv2(Vector2(edge_chips, 0.0))
	_emit(part, vertices, tint, coat, minf(size.x, size.z))


func _moss(p: Vector3, t: float, coverage: float, phase: float) -> float:
	if coverage <= 0.0:
		return 0.0
	var broken := 0.19 * sin(14 * p.z + phase) + 0.13 * cos(23 * p.x + 8 * p.z)
	var ribbon := absf(p.z + 0.16 * sin(p.x * 5.0 + phase))
	return smoothstep(0.54, 0.94, t) * smoothstep(0.0, 0.28, coverage - ribbon * 1.85 + broken)


func _emit(part: Dictionary, vertices: PackedVector3Array, tint: PackedColorArray,
		coat: PackedFloat32Array, span: float) -> void:
	var indices: PackedInt32Array = part.indices
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	# The chart vertices on either side of a UV seam share one area-weighted normal.
	var sums := {}
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i + 1]]
		var c := vertices[indices[i + 2]]
		var n := (c - a).cross(b - a)
		for j in 3:
			var v := vertices[indices[i + j]]
			sums[v] = sums.get(v, Vector3.ZERO) + n
	for i in vertices.size():
		var p := vertices[i]
		var n: Vector3 = sums[p].normalized()
		normals[i] = n
		var weight := coat[i] * smoothstep(-0.41, 0.36, n.y)
		p += n * weight * 0.03 * span
		vertices[i] = p
		var c := tint[i]
		c.a = 1.0 - weight
		_mesh.set_normal(n)
		_mesh.set_color(c)
		_mesh.set_uv(part.uv[i])
		_mesh.add_vertex(p)
	for index in indices:
		_mesh.add_index(_offset + index)
	var master := part.has("moss_samples")
	if not master:
		# Symmetric knots match reversed UV chart edges. Keep the bevels at LOD1.
		_chart_indices(_middle, [0, 1, 2, 4, 5, 7, 9, 10, 12, 13, 14])
		_chart_indices(_far, range(0, GRID + 1, 2))
	_offset += vertices.size()
	# Keep the same moss planting density on both sculpt grids.
	for i: int in part.moss_samples if master else range(vertices.size()):
		if coat[i] > 0.32 and normals[i].y > 0.25:
			_tuft(vertices[i], normals[i], coat[i] * span)


func _chart_indices(output: PackedInt32Array, knots: Array) -> void:
	for face in 6:
		for y in range(1, knots.size()):
			for x in range(1, knots.size()):
				var a: int = _offset + (face * STRIDE + knots[y - 1]) * STRIDE + knots[x - 1]
				var b: int = a + STRIDE * (knots[y] - knots[y - 1])
				var w: int = knots[x] - knots[x - 1]
				output.append_array(PackedInt32Array([b + w, a + w, a, b, b + w, a]))


func _tuft(root: Vector3, n: Vector3, scale: float) -> void:
	# Small folded leaves break the lip of the cushion. Far LOD retains the raised mat.
	var turn := _rng.randf() * TAU
	for i in 4:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, turn + 2.4 * i)
		var across := dir.cross(n).normalized()
		var size := scale * _rng.randf_range(0.035, 0.067)
		var base := root - n * size * 0.23
		var mid := base + (dir * 0.47 + n * 0.55) * size
		var tip := base + (dir + n * _rng.randf_range(0.13, 0.76)) * size
		var points := [base, mid + across * size * 0.23, tip, mid - across * size * 0.23]
		for k in 4:
			_mesh.set_normal((n + dir * 0.35).normalized())
			_mesh.set_color(Color(0.15, 0.22, 0.025, 0.0) * (1.42 if k == 2 else 0.75))
			_mesh.set_uv([Vector2.ZERO, Vector2(1, 0), Vector2.ONE, Vector2(0, 1)][k])
			_mesh.add_vertex(points[k])
		for j in [0, 2, 1, 0, 3, 2]:
			_mesh.add_index(_offset + j)
			if _tufts % 2 == 0:
				_middle.append(_offset + j)
		_offset += 4
	_tufts += 1
