extends SceneTree

const WW = preload("res://scripts/environment/water_waves.gd")

func _initialize() -> void:
	var environment: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/environment.json"))
	var cfg: Dictionary = environment["water"]
	print("=== TEST: water waves ===")
	var ok := true
	var spectrum_ok := _check_bands(cfg)
	print("PASS_directional_bands=", spectrum_ok)
	ok = ok and spectrum_ok
	var short_ok := _check_short_spectrum(cfg)
	print("PASS_short_spectrum=", short_ok)
	ok = ok and short_ok

	var sum_t0 := 0.0
	var p := Vector2(0.0, 0.0)
	for t in [0.0, 0.37, 11.5]:
		var o := WW.offset(cfg, p, t)
		sum_t0 += o.length()
	var o5 := WW.offset(cfg, Vector2(5.0, 0.0), 0.37)
	sum_t0 += o5.length()
	print("wave_sum=%.6f" % sum_t0)
	ok = ok and sum_t0 > 0.001

	var y_origin := WW.surface_y(cfg, Vector2.ZERO, 0.37)
	var y_east := WW.surface_y(cfg, Vector2(5.0, 0.0), 0.37)
	print("surface_y origin=%.6f east=%.6f" % [y_origin, y_east])
	ok = ok and abs(y_origin) < 1.0 and abs(y_east) < 1.0

	var n := WW.normal(cfg, Vector2(2.0, 1.0), 0.37)
	print("normal=(%.4f,%.4f,%.4f) len=%.4f" % [n.x, n.y, n.z, n.length()])
	ok = ok and abs(n.length() - 1.0) < 0.001 and n.y > 0.0

	var mesh := load("res://assets/models/slime_ball.obj") as Mesh
	var areas := WW.vertex_areas(mesh)
	var area_sum := 0.0
	for a in areas:
		area_sum += a
	var aabb := mesh.get_aabb()
	var aabb_area := (aabb.size.x * aabb.size.y + aabb.size.y * aabb.size.z + aabb.size.x * aabb.size.z) * 2.0
	print("area_sum=%.4f aabb_area=%.4f" % [area_sum, aabb_area])
	ok = ok and area_sum > 0.0 and area_sum < aabb_area * 4.0

	var normals := WW.vertex_normals(mesh)
	print("vertex_normals count=%d verts=%d" % [normals.size(), mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()])
	ok = ok and normals.size() == (mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()

	print("PASS_waves=%s (sum>0, normal unit, areas sane)" % str(ok))
	quit(0 if ok else 1)


func _check_bands(cfg: Dictionary) -> bool:
	var spectrum := WW.spectrum(cfg)
	var waves: PackedVector4Array = spectrum.waves
	var bands: Array = cfg.wave_set
	for i in bands.size():
		var energy := 0.0
		var direction := Vector2.from_angle(deg_to_rad(float(bands[i].dir_deg)))
		var left := false
		var right := false
		for j in 4:
			var wave := waves[i * 4 + j]
			var crest: float = spectrum.shapes[i * 4 + j].w
			if crest <= 0.0 or crest >= 0.5:
				return false
			var cross := direction.cross(Vector2(wave.x, wave.y))
			left = left or cross < 0.0
			right = right or cross > 0.0
			energy += wave.z * wave.z
		var amplitude := float(bands[i].amp_m) * float(cfg.wave_amp_scale)
		if not (left and right and is_equal_approx(energy, amplitude * amplitude)):
			return false
	var calm := cfg.duplicate(true)
	calm.wave_amp_scale = 0.0
	return WW.normal(calm, Vector2.ONE, 1.0).is_equal_approx(Vector3.UP)


func _check_short_spectrum(cfg: Dictionary) -> bool:
	var field := WW.spectrum(cfg)
	var wind := deg_to_rad(float(cfg.wave_set[1].dir_deg))
	var total := 0.0
	var shortest := 0.0
	for band in 4:
		var sectors := {}
		for j in 3:
			var wave: Vector4 = field.waves[WW.SWELL_COUNT + 3 * band + j]
			var k := Vector2(wave.x, wave.y)
			var wavelength := TAU / k.length()
			if not (wavelength >= 0.018 and wavelength <= 0.48 and wave.z > 0.0):
				return false
			var angle := angle_difference(wind, k.angle())
			sectors[roundi(angle / (PI / 3.0))] = true
			var variance := 0.5 * k.length_squared() * wave.z * wave.z
			total += variance
			if band == 3:
				shortest += variance
		if not sectors.has_all([-1, 0, 1]):
			return false
	# Match the previous surface's total slope variance at full strength.
	# Shortest wavelengths now carry more than one quarter of that budget.
	var gain := minf(1.0, float(cfg.wave_set[1].amp_m) * float(cfg.wave_amp_scale) * 40.0)
	return absf(total - 0.0017532 * gain * gain) < 0.000001 and shortest > total * 0.25
