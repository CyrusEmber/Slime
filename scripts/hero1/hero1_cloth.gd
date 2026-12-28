extends Node3D

const COLUMNS := 17
const ROWS := 25
const TOP := 0.952
const DROP := TOP - 0.024
const GUARDS := [
	[Vector3(0, 0.777, 0), 0.106, 0.335],
	[Vector3(0, 0.595, 0), 0.111, 0.245],
	[Vector3(0.105, 0.334, -0.016), 0.086, 0.605],
	[Vector3(-0.105, 0.334, -0.016), 0.086, 0.605],
]

var skeleton: Skeleton3D
var cape: GPUClothSolver
var _positions: Texture2D
var _rest_pose: ImageTexture
var nape: SpringBoneSimulator3D
var rest := PackedVector3Array()
var _last_position: Vector3
var _velocity := Vector3.ZERO
var _wind := Vector3.ZERO


static func _ridge(offset: float, width: float) -> float:
	return exp(-pow(offset / width, 2.0))


# Fan out at the jaw, then turn back in at the two ends tucked under the chin.
static func hem_flare(height_mm: float) -> float:
	return smoothstep(988.0, 1007.0, height_mm) * (1.0 - smoothstep(1009.0, 1058.0, height_mm))


# The centre seam is held up by the crest. Leave the brow where it meets the gold.
static func crown_lift(p: Vector3) -> float:
	var ridge := maxf(0.0, 9.0 - 0.31 * absf(p.x))
	return ridge * smoothstep(1120.0, 1150.0, p.y)


# Shape the V3 hood once in bind space. The two sides of the cloth share the
# same unwrap, so a fold moves the wool and its lining together. Units are mm.
static func _fit_hood(data: Array, assembled := false) -> void:
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
	var sewing := PackedVector2Array()
	sewing.resize(points.size())
	for i in points.size():
		var p := points[i] * 1000.0
		var h := 1190.0 - 310.0 * uv[i].y
		var angle := (uv[i].x - 0.5) * TAU
		# The assembled opening ends higher and already has a raised facing.
		if assembled:
			var offset := 10.0 * (1.0 - smoothstep(1015.0, 1055.0, h))
			h -= offset
			p.y -= offset * (1.0 - smoothstep(0.5, 1.4, absf(angle)))
		var side := signf(angle)
		# Keep inside/outside independent of the new fold angles.
		colors[i].g = smoothstep(-0.42, 0.16, normals[i].dot(Vector3(sin(angle), 0.0, cos(angle))))
		var rise := maxf(0.0, h - 1020.0)
		var opening := 49.4 - 0.21 * rise - 0.0016 * rise * rise
		opening -= 0.021 * pow(maxf(0.0, 1020.0 - h), 2.0)
		opening -= 0.017 * pow(maxf(0.0, h - 1105.0), 2.0)
		var d := maxf(0.0, absf(angle) * 100.0 - opening)
		var edge := 1.0 - smoothstep(0.0, 65.0, d)
		var cheek := 1.0 - smoothstep(1017.0, 1067.0, h)
		var chin := 1.0 - smoothstep(990.0, 1007.0, h)
		var tuck := 1.0 - smoothstep(990.0, 1012.0, h)
		var crown := smoothstep(1055.0, 1128.0, h)
		# Turn the front edge in against the visor, then roll the hem out.
		p.x -= side * (20.0 - 12.0 * chin + 2.0 * tuck) * cheek * edge
		p.y -= 17.0 * (crown + chin) * edge
		p.z += 3.5 * _ridge(d - 5.0, 4.0) - 3.3 * _ridge(d - 16.0, 7.5)
		p.z -= (8.0 + 3.0 * cheek) * (1.0 - smoothstep(0.0, 13.0, d))
		p.z -= (17.0 + 9.0 * cheek - 10.0 * crown - 11.0 * tuck) * edge

		# The crest is pulled back. Fabric gathers diagonally below it and
		# pools over the collar, leaving the face opening and head weights alone.
		var flank := smoothstep(0.40, 1.08, absf(angle)) * (1.0 - smoothstep(2.3, 2.96, absf(angle)))
		var fall := p.z - 0.62 * (h - 1050.0) + 4.0 * side
		var tension := flank * _ridge(h - 1064.0, 55.0) * smoothstep(13.0, 42.0, d)
		var pleat := 5.2 * _ridge(fall - 37.0, 13.0) - 6.4 * _ridge(fall - 19.0, 9.0)
		pleat += 4.8 * _ridge(fall + 2.0, 12.0) - 3.7 * _ridge(fall + 20.0, 10.0)
		var roll := h - 1011.0 - 0.18 * absf(p.x) - 2.5 * side
		var fullness := 2.7 * _ridge(roll - 4.0, 14.0) - 3.5 * _ridge(roll + 9.0, 10.0)
		fullness *= smoothstep(8.0, 40.0, d)
		var back := smoothstep(1.65, 2.76, absf(angle))
		p.x += side * (tension * pleat + fullness * (1.0 - back))
		p.z -= back * (fullness + 3.0 * _ridge(h - 1030.0, 17.0))
		# Clear the brow and draw the cloth back at the temples.
		var temple := smoothstep(968.0, 1020.0, h) * (1.0 - smoothstep(1048.0, 1116.0, h))
		p.z -= 34.0 * temple * smoothstep(-15.0, 92.0, p.z)
		p.z += 11.0 * _ridge(h - 1013.0, 15.0) * _ridge(d - 24.0, 22.0)
		# Keep the rolled hem against the coif as the outer fabric falls away.
		var drape := _ridge(h - 1062.0, 49.0) * smoothstep(1014.0, 1044.0, h)
		var lip := _ridge(d - 20.0, 12.0) * drape
		var trough := _ridge(d - 38.0, 12.0) * drape
		p.x += side * (2.0 * lip - 1.5 * trough)
		p.z += 6.0 * lip - 3.5 * trough
		# Let the lower opening roll forward over the collar. The side panels
		# follow the hem less than the facing, preserving the width at the brow.
		var flare := hem_flare(h)
		var facing := 1.0 - smoothstep(6.0, 74.0, d)
		p.x += side * flare * (5.0 * (1.0 - back) + 9.5 * facing)
		var lap := 1.0 - smoothstep(994.0, 1063.0, h)
		p.x -= side * 9.0 * chin * edge
		p.y += 8.0 * chin * facing
		p.z += 36.0 * lap * facing
		# Turn the dark inside of the fold back behind the cheek guard.
		var lining := (1.0 - colors[i].g) * facing
		p.x -= side * (32.0 * flare + 12.0 * chin) * smoothstep(4.0, 17.0, d) * lining
		p.z -= 59.0 * lap * smoothstep(0.0, 13.0, d) * lining
		var peak := pow(maxf(0.0, (h - 1080.0) / 79.0), 2.15)
		p.y += 9.0 * smoothstep(1126.0, 1143.0, h) * smoothstep(-1.0, 36.0, p.z)
		# The assembly's crown is already pulled back behind the head.
		if not assembled:
			var crest := 5.0 * _ridge(p.x, 7.0) + 2.5 * _ridge(p.x, 2.6)
			p.y += crest * smoothstep(1135.0, 1148.0, h)
			p.z -= 72.0 * peak * (1.0 - smoothstep(12.0, 73.0, p.z))
		p.y += crown_lift(p)
		points[i] = p * 0.001
		sewing[i] = Vector2(d, tension * pleat + fullness + 3.0 * (lip - trough))

	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_TEX_UV2] = sewing


# The assembly has a raised double welt baked into the back of the hood.
# Relax along the cloth rows only, before rebuilding normals. Never cross
# the shell to the lining or smooth vertically through the gathered folds.
static func _relax_hood_back(data: Array) -> void:
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var faces: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var left := PackedInt32Array()
	left.resize(points.size())
	left.fill(-1)
	var right := left.duplicate()
	for k in faces.size():
		var i := faces[k]
		var p := points[i]
		if absf(p.x) >= 0.016 or p.z >= -0.045 or p.y >= 1.148:
			continue
		var j := faces[k - 2 if k % 3 == 2 else k + 1]
		var delta := points[j] - p
		if absf(delta.y) >= 0.52 * absf(delta.x) or normals[i].z * normals[j].z < 0.05:
			continue
		if delta.x < 0.0:
			left[i] = j
		else:
			right[i] = j
	var rows := PackedInt32Array()
	var weights := PackedFloat32Array()
	for i in points.size():
		if left[i] < 0 or right[i] < 0:
			continue
		var p := points[i]
		rows.append(i)
		weights.append(0.48 * (1.0 - smoothstep(0.007, 0.016, absf(p.x)))
				* (1.0 - smoothstep(1.122, 1.148, p.y)))
	var targets := PackedVector3Array()
	targets.resize(rows.size())
	for step in 24:
		for k in rows.size():
			var i := rows[k]
			targets[k] = points[i].lerp((points[left[i]] + points[right[i]]) * 0.5, weights[k])
		for k in rows.size():
			points[rows[k]] = targets[k]
	data[Mesh.ARRAY_VERTEX] = points


static func _fit_collar(data: Array, front_panel := false) -> void:
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var folds := PackedVector2Array()
	folds.resize(points.size())
	for i in points.size():
		var p := points[i] * 1000.0
		var front := smoothstep(24.0, 89.0, p.z)
		var neck := smoothstep(956.0, 987.0, p.y) * (1.0 - smoothstep(44.0, 87.0, absf(p.x)))
		neck *= smoothstep(0.0, 40.0, p.z)
		# Pinch the folds below the chin. The upper layer crosses the lower one at an angle.
		var row := p.y - 0.008 * p.x * p.x
		var middle := _ridge(row - 943.0, 15.0)
		var pinch := _ridge(p.x - 7.0 * middle, 10.0) * front
		var pull := smoothstep(904.0, 924.0, row) * (1.0 - smoothstep(966.0, 985.0, row))
		p.z -= neck * 12.0 + pinch * 4.5 * pull
		p.y += neck * (1.0 + 6.0 * smoothstep(5.0, 40.0, absf(p.x)))
		p.y += pull * (front * p.x * (0.18 * middle - 0.07) - 5.0 * pinch)
		# Gather the loose lower wrap up beneath the chin. Leave the attachment at
		# the shoulders fixed and offset the middle layer from the diagonal below.
		var wrap := smoothstep(-18.0, 65.0, p.z)
		var chest := 1.0 - smoothstep(34.0, 70.0, absf(p.x))
		var lower := maxf(0.0, 982.0 + 0.09 * p.x - p.y)
		var gather := _ridge(p.x + 5.0, 19.0) * smoothstep(0.0, 22.0, lower)
		var lap := 0.5 * maxf(0.0, 990.0 - 0.13 * p.x - p.y) + 0.09 * p.x * middle
		p.y += wrap * lerpf(0.42 * lower, lap - 3.0 * gather, chest)
		p.z -= wrap * (0.07 * lower + 2.0 * middle)
		if front_panel:
			# Let the bottom fold rest on the breastplate. Turn the cut ends
			# under the nape, keeping the upper roll outside the gorget.
			p.x *= 1.0 - 0.12 * (1.0 - smoothstep(12.0, 50.0, p.z))
			p.y -= wrap * 0.23 * lower
			var curl := 1.0 - smoothstep(902.0, 915.0, row)
			p.z += wrap * (7.0 - 0.14 * lower - 9.0 * curl)
		folds[i] = Vector2(row, wrap)
		points[i] = p * 0.001
		colors[i].g = (1.0 - neck * 0.7) * (1.0 - 0.46 * pinch * pull)
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_TEX_UV2] = folds


# The open mantle in the necklace assembly ends at the sides of the neck.
# Keep its nape and lining. Only the forward wrap needs the full fitting pattern.
static func front_wrap() -> Array:
	var fitting := preload("res://assets/models/hero1/cloth.glb").instantiate()
	var mantle := fitting.find_child("Mantle", true, false) as MeshInstance3D
	var data := mantle.mesh.surface_get_arrays(0)
	fitting.free()
	data[Mesh.ARRAY_BONES] = null
	data[Mesh.ARRAY_WEIGHTS] = null
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var front := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		if maxf(points[indices[i]].z, maxf(points[indices[i + 1]].z, points[indices[i + 2]].z)) > 0.012:
			front.append_array(indices.slice(i, i + 3))
	data[Mesh.ARRAY_INDEX] = front
	_fit_collar(data, true)
	return _wool_mesh(data).surface_get_arrays(0)


static func fit_wool(data: Array, hood: bool, assembled := false) -> ArrayMesh:
	if hood:
		_fit_hood(data, assembled)
		if assembled:
			_relax_hood_back(data)
	else:
		_fit_collar(data)
	return _wool_mesh(data)


static func _wool_mesh(data: Array) -> ArrayMesh:
	var shaped := ArrayMesh.new()
	shaped.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	var surface := SurfaceTool.new()
	surface.create_from(shaped, 0)
	surface.generate_normals()
	surface.generate_tangents()
	return surface.commit()


static func linen_material(hood: bool, upper := true) -> ShaderMaterial:
	var fabric := ShaderMaterial.new()
	fabric.shader = preload("res://scripts/hero1/hero1_wool.gdshader")
	fabric.set_shader_parameter("upper", upper)
	fabric.set_shader_parameter("hood", hood)
	fabric.set_shader_parameter("linen", preload("res://assets/textures/hero1/linen_data.png"))
	return fabric


static func dress(mesh: MeshInstance3D) -> ShaderMaterial:
	var fabric: ShaderMaterial
	if mesh.name == &"Cape":
		var cape_material := mesh.get_active_material(0) as StandardMaterial3D
		fabric = ShaderMaterial.new()
		fabric.shader = preload("res://scripts/hero1/hero1_cape.gdshader")
		fabric.set_shader_parameter("albedo", cape_material.albedo_texture)
		fabric.set_shader_parameter("roughness", cape_material.roughness)
	else:
		var hood := mesh.name == &"Hood"
		mesh.mesh = fit_wool(mesh.mesh.surface_get_arrays(0), hood)
		fabric = linen_material(hood)
	mesh.material_override = fabric
	return fabric


func fit(model: Node3D) -> void:
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	nape = SpringBoneSimulator3D.new()
	skeleton.add_child(nape)
	nape.setting_count = 1
	nape.set_root_bone_name(0, "Nape0")
	nape.set_end_bone_name(0, "Nape2")
	nape.set_center_from(0, SpringBoneSimulator3D.CENTER_FROM_BONE)
	nape.set_center_bone_name(0, "Neck")
	nape.set_stiffness(0, 5.5)
	nape.set_drag(0, 0.53)
	nape.reset()
	start_cape()
	for part in ["Cape", "Mantle", "Hood"]:
		var mesh := model.find_child(part, true, false) as MeshInstance3D
		bind_motion(mesh, dress(mesh))


func start_cape() -> void:
	cape = GPUClothSolver.new()
	cape.log_setup = OS.is_stdout_verbose()
	_last_position = global_position
	cape.substeps = 3
	cape.solver_iterations = 6
	cape.stiffness = 1.0
	cape.bend_stiffness = 0.75
	cape.damping = 0.971
	cape.inertia_scale = Vector3.ZERO
	cape.rotational_inertia_scale = 0.028
	cape.max_travel_distance = 0.55
	cape.wind_turbulence = 0.0
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_normal(Vector3.FORWARD)
	surface.set_tangent(Plane(Vector3.RIGHT, 1.0))
	for row in ROWS:
		var t := float(row) / (ROWS - 1)
		for col in COLUMNS:
			var u := 2.0 * col / (COLUMNS - 1) - 1.0
			var p := Vector3(u * (0.14 + 0.17 * t), TOP - DROP * t,
					-0.126 - 0.13 * t * t + (0.012 + 0.105 * t * t) * u * u)
			var i := rest.size()
			rest.append(p)
			surface.set_color(Color(smoothstep(0.0, 0.16, t), 0, 0))
			surface.set_uv(Vector2(u * 0.5 + 0.5, t))
			surface.add_vertex(p)
			if row == 0:
				var pin := Marker3D.new()
				pin.position = p
				cape.add_child(pin)
				cape.pin_targets.append(cape.get_path_to(pin))
			elif col > 0:
				for index in [i - COLUMNS - 1, i - COLUMNS, i, i - COLUMNS - 1, i, i - 1]:
					surface.add_index(index)
	var proxy := MeshInstance3D.new()
	proxy.mesh = surface.commit()
	proxy.hide()
	cape.add_child(proxy)
	cape.target_mesh = cape.get_path_to(proxy)
	for guard in GUARDS:
		var capsule := GPUClothCollider.new()
		capsule.position = guard[0]
		capsule.radius = guard[1] + 0.016
		capsule.height = guard[2] + 0.032
		cape.add_child(capsule)
		cape.collider_targets.append(cape.get_path_to(capsule))
	add_child(cape)
	var image := Image.create_from_data(COLUMNS, ROWS, false, Image.FORMAT_RGBF, rest.to_byte_array())
	_rest_pose = ImageTexture.create_from_image(image)
	_positions = proxy.get_active_material(0).get_shader_parameter("positions_tex")


func bind_motion(mesh: MeshInstance3D, fabric: ShaderMaterial) -> void:
	fabric.set_shader_parameter("simulate", true)
	fabric.set_shader_parameter("grid", Vector2i(COLUMNS, ROWS))
	fabric.set_shader_parameter("top", TOP)
	fabric.set_shader_parameter("drop", DROP)
	fabric.set_shader_parameter("positions", _positions)
	fabric.set_shader_parameter("rest_pose", _rest_pose)
	mesh.extra_cull_margin = cape.max_travel_distance


func wind(world_force: Vector3) -> void:
	_wind = world_force


func _process(delta: float) -> void:
	if not cape or delta <= 0.0:
		return
	var velocity := (global_position - _last_position) / delta
	var acceleration := (velocity - _velocity) / delta
	_last_position = global_position
	_velocity = velocity
	cape.wind = _wind * 1.6 - velocity * (1.8 + velocity.length()) - acceleration.limit_length(65.0)
	if nape:
		nape.external_force = (cape.wind * 0.008).limit_length(0.09)
