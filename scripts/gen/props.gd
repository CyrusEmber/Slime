class_name Props
extends RefCounted

const IsletAssets = preload("res://scripts/environment/islet_assets.gd")
const PALM_FROND_COUNT := 11


static func build_palms(field, cfg: Dictionary, seed_value: int, frond_builder := Callable()) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 400

	var root  := Node3D.new()
	root.name  = "Palms"

	var palm_positions: Array = cfg.get("palm_pos", [[7.5, -1.2], [-4.0, 3.5]])

	var trunk_mat              := StandardMaterial3D.new()
	trunk_mat.albedo_color      = Color(0.52, 0.40, 0.27)
	trunk_mat.roughness         = 0.95
	trunk_mat.vertex_color_use_as_albedo = true

	for i in palm_positions.size():
		var pos2: Array = palm_positions[i]
		var px: float = float(pos2[0])
		var pz: float = float(pos2[1])
		var py: float = field.height_at(px, pz)

		var palm := Node3D.new()
		palm.name = "Palm%d" % i
		palm.position = Vector3(px, py, pz)

		var height:  float = rng.randf_range(3.8, 4.6)
		var lean:    float = rng.randf_range(7.0, 12.0)

		# trunk: curved, flared at the base, one mesh
		var trunk_mi := MeshInstance3D.new()
		trunk_mi.name = "Trunk"
		trunk_mi.mesh = _make_trunk_mesh(height, lean, rng)
		trunk_mi.set_surface_override_material(0, trunk_mat)
		palm.add_child(trunk_mi)

		var lean_rad: float = deg_to_rad(lean)
		var top_offset: float = height * tan(lean_rad)

		# crown
		var crown := Node3D.new()
		crown.name = "Crown"
		crown.position = Vector3(0.0, height, -top_offset)
		palm.add_child(crown)

		var frond_len: float  = rng.randf_range(2.3, 2.7)
		var droop: float      = rng.randf_range(0.95, 1.25)

		for f in PALM_FROND_COUNT:
			var rotation := _frond_rotation(f, rng)
			var frond_mi := MeshInstance3D.new()
			if frond_builder.is_valid():
				frond_mi.mesh = frond_builder.call(frond_len, droop, rng)
			else:
				frond_mi.mesh = _make_frond_mesh(frond_len, droop, rng)

			var brightness: float = rng.randf_range(0.78, 1.12)
			var fmat := StandardMaterial3D.new()
			fmat.albedo_color = Color(0.26 * brightness, 0.55 * brightness, 0.17 * brightness)
			fmat.roughness    = 0.88
			fmat.cull_mode    = BaseMaterial3D.CULL_DISABLED
			fmat.backlight_enabled = true
			fmat.backlight       = Color(0.30, 0.42, 0.12)
			frond_mi.set_surface_override_material(0, fmat)

			frond_mi.rotation = rotation
			crown.add_child(frond_mi)

		root.add_child(palm)

	return root


static func make_palm_parts(variant_seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = variant_seed
	var height := rng.randf_range(3.8, 4.6)
	var lean := rng.randf_range(7.0, 12.0)
	var trunk := _make_trunk_mesh(height, lean, rng)
	var crown_offset := Vector3(0.0, height, -height * tan(deg_to_rad(lean)))
	var length := rng.randf_range(2.3, 2.7)
	var droop := rng.randf_range(0.95, 1.25)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for index in PALM_FROND_COUNT:
		var basis := Basis.from_euler(_frond_rotation(index, rng))
		var frond := IsletAssets.palm_frond(length, droop, rng)
		var arrays := frond.surface_get_arrays(0)
		var frond_vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var frond_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var frond_colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var brightness := rng.randf_range(0.78, 1.12)
		for vertex in frond_vertices.size():
			vertices.append(crown_offset + basis * frond_vertices[vertex])
			normals.append(basis * frond_normals[vertex])
			var color := frond_colors[vertex]
			colors.append(Color(color.r * brightness, color.g * brightness, color.b * brightness))

	var crown := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	crown.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return {"trunk": trunk, "crown": crown}


static func _frond_rotation(index: int, rng: RandomNumberGenerator) -> Vector3:
	var yaw := index * TAU / PALM_FROND_COUNT + rng.randf_range(-0.18, 0.18)
	# Fronds on the lean side sag more.
	var sag := absf(sin(yaw * 0.5))
	var pitch := deg_to_rad(rng.randf_range(-18.0, -32.0) - sag * 14.0)
	var roll := deg_to_rad(rng.randf_range(-8.0, 8.0))
	return Vector3(pitch, yaw, roll)


static func build_rocks(field, cfg: Dictionary, seed_value: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 500

	var root      := Node3D.new()
	root.name     = "Rocks"

	var rock_count: int = int(cfg.get("rock_count", 5))
	var rock_mat := StandardMaterial3D.new()
	rock_mat.vertex_color_use_as_albedo = true
	rock_mat.roughness = 0.95
	rock_mat.metallic  = 0.0

	var placed   := 0
	var attempts := 0
	while placed < rock_count and attempts < rock_count * 100:
		attempts += 1
		var px: float = rng.randf_range(-18.0, 18.0)
		var pz: float = rng.randf_range(-18.0, 18.0)
		var mask: float = field.grass_mask_at(px, pz)
		if not (mask > 0.6 or mask < 0.2):
			continue

		var sx: float = rng.randf_range(0.7, 1.5)
		var sy: float = rng.randf_range(0.5, 0.95)
		var sz: float = rng.randf_range(0.7, 1.5)

		var mi := MeshInstance3D.new()
		var on_grass: bool = mask > 0.6
		mi.mesh = _make_rock_mesh(rng, true) if on_grass else make_shore_stone(rng)
		mi.set_surface_override_material(0, rock_mat)
		mi.scale    = Vector3(sx, sy, sz)
		mi.rotation = Vector3(0.0, rng.randf() * TAU, 0.0)
		# Shore slabs straddle their local ground plane. Land boulders sit deeper.
		var burial := 0.225 * sy if on_grass else 0.0
		mi.position = Vector3(px, field.height_at(px, pz) - burial, pz)
		root.add_child(mi)
		placed += 1

	return root


static func _make_trunk_mesh(height: float, lean_deg: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var segs  := 9
	var sides := 12
	var lean  := deg_to_rad(lean_deg)

	var pts: Array[Vector3] = []
	var radii: Array[float] = []
	for i in segs + 1:
		var t: float = float(i) / float(segs)
		var off: float = height * tan(lean) * t * t
		pts.append(Vector3(0.0, height * t, -off))
		var r: float = lerpf(0.21, 0.095, pow(t, 0.7))
		r *= 1.0 + 0.10 * sin(t * 26.0)          # ring scars
		radii.append(r)

	var verts: Array[Vector3] = []
	var cols:  Array[Color]   = []

	var base_col := Color(0.50, 0.40, 0.28)
	for i in segs:
		for s in sides:
			var a0: float = TAU * float(s) / float(sides)
			var a1: float = TAU * float(s + 1) / float(sides)
			var p0: Vector3 = pts[i]
			var p1: Vector3 = pts[i + 1]
			var r0: float = radii[i]
			var r1: float = radii[i + 1]
			var v00 := p0 + Vector3(cos(a0) * r0, 0.0, sin(a0) * r0)
			var v01 := p0 + Vector3(cos(a1) * r0, 0.0, sin(a1) * r0)
			var v10 := p1 + Vector3(cos(a0) * r1, 0.0, sin(a0) * r1)
			var v11 := p1 + Vector3(cos(a1) * r1, 0.0, sin(a1) * r1)
			var shade: float = rng.randf_range(0.82, 1.08)
			var c0 := Color(base_col.r * shade, base_col.g * shade, base_col.b * shade)
			var c1 := Color(base_col.r * shade * 0.92, base_col.g * shade * 0.92, base_col.b * shade * 0.92)
			verts.append_array([v00, v10, v11, v00, v11, v01])
			cols.append_array([c0, c1, c1, c0, c1, c0])

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in verts.size():
		st.set_color(cols[i])
		st.add_vertex(verts[i])
	st.generate_normals()
	return st.commit()


static func _make_frond_mesh(length: float, droop: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var steps := 14
	var verts: Array[Vector3] = []
	var cols:  Array[Color]   = []

	# V-shaped cross-section: a raised midrib catches the light, the two
	# halves droop away from it, which is what stops the frond reading as a star
	var ridge_drop := 0.22

	for s in steps:
		var t0: float = float(s)     / float(steps)
		var t1: float = float(s + 1) / float(steps)
		var w0: float = lerpf(0.42, 0.035, pow(t0, 0.85))
		var w1: float = lerpf(0.42, 0.035, pow(t1, 0.85))
		var y0: float = -droop * t0 * t0
		var y1: float = -droop * t1 * t1
		var z0: float = t0 * length
		var z1: float = t1 * length

		var m0  := Vector3(0.0, y0, z0)
		var m1  := Vector3(0.0, y1, z1)
		var l0  := Vector3(-w0, y0 - w0 * ridge_drop, z0)
		var l1  := Vector3(-w1, y1 - w1 * ridge_drop, z1)
		var r0  := Vector3( w0, y0 - w0 * ridge_drop, z0)
		var r1  := Vector3( w1, y1 - w1 * ridge_drop, z1)

		var sh0: float = rng.randf_range(0.86, 1.10)
		var sh1: float = rng.randf_range(0.86, 1.10)
		var c0 := Color(sh0, sh0, sh0 * 0.92)
		var c1 := Color(sh1, sh1, sh1 * 0.92)

		# upper surfaces (wound CCW looking down)
		verts.append_array([l0, m0, m1, l0, m1, l1])
		cols.append_array([c0, c0, c1, c0, c1, c1])
		verts.append_array([m0, r0, r1, m0, r1, m1])
		cols.append_array([c0, c0, c1, c0, c1, c1])
		# undersides reversed, so backface culling still works
		verts.append_array([m0, l0, l1, m0, l1, m1])
		cols.append_array([c0, c0, c1, c0, c1, c1])
		verts.append_array([r0, m0, m1, r0, m1, r1])
		cols.append_array([c0, c0, c1, c0, c1, c1])

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in verts.size():
		st.set_color(cols[i])
		st.add_vertex(verts[i])
	st.generate_normals()
	return st.commit()


static func make_shore_stone(rng: RandomNumberGenerator) -> ArrayMesh:
	var sides := rng.randi_range(8, 11)
	var phase := rng.randf() * TAU
	var tilt := Vector2(rng.randf_range(-0.10, 0.10), rng.randf_range(-0.12, 0.12))
	var crown_offset := Vector2(rng.randf_range(-0.09, 0.09), rng.randf_range(-0.06, 0.06))
	var crown_height := rng.randf_range(0.14, 0.22)
	var fracture_axis := Vector2.from_angle(phase + 0.9)
	var sole := PackedVector3Array()
	var ledge := PackedVector3Array()
	var rim := PackedVector3Array()
	var crown := PackedVector3Array()
	for i in sides:
		var angle := phase + (i + rng.randf_range(-0.19, 0.19)) * TAU / sides
		var footprint := Vector2(cos(angle) * 0.68, sin(angle) * 0.47) * rng.randf_range(0.84, 1.12)
		var lip_height := 0.065 + tilt.dot(footprint) * 0.5
		# One exposed bedding shelf tapers back into the opposite face.
		var exposed := smoothstep(-0.18, 0.38, footprint.dot(fracture_axis))
		var shoulder := footprint * (0.98 - exposed * rng.randf_range(0.17, 0.37)) + crown_offset * 0.25
		var cap := shoulder * rng.randf_range(0.72, 0.95) + crown_offset * 0.75
		var fracture_drop := maxf(0.0, -cap.dot(fracture_axis) - 0.07) * 0.22
		sole.append(Vector3(footprint.x * 0.88, -0.13, footprint.y * 0.88))
		ledge.append(Vector3(footprint.x, lip_height, footprint.y))
		rim.append(Vector3(shoulder.x, lip_height + rng.randf_range(0.016, 0.039), shoulder.y))
		crown.append(Vector3(cap.x, crown_height + tilt.dot(cap) - fracture_drop, cap.y))

	var top := Vector3(crown_offset.x, crown_height + tilt.dot(crown_offset) + 0.019, crown_offset.y)
	var rings := [sole, ledge, rim, crown]
	var tones := [Color("686966"), Color("91908a"), Color("797d7b")]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in sides:
		var j := (i + 1) % sides
		for band in tones.size():
			var lower: PackedVector3Array = rings[band]
			var upper: PackedVector3Array = rings[band + 1]
			var tone: Color = tones[band].darkened(rng.randf_range(0.0, 0.055))
			_stone_face(st, lower[i], lower[j], upper[j], tone)
			_stone_face(st, lower[i], upper[j], upper[i], tone)
		_stone_face(st, crown[i], crown[j], top, Color("919390"))
		_stone_face(st, sole[j], sole[i], Vector3(0, -0.13, 0), Color("686966"))
	return st.commit()


static func _stone_face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	# Godot's front faces wind clockwise.
	var normal := (c - a).cross(b - a).normalized()
	st.set_normal(normal)
	st.set_color(color.srgb_to_linear())
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


static func _make_rock_mesh(rng: RandomNumberGenerator, mossy: bool) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius           = 0.5
	sphere.height           = 1.0
	sphere.radial_segments  = 20
	sphere.rings            = 10

	var arr := sphere.get_mesh_arrays()
	var src_verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array     = arr[Mesh.ARRAY_INDEX]

	var n := FastNoiseLite.new()
	n.noise_type      = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed            = rng.randi()
	n.frequency       = 1.8
	n.fractal_octaves = 3

	var disp: Array[Vector3] = []
	for v in src_verts:
		var d: float = n.get_noise_3dv(v * 2.4)
		var flattened: Vector3 = v * (1.0 + 0.34 * d)
		if flattened.y < -0.22:
			flattened.y = -0.22 + (flattened.y + 0.22) * 0.15   # sits flat on the ground
		disp.append(flattened)

	var rock_col := Color(0.46, 0.45, 0.42)
	var moss_col := Color(0.36, 0.45, 0.20)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri_count: int = indices.size() / 3
	for tri in tri_count:
		var ia: int = indices[tri * 3]
		var ib: int = indices[tri * 3 + 1]
		var ic: int = indices[tri * 3 + 2]
		var va: Vector3 = disp[ia]
		var vb: Vector3 = disp[ib]
		var vc: Vector3 = disp[ic]
		var face_n: Vector3 = (vb - va).cross(vc - va).normalized()
		for v in [va, vb, vc]:
			var shade: float = rng.randf_range(0.90, 1.08)
			var col := Color(rock_col.r * shade, rock_col.g * shade, rock_col.b * shade)
			if mossy:
				var up: float = clampf((v.y + 0.22) / 0.72, 0.0, 1.0)
				var m: float = smoothstep(0.45, 0.95, up) * smoothstep(0.2, 0.9, n.get_noise_3dv(v * 4.0) + 0.3)
				col = col.lerp(moss_col, clampf(m, 0.0, 0.85))
			st.set_color(col)
			st.set_normal(face_n)
			st.add_vertex(v)

	return st.commit()
