class_name Vegetation
extends RefCounted

const _TF := preload("res://scripts/gen/terrain_field.gd")

const BLADES_PER_TUFT := 6

# ── Grass ─────────────────────────────────────────────────────────────────────

static func build_grass(field, cfg: Dictionary, seed_value: int) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 100

	var budget: int          = int(cfg.get("grass_budget", 45000))
	var blade_len: float     = float(cfg.get("blade_len_m", 0.34))
	var scatter_sand: int    = int(cfg.get("scatter_in_sand", 120))
	var height_jitter: float = float(cfg.get("height_jitter", 0.34))
	var tilt_deg: float      = float(cfg.get("tilt_deg", 7.0))

	var patch := FastNoiseLite.new()
	patch.noise_type      = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	patch.seed            = seed_value + 101
	patch.frequency       = float(cfg.get("patch_scale", 0.09))
	patch.fractal_octaves = 3

	# one tuft mesh, all instances share it
	var blade_mesh := _make_tuft_mesh(blade_len)

	var mm               := MultiMesh.new()
	mm.transform_format   = MultiMesh.TRANSFORM_3D
	mm.use_colors         = true
	mm.mesh               = blade_mesh

	var xforms: Array[Transform3D] = []
	var colors: Array[Color]       = []

	var half: float = TerrainField.WORLD_SIZE * 0.5
	var cell: float = sqrt(TerrainField.WORLD_SIZE * 22.0 / float(budget))

	var xi: float = -half
	while xi < half:
		var zi: float = -half
		while zi < field.edge_z(xi) + 0.25:
			var px: float = xi + rng.randf() * cell
			var pz: float = zi + rng.randf() * cell
			var mask: float = field.grass_mask_at(px, pz)
			var pv: float = clampf(0.5 + 0.5 * patch.get_noise_2d(px, pz), 0.0, 1.0)
			if mask < rng.randf():
				zi += cell
				continue

			var y: float = field.height_at(px, pz)
			var yaw: float = rng.randf() * TAU
			# tall clumps and short clumps, not one uniform height
			var sy: float = (1.0 - height_jitter * 0.5 + rng.randf() * height_jitter) \
				* (0.62 + 0.78 * pv)
			var sxz: float = rng.randf_range(0.85, 1.20)
			var tilt_x: float = deg_to_rad(rng.randf_range(-tilt_deg, tilt_deg))
			var tilt_z: float = deg_to_rad(rng.randf_range(-tilt_deg, tilt_deg))
			var basis := Basis.from_euler(Vector3(tilt_x, 0.0, tilt_z)) \
				* Basis.from_euler(Vector3(0.0, yaw, 0.0))
			basis = basis.scaled(Vector3(sxz, sy, sxz))
			xforms.append(Transform3D(basis, Vector3(px, y - 0.015, pz)))

			# value spread: some tufts in shadow, some catching the sun
			var shade: float = rng.randf_range(0.74, 1.10) * (0.90 + 0.16 * pv)
			colors.append(Color(
				shade * rng.randf_range(0.93, 1.05),
				shade * rng.randf_range(0.95, 1.06),
				shade * rng.randf_range(0.84, 0.98)))
			zi += cell
		xi += cell

	# strays on the sand lip: breaks the mown edge
	var placed_sand := 0
	var attempts    := 0
	while placed_sand < scatter_sand and attempts < scatter_sand * 40:
		attempts += 1
		var px: float = rng.randf_range(-half, half)
		var pz: float = field.edge_z(px) + rng.randf_range(-0.35, 0.45)
		var mask: float = field.grass_mask_at(px, pz)
		if mask <= 0.0 or mask > 0.35:
			continue
		var y: float = field.height_at(px, pz)
		var sy: float = rng.randf_range(0.5, 0.8)
		var xf := Transform3D(
			Basis.from_euler(Vector3(0.0, rng.randf() * TAU, 0.0)).scaled(Vector3(1.0, sy, 1.0)),
			Vector3(px, y - 0.015, pz))
		xforms.append(xf)
		colors.append(Color(
			rng.randf_range(0.78, 0.98),
			rng.randf_range(0.84, 1.02),
			rng.randf_range(0.72, 0.92)))
		placed_sand += 1

	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])

	var mmi      := MultiMeshInstance3D.new()
	mmi.name      = "Grass"
	mmi.multimesh = mm

	var mat := ShaderMaterial.new()
	var shader_path := "res://assets/shaders/grass.gdshader"
	mat.shader = load(shader_path) if ResourceLoader.exists(shader_path) \
		else _fallback_grass_shader()

	mat.set_shader_parameter("noise_tex",
		ImageTexture.create_from_image(_TF.make_noise_texture(seed_value + 102, 0.055, 3)))
	mat.set_shader_parameter("base_color",    Color(0.19, 0.31, 0.09))
	mat.set_shader_parameter("tip_color",     Color(0.52, 0.70, 0.21))
	mat.set_shader_parameter("root_shadow",   0.34)
	mat.set_shader_parameter("sss_amount",    0.45)
	mat.set_shader_parameter("wind_strength", 0.05)
	mat.set_shader_parameter("alpha_feather", 0.10)
	mmi.material_override = mat

	return mmi

# ── Flowers ────────────────────────────────────────────────────────────────────

static func build_flowers(field, cfg: Dictionary, seed_value: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 200

	var root := Node3D.new()
	root.name = "Flowers"

	var cluster_count:  int   = int(cfg.get("cluster_count", 3))
	var cluster_radius: float = float(cfg.get("cluster_radius_m", 1.7))
	var density_low:    float = float(cfg.get("density_low", 0.15))
	var density_high:   float = float(cfg.get("density_high", 0.62))
	var edge_falloff:   float = float(cfg.get("edge_falloff", 1.8))
	var stem_len:       float = float(cfg.get("stem_len_m", 0.26))
	var scatter_stems:  int   = int(cfg.get("scatter_stems", 14))
	var centers: Array        = cfg.get("cluster_centers", [])

	var n_flower := FastNoiseLite.new()
	n_flower.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_flower.seed       = seed_value + 201
	n_flower.frequency  = 0.15
	n_flower.fractal_octaves = 3

	var n_scatter := FastNoiseLite.new()
	n_scatter.seed      = seed_value + 202
	n_scatter.frequency = 0.08

	var hue_colors := [
		Color(0.66, 0.56, 1.00),
		Color(0.95, 0.72, 0.84),
		Color(0.98, 0.96, 0.90),
	]
	var hue_weights := [0.62, 0.24, 0.14]

	var shader: Shader
	var shader_path := "res://assets/shaders/flower.gdshader"
	if ResourceLoader.exists(shader_path):
		shader = load(shader_path)

	var mmi_list: Array[MultiMeshInstance3D] = []
	for h in 3:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors       = true
		mm.mesh             = _make_flower_mesh(stem_len)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Flowers_%d" % h
		mmi.multimesh = mm
		var mat := ShaderMaterial.new()
		if shader:
			mat.shader = shader
		mat.set_shader_parameter("petal_color", hue_colors[h])
		mat.set_shader_parameter("rim_amount", 0.30)
		mmi.material_override = mat
		root.add_child(mmi)
		mmi_list.append(mmi)

	var per_hue_xforms: Array = [[], [], []]
	var per_hue_colors: Array = [[], [], []]

	var half := TerrainField.WORLD_SIZE * 0.5

	for ci in cluster_count:
		var cx: float
		var cz: float
		if ci < centers.size():
			cx = float(centers[ci][0])
			cz = float(centers[ci][1])
		else:
			cx = rng.randf_range(-half * 0.6, half * 0.6)
			cz = rng.randf_range(-half * 0.6, half * 0.6)

		if field.grass_mask_at(cx, cz) < 0.85:
			var found := false
			for _try in 60:
				var tx: float = cx + rng.randf_range(-2.0, 2.0)
				var tz: float = cz + rng.randf_range(-3.5, 0.5)
				if field.grass_mask_at(tx, tz) > 0.9:
					cx = tx
					cz = tz
					found = true
					break
			if not found:
				continue

		var count: int = int(cluster_radius * cluster_radius * density_high * 420.0)
		for _f in count:
			var r: float     = cluster_radius * pow(rng.randf(), 0.55)
			var theta: float = rng.randf() * TAU
			var px: float    = cx + cos(theta) * r
			var pz: float    = cz + sin(theta) * r
			var density: float = 1.0 - smoothstep(0.55, 1.0, r / cluster_radius)
			density            = pow(density, edge_falloff)
			if rng.randf() > density * density_high:
				continue
			if n_flower.get_noise_2d(px * 0.15, pz * 0.15) < density_low:
				continue
			if field.grass_mask_at(px, pz) < 0.7:
				continue
			_add_flower(field, rng, px, pz, per_hue_xforms, per_hue_colors, hue_weights)

	var placed := 0
	var tries  := 0
	while placed < scatter_stems and tries < scatter_stems * 40:
		tries += 1
		var px: float = rng.randf_range(-half * 0.7, half * 0.7)
		var pz: float = rng.randf_range(-half * 0.7, half * 0.7)
		if field.grass_mask_at(px, pz) < 0.55:
			continue
		if n_scatter.get_noise_2d(px, pz) < 0.05:
			continue
		_add_flower(field, rng, px, pz, per_hue_xforms, per_hue_colors, [0.72, 0.18, 0.10])
		placed += 1

	for h in 3:
		var xlist: Array = per_hue_xforms[h]
		var clist: Array = per_hue_colors[h]
		var mm: MultiMesh = mmi_list[h].multimesh
		mm.instance_count = xlist.size()
		for i in xlist.size():
			mm.set_instance_transform(i, xlist[i])
			mm.set_instance_color(i, clist[i])

	return root

static func _add_flower(field, rng: RandomNumberGenerator, px: float, pz: float,
		xforms: Array, colors: Array, weights: Array) -> void:
	var y: float  = field.height_at(px, pz)
	var sy: float = rng.randf_range(0.85, 1.35)
	var xf := Transform3D(
		Basis.from_euler(Vector3(0.0, rng.randf() * TAU, 0.0)).scaled(Vector3(sy, sy, sy)),
		Vector3(px, y, pz))

	var roll: float = rng.randf()
	var hue_idx: int = 0
	if roll > float(weights[0]):
		hue_idx = 1
		if roll > float(weights[0]) + float(weights[1]):
			hue_idx = 2

	var v: float = rng.randf_range(0.88, 1.12)
	xforms[hue_idx].append(xf)
	colors[hue_idx].append(Color(v, v * rng.randf_range(0.96, 1.04), v))

# ── Mesh helpers ──────────────────────────────────────────────────────────────

# One tuft = BLADES_PER_TUFT curved blades, each two quads tall.
# Per-instance cost stays low; blades per square metre goes up 6x versus a single blade.
static func _make_tuft_mesh(blade_len: float) -> Mesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9182

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var rows: Array[float] = [0.0, 0.55, 1.0]
	for b in BLADES_PER_TUFT:
		var yaw: float = TAU * (float(b) + rng.randf_range(-0.35, 0.35)) / float(BLADES_PER_TUFT)
		var dir  := Vector3(cos(yaw), 0.0, sin(yaw))
		var side := Vector3(-sin(yaw), 0.0, cos(yaw))
		var off  := dir * rng.randf_range(0.0, 0.05)
		var h: float = blade_len * rng.randf_range(0.68, 1.20)
		var w: float = rng.randf_range(0.015, 0.026)
		var bend: float = h * rng.randf_range(0.08, 0.28)

		var p: Array[Vector3] = []
		var hw: Array[float] = []
		for t in rows:
			p.append(off + Vector3(0.0, h * t, 0.0) + dir * (bend * t * t))
			hw.append(w * (1.0 - 0.82 * t))

		var n := side.cross(Vector3.UP).normalized()
		for s in 2:
			var a0: Vector3 = p[s]     - side * hw[s]
			var b0: Vector3 = p[s]     + side * hw[s]
			var a1: Vector3 = p[s + 1] - side * hw[s + 1]
			var b1: Vector3 = p[s + 1] + side * hw[s + 1]
			_add_quad(st, a0, b0, b1, a1, rows[s], rows[s + 1], n)

	return st.commit()

static func _add_quad(st: SurfaceTool, a0: Vector3, b0: Vector3, b1: Vector3, a1: Vector3,
		v0: float, v1: float, normal: Vector3) -> void:
	var uv := [Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1)]
	var order := [a0, b0, b1, a0, b1, a1]
	var uvo   := [0, 1, 2, 0, 2, 3]
	for i in 6:
		st.set_uv(uv[uvo[i]])
		st.set_normal(normal)
		st.add_vertex(order[i])

static func _make_flower_mesh(stem_len: float) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.075
	var h := stem_len + 0.13
	for rot_y in [0.0, PI * 0.5]:
		var b := Basis.from_euler(Vector3(0.0, rot_y, 0.0))
		var v: Array[Vector3] = [
			b * Vector3(-w, 0.0, 0.0),
			b * Vector3( w, 0.0, 0.0),
			b * Vector3( w, h,   0.0),
			b * Vector3(-w, h,   0.0),
		]
		var uv: Array[Vector2] = [Vector2(0,0), Vector2(1,0), Vector2(1,1), Vector2(0,1)]
		var n := b * Vector3(0.0, 0.0, 1.0)
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[idx]); st.set_normal(n); st.add_vertex(v[idx])
	return st.commit()

static func _fallback_grass_shader() -> Shader:
	var s := Shader.new()
	s.code = """shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha, diffuse_burley;
void fragment() { ALBEDO = vec3(0.4, 0.7, 0.2); ALPHA = 1.0; }
"""
	return s
