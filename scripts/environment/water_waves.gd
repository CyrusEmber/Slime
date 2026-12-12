class_name WaterWaves

# Four directional samples for each of the three swell bands. Shorter waves
# only affect the normal and unresolved slope variance.
const SWELL_COUNT := 12
const TOTAL_COUNT := 24


static func spectrum(cfg: Dictionary) -> Dictionary:
	var waves := PackedVector4Array()
	var shapes := PackedVector4Array()
	waves.resize(TOTAL_COUNT)
	shapes.resize(TOTAL_COUNT)
	var bands: Array = cfg.get("wave_set", [])
	var scale := float(cfg.get("wave_amp_scale", 1.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 86427
	for i in mini(3, bands.size()):
		var band: Dictionary = bands[i]
		var heading := deg_to_rad(float(band.dir_deg))
		var width := deg_to_rad(27.0 + 12.0 * i)
		# Stratify directions. Four half-amplitude waves preserve band energy.
		for j in 4:
			var index := i * 4 + j
			var angle := heading + width * ((j + rng.randf()) * 0.5 - 1.0)
			var direction := Vector2.from_angle(angle)
			var length_m := float(band.len_m) * exp(rng.randf_range(-0.22, 0.28))
			var k := TAU / length_m
			var a := float(band.amp_m) * scale * 0.5
			var horizontal := direction * (a * float(band.steep) / k)
			waves[index] = Vector4(direction.x * k, direction.y * k, a, sqrt(9.81 * k))
			shapes[index] = Vector4(horizontal.x, horizontal.y, rng.randf() * TAU, 0.0)
	if bands.size() >= 2:
		var wind: float = deg_to_rad(float(bands[1].dir_deg))
		var gain := minf(1.0, float(bands[1].amp_m) * scale * 40.0)
		for j in TOTAL_COUNT - SWELL_COUNT:
			var t := (j + rng.randf()) / (TOTAL_COUNT - SWELL_COUNT)
			var k := TAU / (0.78 * pow(0.045 / 0.78, t))
			var direction := Vector2.from_angle(wind + rng.randf_range(-1.0, 1.0) * (0.8 + t))
			var a := gain * lerpf(0.018, 0.009, t) / k
			var omega := sqrt(9.81 * k + 0.000074 * k * k * k)
			waves[SWELL_COUNT + j] = Vector4(direction.x * k, direction.y * k, a, omega)
			shapes[SWELL_COUNT + j] = Vector4(0.0, 0.0, rng.randf() * TAU, 0.0)
	return {"waves": waves, "shapes": shapes}


static func offset(cfg: Dictionary, p: Vector2, t: float) -> Vector3:
	var field := spectrum(cfg)
	var result := Vector3.ZERO
	for i in SWELL_COUNT:
		var w: Vector4 = field.waves[i]
		var shape: Vector4 = field.shapes[i]
		var f := Vector2(w.x, w.y).dot(p) - w.w * t + shape.z
		result += Vector3(shape.x * cos(f), w.z * sin(f), shape.y * cos(f))
	return result


static func normal(cfg: Dictionary, p: Vector2, t: float) -> Vector3:
	var field := spectrum(cfg)
	var slope := Vector2.ZERO
	for i in TOTAL_COUNT:
		var w: Vector4 = field.waves[i]
		var k := Vector2(w.x, w.y)
		var f: float = k.dot(p) - w.w * t + field.shapes[i].z
		slope += w.z * k * cos(f)
	return Vector3(-slope.x, 1.0, -slope.y).normalized()


static func surface_y(cfg: Dictionary, xz: Vector2, t: float) -> float:
	var p := xz
	var o := offset(cfg, p, t)
	p = xz - Vector2(o.x, o.z)
	o = offset(cfg, p, t)
	p = xz - Vector2(o.x, o.z)
	return offset(cfg, p, t).y

static func water_level(cfg: Dictionary) -> float:
	return float(cfg.get("level", 0.0))

static func vertex_areas(mesh: Mesh) -> PackedFloat32Array:
	var arrays := mesh.surface_get_arrays(0)
	var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var areas := PackedFloat32Array()
	areas.resize(verts.size())
	areas.fill(0.0)
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var tri_area := (verts[b] - verts[a]).cross(verts[c] - verts[a]).length() * 0.5
		var share := tri_area / 3.0
		areas[a] += share
		areas[b] += share
		areas[c] += share
	return areas

static func vertex_normals(mesh: Mesh) -> PackedVector3Array:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL] as PackedVector3Array
