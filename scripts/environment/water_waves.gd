class_name WaterWaves

static func offset(cfg: Dictionary, p: Vector2, t: float) -> Vector3:
	var dx := 0.0
	var dy := 0.0
	var dz := 0.0
	var wave_set: Array = cfg.get("wave_set", [])
	var amp_scale := float(cfg.get("wave_amp_scale", 1.0))
	for w in wave_set:
		var dir_rad := deg_to_rad(float(w["dir_deg"]))
		var dir := Vector2(cos(dir_rad), sin(dir_rad))
		var len_m := float(w["len_m"])
		var amp_m := float(w["amp_m"]) * amp_scale
		var steep := float(w["steep"])
		var k := TAU / len_m
		var c := sqrt(9.81 / k)
		var f := k * (dir.dot(p) - c * t)
		var a := amp_m * steep / k
		dx += dir.x * a * cos(f)
		dz += dir.y * a * cos(f)
		dy += amp_m * sin(f)
	return Vector3(dx, dy, dz)

static func normal(cfg: Dictionary, p: Vector2, t: float) -> Vector3:
	var nx := 0.0
	var nz := 0.0
	var wave_set: Array = cfg.get("wave_set", [])
	var amp_scale := float(cfg.get("wave_amp_scale", 1.0))
	for w in wave_set:
		var dir_rad := deg_to_rad(float(w["dir_deg"]))
		var dir := Vector2(cos(dir_rad), sin(dir_rad))
		var len_m := float(w["len_m"])
		var amp_m := float(w["amp_m"]) * amp_scale
		var steep := float(w["steep"])
		var k := TAU / len_m
		var c := sqrt(9.81 / k)
		var f := k * (dir.dot(p) - c * t)
		var wa := amp_m * steep
		nx -= dir.x * wa * cos(f)
		nz -= dir.y * wa * cos(f)
	return Vector3(nx, 1.0, nz).normalized()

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
