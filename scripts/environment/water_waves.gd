class_name WaterWaves

# Four directional samples for each of the three swell bands. Shorter waves
# only affect the normal and unresolved slope variance.
const SWELL_COUNT := 12
const TOTAL_COUNT := 24
const SHORT_SLOPE_VARIANCE := 0.0017532
const GRAVITY := 9.81
const SURFACE_TENSION_OVER_DENSITY := 0.000074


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
			var steep := float(band.steep)
			var horizontal := direction * (a * steep / k)
			# Zero-mean second harmonic. Keep the trough slope factor positive.
			var crest := clampf(0.34 * steep, 0.0, 0.40)
			waves[index] = Vector4(direction.x * k, direction.y * k, a, sqrt(GRAVITY * k))
			shapes[index] = Vector4(horizontal.x, horizontal.y, rng.randf() * TAU, crest)
	if bands.size() >= 2:
		var wind: float = deg_to_rad(float(bands[1].dir_deg))
		var gain := minf(1.0, float(bands[1].amp_m) * scale * 40.0)
		_short_waves(waves, shapes, rng, wind, gain)
	return {"waves": waves, "shapes": shapes}


static func _short_waves(waves: PackedVector4Array, shapes: PackedVector4Array,
		rng: RandomNumberGenerator, wind: float, gain: float) -> void:
	# Sample four log-wavenumber bands across three 60-degree sectors.
	# In log k the slope variance density is the curvature spectrum k³ S(k).
	var km := sqrt(GRAVITY / SURFACE_TENSION_OVER_DENSITY)
	var total := 0.0
	for j in TOTAL_COUNT - SWELL_COUNT:
		var t := (j + rng.randf()) / (TOTAL_COUNT - SWELL_COUNT)
		var k := TAU / (0.48 * pow(0.018 / 0.48, t))
		var c := sqrt(GRAVITY / k + SURFACE_TENSION_OVER_DENSITY * k)
		# Elfouhaily short-wave shape. Constant factors cancel on normalization.
		var weight := exp(-0.25 * pow(k / km - 1.0, 2.0)) / c
		var sector := ((j + 1) % 3 - 1) * PI / 3.0
		weight *= 1.0 + 0.30 * cos(2.0 * sector)
		total += weight
		# Preserve the first heading used for wind patch advection.
		var spread := 0.1 if j == 0 else 0.35
		var direction := Vector2.from_angle(wind + sector + rng.randf_range(-spread, spread))
		waves[SWELL_COUNT + j] = Vector4(direction.x * k, direction.y * k, sqrt(weight) / k, k * c)
		shapes[SWELL_COUNT + j] = Vector4(direction.x, direction.y, rng.randf() * TAU, 0.0)
	# Each sinusoid contributes (amplitude * k)² / 2 before local gusts.
	var scale := gain * sqrt(2.0 * SHORT_SLOPE_VARIANCE / total)
	for i in range(SWELL_COUNT, TOTAL_COUNT):
		waves[i].z *= scale


static func offset(cfg: Dictionary, p: Vector2, t: float) -> Vector3:
	var field := spectrum(cfg)
	var result := Vector3.ZERO
	for i in SWELL_COUNT:
		var w: Vector4 = field.waves[i]
		var shape: Vector4 = field.shapes[i]
		var f := Vector2(w.x, w.y).dot(p) - w.w * t + shape.z
		var s := sin(f)
		var height := w.z * (s + shape.w * (s * s - 0.5))
		result += Vector3(shape.x * cos(f), height, shape.y * cos(f))
	return result


static func normal(cfg: Dictionary, p: Vector2, t: float) -> Vector3:
	var field := spectrum(cfg)
	var slope := Vector2.ZERO
	for i in TOTAL_COUNT:
		var w: Vector4 = field.waves[i]
		var k := Vector2(w.x, w.y)
		var f: float = k.dot(p) - w.w * t + field.shapes[i].z
		slope += w.z * k * cos(f) * (1.0 + 2.0 * field.shapes[i].w * sin(f))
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
