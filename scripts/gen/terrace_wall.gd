class_name TerraceWall
extends RefCounted

# Dry-stone retaining wall: courses stacked vertically against the soil face.
# Stones interlock, no gaps; the face is what reads as a wall, so it is the
# only thing that must stay regular.

static func build(field, cfg: Dictionary, seed_value: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 300

	var root := Node3D.new()
	root.name = "TerraceWall"

	var wall_cfg: Dictionary = cfg.get("terrace_wall", {})
	if not wall_cfg.get("enabled", true):
		return root

	var course_h:     float = float(wall_cfg.get("course_height_m", 0.27))
	var width_min:    float = float((wall_cfg.get("stone_width_m", [0.26, 0.44]) as Array)[0])
	var width_max:    float = float((wall_cfg.get("stone_width_m", [0.26, 0.44]) as Array)[1])
	var depth_m:      float = float(wall_cfg.get("stone_depth_m", 0.30))
	var batter_m:     float = float(wall_cfg.get("batter_m", 0.05))
	var protrude_m:   float = float(wall_cfg.get("protrude_m", 0.06))
	var yaw_jitter:   float = deg_to_rad(float(wall_cfg.get("yaw_jitter_deg", 10)))
	var sink_m:       float = float(wall_cfg.get("sink_m", 0.05))

	var top: float   = field._grass_top()
	var lip: float   = field._lip_run()
	var riser: float = field._slope_run()
	var courses: int = int(ceil(top / course_h))

	var verts: Array[Vector3] = []
	var cols:  Array[Color]   = []

	for course in courses:
		var y_center: float = course * course_h + course_h * 0.5
		# face of the soil at this height, pushed out so stone fronts sit proud
		var u: float = clampf(1.0 - y_center / top, 0.0, 1.0)
		var z_face: float = 0.0  # resolved per x below

		var x: float = -20.0 + rng.randf() * 0.3
		if course % 2 == 1:
			x += 0.17
		while x <= 20.0:
			var width: float = rng.randf_range(width_min, width_max)
			var px: float = x + width * 0.5
			var ez: float = field.edge_z(px)
			var ez_next: float = field.edge_z(px + 0.2)
			var tangent: float = atan2(ez_next - ez, 0.2)

			z_face = ez + lip + riser * u + protrude_m + course * batter_m

			var hx: float = width * 0.5 * rng.randf_range(0.94, 1.0)
			var hy: float = course_h * 0.5 * rng.randf_range(0.96, 1.04)
			var hz: float = depth_m * 0.5 * rng.randf_range(0.85, 1.1)

			var y: float = y_center + rng.randf_range(-0.012, 0.012)
			if course == 0:
				y -= sink_m

			var yaw: float = tangent + rng.randf_range(-yaw_jitter, yaw_jitter)
			var basis := Basis.from_euler(Vector3(
				rng.randf_range(-0.05, 0.05), yaw, rng.randf_range(-0.05, 0.05)))

			_append_block(verts, cols, Vector3(px, y, z_face), basis,
				Vector3(hx, hy, hz), rng, course, courses)

			x += width * 0.99

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in verts.size():
		st.set_color(cols[i])
		st.add_vertex(verts[i])
	st.generate_normals()

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.94
	mat.metallic  = 0.0

	var mi := MeshInstance3D.new()
	mi.name = "WallMesh"
	mi.mesh = st.commit()
	mi.set_surface_override_material(0, mat)
	root.add_child(mi)

	return root


static func _append_block(verts: Array[Vector3], cols: Array[Color],
		center: Vector3, basis: Basis, half: Vector3,
		rng: RandomNumberGenerator, course: int, courses: int) -> void:
	var corner: Array[Vector3] = []
	for i in 8:
		var sx: float = 1.0 if (i & 1) else -1.0
		var sy: float = 1.0 if (i & 2) else -1.0
		var sz: float = 1.0 if (i & 4) else -1.0
		var local := Vector3(sx * half.x, sy * half.y, sz * half.z)
		local += Vector3(
			rng.randf_range(-0.07, 0.07) * half.x,
			rng.randf_range(-0.07, 0.07) * half.y,
			rng.randf_range(-0.07, 0.07) * half.z)
		corner.append(center + basis * local)

	var faces: Array = [
		[0, 2, 3, 1], [4, 5, 7, 6],
		[0, 1, 5, 4], [2, 6, 7, 3],
		[0, 4, 6, 2], [1, 3, 7, 5],
	]

	# lower courses sit in shadow from grass and from the course above
	var depth_shade: float = lerpf(0.62, 1.0, float(course) / float(max(courses - 1, 1)))
	var base := Color(0.56, 0.54, 0.50) * depth_shade

	for f in faces.size():
		var a: Vector3 = corner[faces[f][0]]
		var b: Vector3 = corner[faces[f][1]]
		var c: Vector3 = corner[faces[f][2]]
		var d: Vector3 = corner[faces[f][3]]

		var shade: float = rng.randf_range(0.86, 1.10)
		if f == 1:
			shade *= 1.14
		elif f == 0:
			shade *= 0.60
		var col := Color(base.r * shade, base.g * shade, base.b * shade)

		if rng.randf() < 0.30:
			col = col.lerp(Color(0.50, 0.52, 0.32), 0.22)   # lichen
		if rng.randf() < 0.15:
			col = col.lerp(Color(0.66, 0.58, 0.44), 0.25)   # warm stone

		verts.append_array([a, b, c, a, c, d])
		cols.append_array([col, col, col, col, col, col])
