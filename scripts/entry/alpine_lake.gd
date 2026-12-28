@tool
extends Node3D

# One seeded layout keeps the shoreline, vegetation and collision consistent.
const SHORE_CELLS := 112
const SHORE_SIZE := 68.0
const WATER_Y := -0.27
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var matte := StandardMaterial3D.new()
var two_sided := StandardMaterial3D.new()
var obstacles: StaticBody3D

func _ready() -> void:
	rng.seed = 8317
	noise.seed = 1568
	noise.frequency = 1.0
	matte.vertex_color_use_as_albedo = true
	matte.roughness = 0.83
	two_sided = matte.duplicate()
	two_sided.cull_mode = BaseMaterial3D.CULL_DISABLED
	obstacles = StaticBody3D.new()
	obstacles.collision_layer = PhysicsLayers.SOLID_WORLD
	add_child(obstacles)
	_make_shore()
	_make_mountains()
	_plant_forest()
	_plant_alders()
	_scatter_rocks()
	_plant_meadow()
	set_physics_process(not Engine.is_editor_hint())

func _physics_process(_delta: float) -> void:
	$LocalReflection.global_position = $Slime.body_center()

func _shore_distance(x: float, z: float) -> float:
	return Vector2((x + 0.6) / 11.8, (z + 8.3) / 6.6).length() - 1.0 + 0.068 * sin(x * 0.53 + z * 0.21)

func _height(x: float, z: float) -> float:
	var shore := _shore_distance(x, z)
	var rolling := noise.get_noise_2d(x * 0.076, z * 0.076)
	var inland := smoothstep(0.3, 1.8, shore)
	var bank := WATER_Y + clampf(shore * 1.64, -1.1, 0.8) + rolling * (0.16 + inland * 3.1)
	return lerpf(0.10, bank, smoothstep(1.15, 2.65, Vector2(x, z).length()))

func _surface(material: Material) -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(material)
	return st

func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

func _mesh(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	st.index()
	return st.commit()

func _display(label: String, mesh: Mesh) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = mesh
	add_child(item)
	return item

func _make_shore() -> void:
	var st := _surface(matte)
	for iz in range(SHORE_CELLS + 1):
		for ix in range(SHORE_CELLS + 1):
			var x := SHORE_SIZE * (float(ix) / SHORE_CELLS - 0.5)
			var z := SHORE_SIZE * (float(iz) / SHORE_CELLS - 0.5)
			var shore := _shore_distance(x, z)
			var mottling := noise.get_noise_2d(x * 0.46, z * 0.46)
			var grass := Color("#728149").lerp(Color("#b1b269"), clampf(0.5 + mottling, 0, 1))
			var stone := Color("#586369").lerp(Color("#bdac8b"), clampf(0.52 + mottling * 1.7, 0, 1))
			var meadow := smoothstep(0.20, 0.68, shore + mottling * 0.48)
			meadow *= smoothstep(0.85, 2.2, Vector2(x, z * 1.25).length() + mottling * 0.4)
			st.set_color(stone.lerp(grass, meadow).srgb_to_linear())
			st.add_vertex(Vector3(x, _height(x, z), z))
	for iz in SHORE_CELLS:
		for ix in SHORE_CELLS:
			var a := iz * (SHORE_CELLS + 1) + ix
			var c := a + SHORE_CELLS + 1
			for index in [a, a + 1, c, a + 1, c + 1, c]:
				st.add_index(index)
	st.generate_normals()
	var land := _display("Shore", st.commit())
	var ground_material := ShaderMaterial.new()
	ground_material.shader = preload("res://assets/shaders/alpine_ground.gdshader")
	land.material_override = ground_material
	land.create_trimesh_collision()
	land.get_child(-1).collision_layer = PhysicsLayers.SOLID_WORLD
	# The mountains hide the edge of the playable terrain.
	for i in 4:
		var rotation_y := PI * 0.5 * i
		var wall := BoxShape3D.new()
		wall.size = Vector3(SHORE_SIZE, 24, 0.6)
		var pose := Transform3D(Basis(Vector3.UP, rotation_y), Vector3.ZERO)
		pose.origin = pose.basis * Vector3(0, 8, SHORE_SIZE * 0.5 - 0.4)
		_collider(wall, pose)

func _make_mountains() -> void:
	var st := _surface(matte)
	const SEGMENTS := 180
	const ROWS := 24
	for ring in 2:
		for j in range(ROWS + 1):
			var t := float(j) / ROWS
			for i in range(SEGMENTS + 1):
				var angle := TAU * i / SEGMENTS
				var dir := Vector2(sin(angle), cos(angle))
				var ridge := noise.get_noise_2d(dir.x * 4.8 + 9 * ring, dir.y * 4.8)
				var peak := 7.0 + 5.6 * ring + ridge * 9.8 + 1.1 * sin(angle * 17.0)
				var radius := 22.0 + ring * 21.0 + t * 23.0
				var p := dir * radius
				var crag := noise.get_noise_2d(p.x * 0.22, p.y * 0.22)
				var h := -2.5 + t * peak + (1.9 * crag + sin(angle * 39.0 + 1.4 * t)) * t
				var stone := Color("#536a70").lerp(Color("#8c9892"), clampf(0.45 + crag, 0, 1))
				var col := Color("#355744").lerp(stone, smoothstep(1.5, 6.0, h))
				var snow := smoothstep(7.7 + ring * 2.4, 9.4 + ring * 2.4, h + 3.5 * crag)
				st.set_color(col.lerp(Color("#e3e9e1"), snow).srgb_to_linear())
				st.add_vertex(Vector3(p.x, h, p.y))
		var first := ring * (ROWS + 1) * (SEGMENTS + 1)
		for j in ROWS:
			for i in SEGMENTS:
				var a := first + j * (SEGMENTS + 1) + i
				var c := a + SEGMENTS + 1
				for index in [a, a + 1, c, a + 1, c + 1, c]:
					st.add_index(index)
	st.generate_normals()
	_display("MountainRidges", st.commit())

func _instances(label: String, mesh: Mesh, poses: Array[Transform3D], detail := false) -> void:
	if poses.is_empty():
		return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = poses.size()
	for i in poses.size():
		batch.set_instance_transform(i, poses[i])
	var item := MultiMeshInstance3D.new()
	item.name = label
	item.multimesh = batch
	if detail:
		item.layers = 4
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)

func _pose(x: float, z: float, scale_by: Vector3) -> Transform3D:
	var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled_local(scale_by)
	return Transform3D(basis, Vector3(x, _height(x, z), z))

func _collider(shape: Shape3D, pose: Transform3D) -> void:
	var part := CollisionShape3D.new()
	part.shape = shape
	part.transform = pose
	obstacles.add_child(part)

func _spruce() -> ArrayMesh:
	var st := _surface(two_sided)
	var bark := Color("#615145").srgb_to_linear()
	for i in 7:
		var a := Vector3(cos(TAU * i / 7), 0, sin(TAU * i / 7)) * 0.043
		var b := a.rotated(Vector3.UP, -TAU / 7)
		_tri(st, a, b, a * 0.4 + Vector3.UP * 0.87, bark)
		_tri(st, b, b * 0.4 + Vector3.UP * 0.87, a * 0.4 + Vector3.UP * 0.87, bark)
	for tier in 9:
		var t := tier / 9.0
		var y := 0.16 + t * 0.81
		var reach := 0.235 * pow(1.0 - t, 0.82)
		# A continuous inner crown makes the individual boughs read as one tree.
		var crown := Color("#1f5145").lerp(Color("#557b54"), t * 0.60).srgb_to_linear()
		for i in 10:
			var a := TAU * i / 10.0 + tier * 1.3
			var b := a + TAU / 10.0
			var top := Vector3.UP * minf(1.04, y + 0.24 - t * 0.07)
			var p := Vector3(cos(a) * reach * 0.83, y - reach * 0.04, sin(a) * reach * 0.83)
			var q := Vector3(cos(b) * reach * 0.83, y, sin(b) * reach * 0.83)
			_tri(st, p, q, top, crown)
		for branch in 10:
			var angle := TAU * branch / 10.0 + tier * 2.12 + rng.randf_range(-0.09, 0.09)
			var dir := Vector3(cos(angle), 0, sin(angle))
			var side := Vector3(-dir.z, 0, dir.x) * reach * 0.36
			var root := Vector3.UP * (y + (1.0 - t) * 0.14)
			var end := dir * reach * rng.randf_range(0.80, 1.12) + Vector3.UP * (y - reach * 0.17)
			var elbow := dir * reach * 0.53 + Vector3.UP * (y + reach * 0.10)
			var col := Color("#164a40").lerp(Color("#62906a"), t * 0.42 + rng.randf_range(0, 0.38)).srgb_to_linear()
			_tri(st, root, elbow - side, end, col.darkened(0.14))
			_tri(st, root, end, elbow + side, col)
	_tri(st, Vector3(-0.025, 0.88, 0), Vector3.UP * 1.04, Vector3(0.025, 0.88, 0), Color("#486e53").srgb_to_linear())
	return _mesh(st)

func _plant_forest() -> void:
	var tree := _spruce()
	var poses: Array[Transform3D] = []
	for i in 720:
		var x := rng.randf_range(-33, 33)
		var z := rng.randf_range(-33, 33)
		var distance_to_spawn := Vector2(x, z).length()
		if _shore_distance(x, z) < 0.15 or distance_to_spawn < 4.4 or (absf(x) < 5.8 and z > 0 and z < 9):
			continue
		# Leave a break in the far treeline where the mountain pass meets the lake.
		var clearing := exp(-pow((x - 1.8) / 5.5, 2)) * smoothstep(10, 18, -z)
		var h := rng.randf_range(2.0, 5.8) * (1.0 - 0.75 * clearing)
		var placement := _pose(x, z, Vector3(h, h, h))
		poses.append(placement)
		var trunk := CylinderShape3D.new()
		trunk.radius = h * 0.039
		trunk.height = h * 0.87
		_collider(trunk, Transform3D(Basis.IDENTITY, placement.origin + Vector3.UP * trunk.height / 2.0))
	_instances("Spruces", tree, poses)

func _limb(st: SurfaceTool, a: Vector3, b: Vector3, width: float) -> void:
	var axis := (b - a).normalized()
	var across := axis.cross(Vector3.FORWARD).normalized()
	var bark := Color("#5d5948").srgb_to_linear()
	for i in 6:
		var u := across.rotated(axis, TAU * i / 6) * width
		var v := across.rotated(axis, TAU * (i + 1) / 6) * width
		_tri(st, a + u, a + v, b + v * 0.55, bark)
		_tri(st, a + u, b + v * 0.55, b + u * 0.55, bark)

func _plant_alders() -> void:
	var st := _surface(two_sided)
	var fork := Vector3(0.04, 0.53, 0)
	_limb(st, Vector3.ZERO, fork, 0.043)
	for i in 15:
		var angle := i * 2.4
		var dir := Vector3(cos(angle), 0, sin(angle))
		var top := fork + dir * rng.randf_range(0.19, 0.46) + Vector3.UP * rng.randf_range(0.08, 0.51)
		_limb(st, fork - Vector3.UP * rng.randf_range(0.01, 0.16), top, 0.013)
		for leaf in 72:
			var offset := Vector3(rng.randfn(0, 0.10), rng.randfn(0, 0.067), rng.randfn(0, 0.10))
			var center := top + offset
			var tip := dir.rotated(Vector3.UP, rng.randf_range(-1.8, 1.8)) * rng.randf_range(0.025, 0.057)
			tip.y = rng.randf_range(-0.024, 0.012)
			var wing := Vector3(-tip.z, 0.012, tip.x) * 0.51
			var lit := clampf(0.45 + offset.y * 2.4 + rng.randf_range(-0.28, 0.28), 0, 1)
			var color := Color("#325b31").lerp(Color("#9fae52"), lit).srgb_to_linear()
			_tri(st, center - tip, center + wing, center + tip, color)
			_tri(st, center - tip, center + tip, center - wing, color.darkened(0.08))
	var poses: Array[Transform3D] = []
	for bank in [Vector2(-3.2, -0.6), Vector2(3.6, 1.8), Vector2(-3.4, 2.8),
			Vector2(6.3, -0.6), Vector2(-10.8, -5), Vector2(12.4, -8),
			Vector2(-6.5, -16), Vector2(5.5, -16.5), Vector2(1.8, -18)]:
		var h := rng.randf_range(2.9, 4.5)
		var pose := _pose(bank.x, bank.y, Vector3.ONE * h)
		poses.append(pose)
		var trunk := CylinderShape3D.new()
		trunk.radius = 0.04 * h
		trunk.height = 0.53 * h
		_collider(trunk, Transform3D(Basis.IDENTITY, pose.origin + Vector3.UP * trunk.height * 0.5))
	_instances("Alders", _mesh(st), poses)

func _boulder() -> ArrayMesh:
	var st := _surface(two_sided)
	var rings: Array[PackedVector3Array] = []
	for j in 3:
		var row := PackedVector3Array()
		for i in 9:
			var ang := TAU * i / 9.0 + j * 0.10
			var r := [0.82, 1.0, 0.65][j] as float
			r *= rng.randf_range(0.87, 1.10)
			row.append(Vector3(cos(ang) * r, [-0.34, 0.22, 0.65][j] + rng.randf_range(-0.12, 0.11), sin(ang) * r))
		rings.append(row)
	var slate := Color("#7b837f")
	for i in 9:
		var k := (i + 1) % 9
		for j in 2:
			var color := slate.darkened(rng.randf_range(0.0, 0.24)).srgb_to_linear()
			_tri(st, rings[j][i], rings[j][k], rings[j+1][i], color)
			_tri(st, rings[j][k], rings[j+1][k], rings[j+1][i], color)
		_tri(st, rings[2][i], rings[2][k], Vector3(0.06, 0.78, 0.01), slate.lerp(Color("#acaa8a"), rng.randf()).srgb_to_linear())
	return _mesh(st)

func _scatter_rocks() -> void:
	for variant in 3:
		var rock := _boulder()
		var poses: Array[Transform3D] = []
		for i in 180:
			var x := rng.randf_range(-16, 16)
			var z := rng.randf_range(-21, 10)
			if absf(_shore_distance(x, z)) > 0.68 or Vector2(x, z).length() < 0.95:
				continue
			var r := 0.06 + pow(rng.randf(), 3.2) * 0.95
			var pose := _pose(x, z, Vector3(r, r * rng.randf_range(0.48, 0.96), r * rng.randf_range(0.65, 1.35)))
			# Keep the resting shelf and its initial camera sightline clear of large rocks.
			if Vector2(x, z - clampf(z, 0.0, 2.8)).length() < 0.83 + r * 1.45:
				continue
			poses.append(pose)
			if r > 0.22:
				var hull := ConvexPolygonShape3D.new()
				var points := PackedVector3Array()
				for vertex in rock.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					points.append(pose.basis * vertex)
				hull.points = points
				_collider(hull, Transform3D(Basis.IDENTITY, pose.origin))
		_instances("ShoreStones%d" % variant, rock, poses)

func _tuft(flowers: bool, petal: Color) -> ArrayMesh:
	var st := _surface(two_sided)
	for i in (9 if flowers else 14):
		var angle := rng.randf() * TAU
		var dir := Vector3(cos(angle), 0, sin(angle))
		var side := Vector3(-dir.z, 0, dir.x) * (0.005 if flowers else 0.015)
		var foot := dir * rng.randf_range(0.02, 0.13)
		var tip := foot + dir * 0.045 + Vector3.UP * rng.randf_range(0.11, 0.29)
		var green := Color("#44733e").lerp(Color("#a6b959"), rng.randf()).srgb_to_linear()
		_tri(st, foot - side, foot + side, tip, green)
		if flowers:
			for k in 5:
				var radial := Vector3(cos(TAU*k/5), 0.25, sin(TAU*k/5)) * 0.026
				var wing := Vector3(-radial.z, 0, radial.x) * 0.55
				_tri(st, tip, tip + radial + wing, tip + radial - wing, petal.srgb_to_linear())
			_tri(st, tip + Vector3(-0.009, 0.008, 0), tip + Vector3(0.007, 0.008, 0.009), tip + Vector3(0.007, 0.008, -0.009), Color("#efb84c").srgb_to_linear())
	return _mesh(st)

func _plant_meadow() -> void:
	for kind in 4:
		var poses: Array[Transform3D] = []
		var tufts := 5500 if kind == 0 else 500
		for i in tufts:
			var x := rng.randf_range(-14, 14)
			var z := rng.randf_range(-20, 13)
			var shore := _shore_distance(x, z)
			if shore < 0.12 or Vector2(x, z).length() < 1.0 or (absf(x) < 1.2 and z > 0 and z < 2.9):
				continue
			var patch := noise.get_noise_2d(x * 0.65 + kind * 15, z * 0.65)
			if kind > 0 and patch < 0.04:
				continue
			var size := rng.randf_range(0.55, 1.22)
			poses.append(_pose(x, z, Vector3.ONE * size))
		var petal: Color = [Color.WHITE, Color("#ffedcd"), Color("#f6bf48"), Color("#b99acb")][kind]
		_instances("Meadow%d" % kind, _tuft(kind > 0, petal), poses, true)
