extends "res://scripts/environment/beach_parts.gd"

## One mature crown in the existing oak pool. Wood and leaves share the
## same branch endpoints, in recipe metres before PCG applies the lot pose.
const TEMPLATES := "res://assets/models/field_oak_sprays.json"
const SPRAYS := preload("res://assets/textures/oak_sprays.png")
const LEAF_DETAIL := preload("res://assets/textures/oak_leaf_detail.png")
const LOBES := preload("res://assets/textures/oak_lobes.png")
const LOBES_DETAIL := preload("res://assets/textures/oak_lobes_detail.png")
const LOBE_TEMPLATES := "res://assets/models/oak_lobes.json"
const GOLDEN_ANGLE := 2.399963
const SHADE := Color("38462e")
const MOSS := Color("96a452")
# Additional curvature in units of spray length, above the template's camber.
const SPRAY_ARCH := 0.03
const SPRAY_FOLD := 0.04
const PARENT_PUFFINESS := 0.44

var _shoots: Array[PackedVector3Array] = []
var _height: float
var _radius: float
var _span: float


class Spray:
	var pose: Transform3D
	var length: float
	var width: float
	var anchor: Vector3
	var tile: int
	var tint: Color
	var center: Vector3
	var tip: Vector3

	func point(p: Vector3, narrow: bool) -> Vector3:
		var arch := SPRAY_ARCH * 4.0 * p.x * (1.0 - p.x)
		var fold := 0.0 if narrow else SPRAY_FOLD * 2.0 * absf(p.z)
		var drop := Vector3.DOWN * (0.14 * length * p.x * p.x)
		return pose * Vector3(p.x * length, (p.y + arch - fold) * length, p.z * width) + drop


func load_parts() -> bool:
	var table: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEMPLATES))
	var lobes: Variant = JSON.parse_string(FileAccess.get_file_as_string(LOBE_TEMPLATES))
	if not table is Dictionary or not lobes is Dictionary:
		return false
	table.merge(lobes)
	for id in ["bark", "root", "limb", "branch", "twig", "blade", "fork", "lobe", "oak_leaf"]:
		var data: Variant = table.get(id)
		if not data is Dictionary:
			return false
		var vertices := _vectors(data.get("points"))
		if vertices.is_empty():
			return false
		var indices: Variant = data.get("indices")
		if not indices is Array or indices.is_empty() or indices.size() % 3 != 0:
			return false
		for i in indices:
			if not _is_number(i) or i != floorf(i) or i < 0 or i >= vertices.size():
				return false
		_parts[id] = {"vertices": vertices, "indices": PackedInt32Array(indices), "axial": true}
		if id in ["blade", "fork", "lobe", "oak_leaf"]:
			_parts[id].leaf = _vectors(data.get("leaf"))
			if _parts[id].leaf.size() != vertices.size():
				return false
	return true


func build(entry: Dictionary, seed_value: int, _index: int, forest := false) -> Dictionary:
	_rng.seed = seed_value
	_shoots.clear()
	var s: Dictionary = entry.shape
	_saturation = s.get("saturation", 1.0)
	_height = s.height
	_span = s.span
	_radius = s.radius
	var lean := float(s.lean)
	_begin(1, forest)
	# A straight, flared bole below the first fork. The leader loses
	# dominance as successive lateral limbs take over the crown.
	var spine := PackedVector3Array([
		Vector3(0, -0.04 * _height, 0), Vector3.ZERO,
		Vector3(-0.07 * lean, 0.12 * _height, 0.04 * lean),
		Vector3(0.07 * lean, 0.30 * _height, 0.09 * lean),
		Vector3(0.23 * lean, 0.41 * _height, 0.06 * lean),
		Vector3(0.06 * lean, 0.53 * _height, -0.33 * lean),
		Vector3(-0.35 * lean, 0.65 * _height, -0.39 * lean),
		Vector3(-0.24 * lean, 0.76 * _height, 0.08 * lean),
		Vector3(0.22 * lean, 0.88 * _height, 0.23 * lean)])
	_sweep("bark", spine, [1.75, 1.57, 1.08, 0.96, 0.8, 0.63, 0.46, 0.28, 0.045], 0.31)
	_roots(spine)
	var count := mini(int(s.branches), 9)
	for i in count:
		var tier := float(i) / maxi(count - 1, 1)
		var azimuth := i * GOLDEN_ANGLE + _rng.randf_range(-0.22, 0.22)
		var start := _along(spine, 0.375 + 0.51 * tier)
		var reach := _span * (1.01 - 0.77 * pow(tier, 2.6)) * _rng.randf_range(0.9, 1.04)
		var rise := _height * (0.17 + 0.052 * sin(tier * PI) - 0.067 * tier)
		_bough(start, azimuth, reach, rise, tier)
	var timber := _commit(true)[0]
	var capsule := CapsuleShape3D.new()
	capsule.radius = _radius * 0.97
	capsule.height = _height * 0.47 + 0.12
	timber.set_meta(&"trunk_capsule", capsule)
	timber.set_meta(&"trunk_center", Vector3.UP * (capsule.height * 0.5 - 0.12))
	_begin(1)
	var sprays: Array[Spray] = []
	var lobes: bool = entry.get("adult_crown", "sprays") == "lobes"
	for shoot in _shoots:
		_plan_sprays(shoot, float(s.value), sprays, 1.07 if lobes else 1.0)
	if lobes:
		_grow_lobes(sprays, float(s.value))
	else:
		_grow_crown(sprays)
	var crown := _commit(true)[0]
	# The recipe interface expects three slots. Share the two visual meshes.
	return {"trunk": [timber, timber, timber] as Array[ArrayMesh],
			"crown": [crown, crown, crown] as Array[ArrayMesh]}


static func _along(path: PackedVector3Array, t: float) -> Vector3:
	var last := path.size() - 1
	var x := clampf(t, 0, 1) * last
	var i := mini(floori(x), last - 1)
	return path[i].cubic_interpolate(path[i + 1], path[maxi(i - 1, 0)], path[mini(i + 2, last)], x - i)


## Transport the section around each bend without flipping the grain at
## vertical tangents. Radius controls correspond to the path knots.
func _sweep(id: String, path: PackedVector3Array, widths: Array, twist: float) -> void:
	var frames := {}
	var last := path.size() - 1
	var axes := Basis.IDENTITY
	for p: Vector3 in _parts[id].vertices:
		var t := p.y
		if frames.has(t):
			continue
		var tangent := (_along(path, t + 0.005) - _along(path, t - 0.005)).normalized()
		axes = Basis(Quaternion(axes.y, tangent)) * axes
		var x := t * last
		var j := mini(floori(x), last - 1)
		var width := lerpf(widths[j], widths[j + 1], x - j) * _radius
		var section := axes * Basis(Vector3.UP, twist * t + 0.073 * sin(t * 9))
		frames[t] = Transform3D(section.scaled_local(Vector3.ONE * width), _along(path, t))
	var deform := func(p: Vector3) -> Vector3:
		var flute := 1.0
		if id == "bark":
			var theta := atan2(p.z, p.x)
			flute += 0.07 * cos(6 * theta + p.y * 5) * (1.0 - smoothstep(0.0, 0.45, p.y))
		return frames[p.y] * Vector3(p.x * flute, 0, p.z * flute)
	var shadow := Color(TIMBER.oak.dark).srgb_to_linear()
	var ridge := Color(TIMBER.oak.light).srgb_to_linear()
	var moss := SHADE.lerp(MOSS, 0.41).srgb_to_linear()
	var paint := func(p: Vector3) -> Color:
		var groove := smoothstep(0.885, 1.053, Vector2(p.x, p.z).length())
		var tone := shadow.lerp(ridge, groove)
		if id == "bark" or id == "root":
			var damp := 1.0 - smoothstep(0.03, 0.27, p.y)
			tone = tone.lerp(moss, damp * smoothstep(-0.4, 0.9, p.z - p.x))
		return tone * (0.91 + 0.09 * cos(9 * atan2(p.z, p.x) + 13 * p.y))
	var length := 0.0
	for i in last:
		length += path[i].distance_to(path[i + 1])
	for surface in _surfaces:
		surface.set_uv2(Vector2(TIMBER.oak.tag if id in ["bark", "root"] else 2.0, length))
	_add(id, deform, paint, 0.76, 0.57 if id in ["bark", "limb", "root"] else 0.14)


func _proxy_stem(vertices: PackedVector3Array) -> PackedVector3Array:
	# The upper shoots supply the last 12% of the oak's height. Replace them
	# with the tapered tip of the leader, keeping every lower fork anchored.
	var proxy := vertices.duplicate()
	var points: PackedVector3Array = _parts.bark.vertices
	for i in range(points.size() - 1, -1, -1):
		if points[i].y < 1.0:
			break
		proxy[i].y = _height
	return proxy


func _roots(spine: PackedVector3Array) -> void:
	for i in 6:
		var turn := Basis(Vector3.UP, i * TAU / 6.0 + _rng.randf_range(-0.21, 0.21))
		var run := turn.x * _radius * _rng.randf_range(2.65, 3.65)
		var bend := turn.z * _rng.randf_range(-0.095, 0.095)
		var heel := _along(spine, 0.19) + run * 0.19
		var path := PackedVector3Array([heel, run * 0.49 + Vector3.UP * 0.13,
				run * 0.74 + bend, run + bend * 0.6 - Vector3.UP * 0.14])
		_sweep("root", path, [0.53, 0.48, 0.30, 0.08], 0.25)


func _bough(start: Vector3, angle: float, reach: float, rise: float, tier: float) -> void:
	var turn := Basis(Vector3.UP, angle)
	var run := turn.x * reach
	var bend := turn.z * reach * _rng.randf_range(-0.22, 0.22)
	var up := Vector3.UP * rise
	var path := PackedVector3Array([start, start + run * 0.19 + up * 0.41 + bend * 0.42,
			start + run * 0.44 + up * 0.58 + bend, start + run * 0.63 + up * 0.8 + bend * 0.68,
			start + run * 0.84 + up * 0.78, start + run + up - bend * 0.42])
	var girth := lerpf(0.6, 0.18, tier)
	_sweep("limb", path, [girth * 1.18, girth, girth * 0.77, girth * 0.56, girth * 0.32, 0.046], 0.42)
	for j in 5:
		var base := _along(path, 0.46 + j * 0.135)
		var fork := angle + (-1.0 if j % 2 else 1.0) * _rng.randf_range(0.61, 1.57)
		var length := _span * _rng.randf_range(0.19, 0.34) * (1.0 - 0.22 * tier)
		var limb := Basis(Vector3.UP, fork).x * length
		# Older outer branches can dip. Near the trunk, young forks reach up.
		var lift := Vector3.UP * _height * (_rng.randf_range(0.09, 0.17) - 0.028 * j * (1.0 - tier) - 0.043 * tier)
		var mid := base + limb * 0.54 + lift * 0.34 + turn.x * 0.09
		_sprig([base, mid, base + limb + lift], fork, minf(girth * 0.48, 0.22) * (1.0 - 0.14 * j))
	if tier < 0.5:
		# The long scaffold limbs fork upwards as well as outwards. Keep
		# these extra shoots independent of the next limb's azimuth.
		var state := _rng.state
		var crotch := _along(path, 0.32)
		var lift := Vector3.UP * _height * _rng.randf_range(0.16, 0.22)
		var elbow := crotch + lift * 0.63 + run * 0.16 - bend * 0.46
		var tip := crotch + lift + run * 0.48 - bend
		_sprig([crotch, elbow, tip], angle, girth * 0.46)
		_rng.state = state


func _sprig(path: PackedVector3Array, angle: float, girth: float) -> void:
	_sweep("branch", path, [girth, girth * 0.62, 0.023], 0.28)
	for k in 2:
		var axis := Basis(Vector3.UP, angle + (0.73 if k else -0.96))
		var root := path[k + 1]
		var extension := axis.x * _rng.randf_range(0.23, 0.45)
		extension.y = _rng.randf_range(-0.12, 0.36)
		var tip := root + extension
		var shoot := PackedVector3Array([root, root.lerp(tip, 0.5) + Vector3.UP * 0.058, tip])
		_sweep("twig", shoot, [0.042, 0.027, 0.008], 0.03)
		_shoots.append(shoot)


func _plan_sprays(shoot: PackedVector3Array, light: float, sprays: Array[Spray], scale: float) -> void:
	var reach := shoot[2] - shoot[0]
	var sun := smoothstep(0.38, 0.98, shoot[0].y / _height)
	var tint := Color.WHITE * light * lerpf(0.47, 0.95, sun)
	for j in 6:
		var base := shoot[1 if j < 3 else 2]
		var yaw := j * GOLDEN_ANGLE + _rng.randf_range(-0.37, 0.37)
		var heading := reach.rotated(Vector3.UP, yaw).normalized()
		heading.y = _rng.randf_range(-0.76, 0.74) - 0.24 * sun
		heading = heading.normalized()
		var roll := _rng.randf_range(-1.03, 1.03)
		var across := heading.cross(Vector3.UP).normalized().rotated(heading, roll)
		var spray := Spray.new()
		spray.pose = Transform3D(Basis(heading, across.cross(heading), across), base)
		spray.anchor = shoot[0]
		spray.length = _rng.randf_range(0.67, 0.97) * (1.0 - 0.1 * sun) * scale
		spray.width = spray.length * _rng.randf_range(0.82, 1.0)
		spray.tint = tint * _rng.randf_range(0.74, 1.17)
		spray.tile = _rng.randi_range(0, 1)
		spray.center = spray.point(Vector3(0.5, 0.115, 0), false)
		spray.tip = spray.point(Vector3.RIGHT, false)
		sprays.append(spray)


## Each secondary branch has two shoots. Share one crown volume between
## them, then keep three silhouette sprays and one real leaf per shoot.
## 20 + 2 * (8 + 4 * 4 + 14) = 96 triangles per branch.
func _grow_lobes(sprays: Array[Spray], light: float) -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 1.35
	var radius_sq := pow(_span * 0.275, 2)
	for i in _shoots.size():
		var shoot := _shoots[i]
		var best := PackedInt32Array()
		var exposures := PackedFloat32Array()
		# Prefer open tips. Pick one of each pair of similar directions
		# on the two twig sockets, so foliage remains on all sides.
		for j in 3:
			var score := INF
			var chosen := -1
			var sky := 0.0
			for k in [i * 6 + j, i * 6 + j + 3]:
				var spray := sprays[k]
				var cover := 0.0
				var shade := 0.0
				for other in sprays:
					if other.anchor == spray.anchor:
						continue
					cover += maxf(0.0, 1.0 - spray.tip.distance_squared_to(other.center) / radius_sq)
					var delta := other.center - spray.center
					if delta.y > 0:
						var d := delta.length_squared() + delta.x * delta.x + delta.z * delta.z
						shade += maxf(0.0, 1.0 - d / (2.25 * radius_sq))
				if cover < score:
					chosen = k
					score = cover
					sky = 1.0 / (1.0 + shade * 0.16)
			best.append(chosen)
			exposures.append(sky)
		# Keep the wide fan nearest the crown interior. Split both outer
		# sprays, including shaded tips that silhouette against the sky.
		var inner := 0
		var least := INF
		for j in 3:
			var tip := sprays[best[j]].tip
			var score := Vector2(tip.x, tip.z).length() + exposures[j] * 0.45
			if score < least:
				least = score
				inner = j
		for j in 3:
			var spray := sprays[best[j]]
			if j == inner:
				_emit_spray(spray, exposures[j], false)
				_emit_oak_leaf(spray, exposures[j])
			else:
				_emit_fork(spray, exposures[j], 0.21)
		if i % 2 == 1:
			_emit_lobe(_shoots[i - 1], shoot, light, noise)


func _emit_lobe(a: PackedVector3Array, b: PackedVector3Array, light: float, noise: FastNoiseLite) -> void:
	# Cosmo Tree Gen's noisy unit sphere, elongated along the bearing
	# branch. Sample by direction so all copies on the UV seam coincide.
	var center := a[2].lerp(b[2], 0.57).lerp(a[0], 0.13)
	var bearing := b[2] - a[0]
	var sun := smoothstep(0.35, 1.0, center.y / _height)
	var size := _span * _rng.randf_range(0.235, 0.29) * (1.0 - sun * 0.08)
	var axes := Basis(Vector3.UP, atan2(-bearing.z, bearing.x))
	axes = axes.rotated(axes.z, _rng.randf_range(-0.29, 0.29))
	var radii := Vector3(size + 0.15 * a[2].distance_to(b[2]), size * _rng.randf_range(0.72, 0.87), size)
	noise.seed = _rng.randi()
	var deform := func(p: Vector3) -> Vector3:
		return center + axes * (p * radii * (1.0 + 0.22 * noise.get_noise_3dv(p)))
	var normal := func(vertex: Vector3, _geometric: Vector3) -> Vector3:
		var local := axes.transposed() * (vertex - center)
		return (axes * (local / (radii * radii)) + Vector3.UP * 0.23).normalized()
	var value := light * lerpf(0.64, 1.08, sun) * _rng.randf_range(0.86, 1.1)
	var paint := func(p: Vector3) -> Color:
		return Color.WHITE * value * lerpf(0.65, 1.17, smoothstep(-0.75, 0.85, p.y))
	for surface in _surfaces:
		surface.set_uv2(Vector2(2.45 + 0.48 * sun, 4))
	_add("lobe", deform, paint, 1.0, -1.0, normal)


func _emit_oak_leaf(spray: Spray, exposure: float) -> void:
	# Seat the stalk on the actual second half of the card's bent midrib.
	var base := spray.center.lerp(spray.tip, 0.62)
	var axes := spray.pose.basis * Basis(Vector3.UP, _rng.randf_range(-0.94, 0.94))
	axes = axes * Basis(Vector3.RIGHT, _rng.randf_range(-1.1, 1.1))
	var size := _rng.randf_range(0.19, 0.28)
	var deform := func(p: Vector3) -> Vector3:
		return base + axes * p * size
	var paint := func(_p: Vector3) -> Color:
		return spray.tint * 1.05
	for surface in _surfaces:
		surface.set_uv2(Vector2(2.0 + exposure, 5))
	_add("oak_leaf", deform, paint, 0.86)


func _grow_crown(sprays: Array[Spray]) -> void:
	# Measure the complete unbranched canopy before splitting. Never use
	# camera direction or a new random draw to select an exposed tip.
	var radius := _span * 0.275
	var radius_sq := radius * radius
	for spray in sprays:
		var isolated := true
		var shade := 0.0
		for other in sprays:
			if other.anchor == spray.anchor:
				continue
			if spray.tip.distance_squared_to(other.center) < radius_sq:
				isolated = false
			var delta := other.center - spray.center
			if delta.y > 0.0:
				# A neighbour directly overhead blocks more sky than a lateral one.
				var d := delta.length_squared() + delta.x * delta.x + delta.z * delta.z
				shade += maxf(0.0, 1.0 - d / (2.25 * radius_sq))
		var exposure := 1.0 / (1.0 + shade * 0.16)
		if isolated:
			_emit_fork(spray, exposure)
		else:
			_emit_spray(spray, exposure, false)


func _emit_fork(parent: Spray, exposure: float, pitch: float = 0.0) -> void:
	# Two bent four-triangle arms diverge from the same twig socket.
	# Roll in opposite directions so the narrow sprays have depth edge-on.
	for i in 2:
		var sign_side := -1.0 if i == 0 else 1.0
		var arm := Spray.new()
		var roll := sign_side * 0.64
		var spread := sign_side * 0.235
		var axes := parent.pose.basis * Basis(Vector3.UP, spread) * Basis(Vector3.RIGHT, roll)
		if pitch != 0.0:
			axes = axes * Basis(Vector3.BACK, pitch * sign_side)
		arm.pose = Transform3D(axes, parent.pose.origin)
		arm.anchor = parent.anchor
		arm.length = parent.length * (1.0 if i == parent.tile else 0.86)
		arm.width = parent.width * (0.59 if i == parent.tile else 0.52)
		arm.tile = 2 + i
		arm.tint = parent.tint
		_emit_spray(arm, exposure, true)


func _emit_spray(spray: Spray, exposure: float, narrow: bool) -> void:
	var sun := smoothstep(0.38, 0.98, spray.anchor.y / _height)
	var sky := Vector3.UP * (0.08 + 0.22 * sun)
	var puff := func(vertex: Vector3, smooth_normal: Vector3) -> Vector3:
		var outward := ((vertex - spray.anchor).normalized() + sky).normalized()
		return smooth_normal.lerp(outward, PARENT_PUFFINESS).normalized()
	var leaf := func(p: Vector3) -> Vector3:
		return spray.point(p, narrow)
	var paint := func(_p: Vector3) -> Color:
		return spray.tint
	for surface in _surfaces:
		surface.set_uv2(Vector2(2.0 + exposure, spray.tile))
	_add("fork" if narrow else "blade", leaf, paint, 1.0, -1.0, puff)
