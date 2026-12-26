extends RefCounted

## One seeded branch skeleton feeds all three local levels. Branches here
## are visual only. The trunk recipe owns physics, roots and contact zones.
const Cards := preload("res://scripts/environment/tree_cards.gd")
const BLADE_INDICES := [0, 2, 1, 1, 2, 3, 2, 4, 3, 3, 4, 5]

var _rng: RandomNumberGenerator
var _surfaces: Array[SurfaceTool] = []
var _ranges := {"blade": [], "twig": []}
var _offset := 0
var _light: float
var _pine: bool
var _samples: Cards.Samples
# Each whorl stores alternating branch roots and tips in angular order.
var _whorls_data: Array[PackedVector3Array] = []
var _curtains := PackedVector3Array()


func build(s: Dictionary, forks: PackedVector3Array, spine: Callable, span: float,
		height: float, light: float, rng: RandomNumberGenerator, forest := false) -> Array[ArrayMesh]:
	_rng = rng
	_light = light
	_pine = s.type in ["pine", "shore_pine"]
	if forest:
		_samples = Cards.Samples.new()
	for level in 3:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surfaces.append(st)
	if _pine:
		_whorls(spine, span, height, int(s.branches), s.type == "shore_pine")
	elif s.type == "willow":
		_willow(forks, span)
	else:
		for joint in forks:
			_fork(joint, span, height)
	var meshes: Array[ArrayMesh] = []
	if _samples:
		meshes.append(_surfaces[2].commit())
		_samples.attach(meshes[0])
	else:
		for st in _surfaces:
			meshes.append(st.commit())
		meshes[0].set_meta(&"part_ranges", _ranges)
	if _pine:
		meshes[0].set_meta(&"pine_whorls", _whorls_data)
	if not _curtains.is_empty():
		meshes[0].set_meta(&"willow_arcs", _curtains)
	meshes[0].set_meta(&"woodland_sprays", true)
	return meshes


func _fork(joint: Vector3, span: float, height: float) -> void:
	var radial := Vector3(joint.x, 0, joint.z).normalized()
	var phase := _rng.randf() * TAU
	var tier := joint.y / height
	for i in 6:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, phase + i * 2.4)
		var rise := _rng.randf_range(-0.26, 0.65) + tier - 0.56
		var direction := (axis + radial * 0.24 + Vector3.UP * rise).normalized()
		var elbow := joint + (direction + Vector3.UP * 0.27) * span * _rng.randf_range(0.16, 0.28)
		_twig(joint, elbow, 0.041)
		for j in 2:
			var bearing := direction.rotated(Vector3.UP, (-1 if j else 1) * _rng.randf_range(0.36, 1.08))
			var bud := elbow + bearing * span * 0.12
			_twig(elbow, bud, 0.018)
			for k in 3:
				var ray := bearing.rotated(Vector3.UP, (k - 1) * 1.23)
				ray.y += _rng.randf_range(-0.72, 0.81)
				var length := span * _rng.randf_range(0.32, 0.51)
				var sky := clampf(tier * 1.55 - 0.53 + ray.y * 0.23, 0.12, 1.0)
				_card(bud, ray.normalized() * length, length * 0.52, sky,
						2 if k == 1 else (1 if k == j * 2 else 0))


## Keep the same descending sprays for the local cards and the distant crown.
func _willow(forks: PackedVector3Array, span: float) -> void:
	for i in forks.size():
		var joint := forks[i]
		var outward := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		for j in 11:
			var dir := outward.rotated(Vector3.UP, (j - 5) * 0.27 + _rng.randf_range(-0.1, 0.1))
			var arm := dir * span * _rng.randf_range(0.29, 0.58)
			var crest := joint + arm + Vector3.UP * _rng.randf_range(0.12, 0.57)
			var drop := _rng.randf_range(0.60, 0.82) * crest.y
			# Short inner sprays and long tassels share the same silhouette at distance.
			drop *= [1.0, 0.42, 0.68][(i + j) % 3]
			var end := crest + dir * 0.24 - Vector3.UP * drop
			_curtains.append_array(PackedVector3Array([joint, crest, end]))
			_twig(joint, crest, 0.026)
			_card(joint, crest - joint, 0.27, 0.88, 2)
			_card(crest, end - crest, 0.18, 0.54, 2)


func _whorls(spine: Callable, span: float, height: float, tiers: int, swept: bool) -> void:
	for tier in tiers:
		var branches := PackedVector3Array()
		_whorls_data.append(branches)
		var f := float(tier) / (tiers - 1)
		var count := 9 - int(f * 4)
		for i in count:
			var angle := tier * 2.4 + TAU * (i + _rng.randf_range(-0.24, 0.24)) / count
			var axis := Vector3.RIGHT.rotated(Vector3.UP, angle)
			var start: Vector3 = spine.call(0.29 + f * 0.64 + _rng.randf_range(-0.027, 0.027))
			var reach := span * (1.0 - 0.86 * f) * _rng.randf_range(0.72, 1.16)
			if swept:
				reach *= 0.88 + axis.x * 0.48
				axis = (axis + Vector3.RIGHT * (0.48 + f * 0.28)).normalized()
			var bend := start + axis * reach * 0.55 + Vector3.UP * height * (0.062 * f - 0.037)
			var tip := bend + axis * reach * 0.36 + Vector3.UP * (0.08 + f * 0.23)
			branches.append(start)
			branches.append(tip)
			_twig(start, bend, 0.043 * (1.0 - 0.62 * f))
			_twig(bend, tip, 0.022 * (1.0 - 0.62 * f))
			for j in 3:
				var t := (j + 1) / 3.0
				var bud := start.lerp(bend, t * 2) if j == 0 else bend.lerp(tip, t * 2 - 1)
				for side in [-1, 1]:
					var ray := axis.rotated(Vector3.UP, side * (1.25 - 0.72 * t))
					ray.y = _rng.randf_range(-0.21, 0.52) + f * 0.92 + t * 0.32
					var length := (0.47 + reach * 0.29) * _rng.randf_range(0.79, 1.12)
					_card(bud, ray.normalized() * length, length * 0.37,
							0.21 + f * 0.36 + t * 0.39, 2 if j != 1 else (1 if side == 1 else 0))


func _twig(a: Vector3, b: Vector3, radius: float) -> void:
	var axis := (b - a).normalized()
	var right := axis.cross(Vector3.UP).normalized()
	var bark := Color("684935").srgb_to_linear()
	if _samples:
		for i in 3:
			var radial := right.rotated(axis, TAU * i / 3) * radius
			_samples.include(a + radial)
			_samples.include(b + radial * 0.42)
		return
	_ranges.twig.append(Vector2i(_offset, 18))
	_offset += 18
	for i in 3:
		for corner in [0, 1, 2, 2, 1, 3]:
			var normal := right.rotated(axis, TAU * (i + (corner & 1)) / 3)
			var p := b + normal * radius * 0.42 if corner >= 2 else a + normal * radius
			_vertex(_surfaces[0], p, normal, axis, Vector2(-1, 0), Vector2(2, 8), bark)


func _card(base: Vector3, ray: Vector3, width: float, sky: float, last: int) -> void:
	var axis := ray.normalized()
	var side := axis.cross(Vector3.UP).normalized().rotated(axis, _rng.randf_range(-1.12, 1.12))
	var normal := side.cross(axis)
	var outward := Vector3(base.x, 1.3, base.z).normalized()
	var shade := (normal + outward * 0.78).normalized()
	var tile := (6 if _pine else 0) + _rng.randi_range(0, 1)
	var tint := Color("38462e").lerp(Color("96a452"), 0.19 + sky * 0.43).srgb_to_linear() if _pine else Color.WHITE
	tint *= _light * _rng.randf_range(0.76, 1.07)
	tint.a = 1
	if _samples:
		var corners := PackedVector3Array()
		for u: float in [0.0, 0.5, 1.0]:
			var arch := normal * (u * (1.0 - u) * width * 0.68)
			var p := base + ray * u
			corners.append(p + (arch - side * width))
			corners.append(p + (arch + side * width))
		if _pine:
			for p in corners:
				_samples.include(p)
		else:
			_samples.blade(corners, PackedInt32Array(BLADE_INDICES))
	else:
		_ranges.blade.append(Vector2i(_offset, 12))
		_offset += 12
	for level in range(2 if _samples else 0, last + 1):
		var segments := 2 if level == 0 else 1
		var scale: float = [1.0, 1.13, 1.32][level]
		for segment in segments:
			for corner in [0, 1, 2, 2, 1, 3]:
				var u := float(segment + (corner & 1)) / segments
				var v := float(corner >> 1)
				var arch := normal * (u * (1.0 - u) * width * 0.68)
				var p := base + ray * u + (side * (2 * v - 1) * width + arch) * scale
				_vertex(_surfaces[level], p, shade, axis, Vector2(u, v), Vector2(2 + sky, tile), tint)


func _vertex(st: SurfaceTool, p: Vector3, normal: Vector3, axis: Vector3,
		uv: Vector2, data: Vector2, tint: Color) -> void:
	st.set_normal(normal)
	st.set_tangent(Plane(axis.slide(normal).normalized(), -1.0))
	st.set_uv(uv)
	st.set_uv2(data)
	st.set_color(tint)
	st.add_vertex(p)



## RG tangent tilt, B ambient visibility, A coverage. Grow two sprays from
## the left edge of each tile. Transparent gutters isolate their mip chains.
## Two pendulous sprays. X runs from the stem to its tip, red stores brush shading.
static func willow_atlas() -> Image:
	var image := Image.create_empty(512, 128, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.8, 0.8, 0.8, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5903
	for tile in 2:
		var side := 1.0 if tile == 0 else -1.0
		var root := Vector2(256 * tile + 4, 64)
		var stem := Vector2(188, 9 * side)
		_stroke(image, root, stem, Color(0.45, 0.45, 0.45))
		for i in 19:
			var t := clampf((i + rng.randf_range(-0.41, 0.41)) / 18.0, 0.0, 1.0)
			var start := root + stem * t
			var sign_y := side if i % 2 else -side
			var length := rng.randf_range(38, 80) * (1.0 - 0.34 * t)
			var spread := sign_y * rng.randf_range(13, 43) * (1.0 - t * 0.70)
			var curve := rng.randf_range(-0.06, 0.33)
			var tone := rng.randf_range(0.65, 0.94)
			for x in ceili(length):
				var u := float(x) / length
				var y := spread * (u + curve * sin(PI * u))
				var half := roundi(5.0 * sin(PI * pow(u, 0.82)) * (1.0 - t * 0.24))
				for k in range(-half, half + 1):
					var value := tone + (0.08 if k >= 0 else -0.09) + 0.06 * u
					image.set_pixel(int(start.x) + x, roundi(start.y + y) + k, Color(value, value, value))
	image.generate_mipmaps()
	return image


static func needle_atlas() -> Texture2D:
	var image := Image.create_empty(512, 256, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.5, 0.5, 0.76, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 2171
	for tile in 2:
		var root := Vector2(256 * tile + 5, 128)
		_stroke(image, root, Vector2(224, 0), Color(0.5, 0.5, 0.38))
		for i in 28:
			var t := i / 28.0
			var start := root + Vector2(214 * t, 0)
			var angle := (1.0 if i % 2 else -1.0) * rng.randf_range(0.81, 1.32)
			var length := minf(215 * (1.0 - t), (96 - 43 * t) * rng.randf_range(0.68, 1.0))
			var ray := Vector2.from_angle(angle) * length
			_stroke(image, start, ray, Color(0.5, 0.5, 0.47))
			for j in 36:
				var u := j / 36.0
				var dir := Vector2.from_angle(angle * 0.73 + rng.randf_range(-0.92, 0.92))
				var tint := Color(0.5 - dir.y * 0.21, 0.5 + dir.x * 0.16, 0.49 + 0.39 * u + 0.11 * t)
				_stroke(image, start + ray * u, dir * rng.randf_range(11, 26), tint)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func _stroke(image: Image, start: Vector2, ray: Vector2, tint: Color) -> void:
	var steps := ceili(ray.length())
	for i in steps:
		var p := Vector2i(start + ray * (float(i) / steps))
		image.fill_rect(Rect2i(p, Vector2i(3, 3)), tint)
