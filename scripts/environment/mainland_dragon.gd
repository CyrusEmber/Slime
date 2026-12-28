extends Node3D

const Clip := preload("res://scripts/environment/dragon_clip.gd")
const Inland := preload("res://scripts/pcg/mainland/hinterland.gd")
const BODY := preload("res://assets/models/dragon_body.res")
const WAKE := preload("res://assets/models/dragon_wake.res")
const SLEEP := preload("res://assets/models/dragon_sleep.res")
const SCALE_SHADER := preload("res://assets/shaders/dragon.gdshader")
const WAKE_SHADER := preload("res://assets/shaders/dragon_wake.gdshader")
const TRAIL_SHADER := preload("res://assets/shaders/dragon_trail.gdshader")
const TRAIL_SEGMENTS := 64
const Schedule := preload("res://scripts/activity/schedule.gd")
# Enclose even the rotated 360 m trail box.
const VIEW_MARGIN := 312.0
const SPEED := 36.0
const REST := 45.0
const LANDING := 135.0
const LOOP := 6.0

var route := Curve3D.new()
var body: MeshInstance3D
var wake: MeshInstance3D
var trails: MeshInstance3D
var sleeper: MeshInstance3D
var roost: Vector3
var visual_level := Schedule.Level.FULL
var resting := false
var alert := 0.0
var _time := 0.0
var _offset := 0.0
var _course: Node
var _visitor := false


func setup(world: RefCounted, course: Node) -> void:
	name = "Dragon"
	_course = course
	var inland: Inland = world.mainland.hinterland
	var origin: Vector3 = world.mainland.cave.frame.origin
	roost = _ridge(inland)
	_build_roost()
	build_route(origin, inland.center)
	body = _model(BODY, "Flight")
	sleeper = _model(SLEEP, "Rest")
	wake = _model(WAKE, "Wake")
	trails = _wing_trails()
	seek_flight(0.0)


func _ridge(inland: Inland) -> Vector3:
	# Search outside the capital's graded plateau. Prefer a broad, high summit.
	var best := -INF
	var site := Vector3.ZERO
	for x in range(-608, 609, 32):
		for z in range(832, 1633, 32):
			var p := Vector2(inland.center.x + x, z)
			if p.distance_to(Vector2(inland.center.x, inland.center.z)) < 800.0:
				continue
			var height := inland.height(p)
			var low := height
			var high := height
			for i in 12:
				var h := inland.height(p + Vector2.from_angle(i * TAU / 12.0) * 20.0)
				low = minf(low, h)
				high = maxf(high, h)
			var score := low - (high - low) * 1.4
			if score > best:
				best = score
				site = Vector3(p.x, high + 4.0, p.y)
	return site


func _build_roost() -> void:
	var nest := StaticBody3D.new()
	nest.name = "Ridge"
	nest.collision_layer = PhysicsLayers.SOLID_WORLD
	add_child(nest)
	nest.position = roost - Vector3.UP * 3.8
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("514944")
	var base := CylinderMesh.new()
	base.top_radius = 20
	base.bottom_radius = 24
	base.height = 8
	base.radial_segments = 20
	base.material = stone
	var bed := MeshInstance3D.new()
	bed.mesh = base
	bed.position.y = -4
	nest.add_child(bed)
	var shape := CollisionShape3D.new()
	shape.shape = base.create_convex_shape()
	shape.position = bed.position
	nest.add_child(shape)
	var rock := SphereMesh.new()
	rock.radial_segments = 7
	rock.rings = 3
	rock.material = stone
	var rocks := MultiMeshInstance3D.new()
	rocks.multimesh = MultiMesh.new()
	rocks.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	rocks.multimesh.mesh = rock
	var rim: Array[Transform3D] = []
	for i in 23:
		var angle := i * TAU / 23.0
		if absf(sin(angle)) < 0.28:
			continue
		var point := Vector3(sin(angle), 0, cos(angle)) * 19.5
		var height := 2.0 + sin(i * 15.1)
		var basis_at := Basis(Vector3.UP, angle) * Basis.from_scale(Vector3(7, height, 5))
		rim.append(Transform3D(basis_at, point))
		var proxy := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(5, height * 1.6, 4)
		proxy.shape = box
		proxy.position = point
		proxy.rotation.y = angle
		nest.add_child(proxy)
	rocks.multimesh.instance_count = rim.size()
	for i in rim.size():
		rocks.multimesh.set_instance_transform(i, rim[i])
	nest.add_child(rocks)


func build_route(origin: Vector3, center: Vector3) -> void:
	route.clear_points()
	route.bake_interval = 3.0
	var ridge := roost + Vector3.UP * 105
	var valley := origin + Vector3.UP * 83
	var points := [roost, ridge + Vector3.FORWARD * 210,
		valley + Vector3.BACK * 340, valley + Vector3.BACK * 108, valley,
		valley + Vector3.FORWARD * 170, Vector3(150, 135, -200),
		Vector3(center.x + 840, 170, center.z - 520),
		Vector3(center.x + 760, 185, center.z + 650),
		Vector3(center.x - 740, 165, center.z + 730),
		Vector3(center.x - 890, 175, center.z - 310),
		ridge + Vector3.BACK * 240, roost]
	for i in points.size():
		var p: Vector3 = points[i]
		var tangent := Vector3.FORWARD * 55
		if i > 0 and i < points.size() - 1:
			var prev: Vector3 = points[i - 1]
			var next: Vector3 = points[i + 1]
			tangent = prev.direction_to(next) * minf(p.distance_to(prev), p.distance_to(next)) * 0.32
		route.add_point(p, -tangent, tangent)
	_offset = route.get_closest_offset(valley + Vector3.BACK * 108)


func _model(clip: Clip, label: String) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = clip.mesh
	var mat := ShaderMaterial.new()
	mat.shader = WAKE_SHADER if clip == WAKE else SCALE_SHADER
	mat.set_shader_parameter("poses", clip.poses)
	if clip == WAKE:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.045
		noise.fractal_octaves = 4
		var map := NoiseTexture2D.new()
		map.width = 256
		map.height = 256
		map.seamless = true
		map.noise = noise
		mat.set_shader_parameter("noise_map", map)
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.material_override = mat
	view.custom_aabb = AABB(Vector3(-61, -45, -108), Vector3(122, 120, 133))
	add_child(view)
	return view


func _wing_trails() -> MeshInstance3D:
	# UV.x runs from tip to tail. UV.y spans the width, with one strip per wing.
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for side in 2:
		for i in TRAIL_SEGMENTS + 1:
			var k := vertices.size()
			for edge in 2:
				vertices.append(Vector3(side, edge, i))
				uv.append(Vector2(float(i) / TRAIL_SEGMENTS, edge))
			if i:
				indices.append_array(PackedInt32Array([k - 2, k - 1, k, k, k - 1, k + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var strips := ArrayMesh.new()
	strips.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# Sample the same arc-length route once, including turns. No frame history
	# to reset when seeking a shot, taking off or returning from distant LOD.
	var path := PackedVector3Array()
	var length := route.get_baked_length()
	for i in 4096:
		path.append(to_global(route.sample_baked(length * i / 4095.0)))
	var image := Image.create_from_data(path.size(), 1, false, Image.FORMAT_RGBF, path.to_byte_array())
	var mat := ShaderMaterial.new()
	mat.shader = TRAIL_SHADER
	mat.set_shader_parameter("path_map", ImageTexture.create_from_image(image))
	mat.set_shader_parameter("poses", WAKE.poses)
	mat.set_shader_parameter("noise_map", wake.material_override.get_shader_parameter("noise_map"))
	mat.set_shader_parameter("route_data", Vector3(length, SPEED * LOOP, LANDING))
	var view := MeshInstance3D.new()
	view.name = "WingTrails"
	view.mesh = strips
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.custom_aabb = AABB(Vector3(-180, -180, -180), Vector3.ONE * 360)
	add_child(view)
	return view


func seek_flight(seconds: float) -> void:
	_flight(seconds, true)


func _flight(seconds: float, force_pose: bool) -> void:
	_time = seconds
	var distance := minf(route.get_baked_length(), _offset + seconds * SPEED)
	var remaining := route.get_baked_length() - distance
	var at := route.sample_baked(distance)
	body.position = at
	var camera := get_viewport().get_camera_3d()
	var horizon := camera.far if camera else 4000.0
	var offset := body.global_position - camera.global_position if camera else Vector3.ZERO
	var range_m := offset.length()
	var depth := -offset.dot(camera.global_basis.z) if camera else 0.0
	var outside := depth < -VIEW_MARGIN or depth > horizon + VIEW_MARGIN
	var base := Schedule.Level.MEDIUM if range_m < 560.0 else Schedule.Level.FAR
	if range_m <= LANDING:
		base = Schedule.Level.FULL
	visual_level = Schedule.resolve(base, outside and not force_pose, false)
	if visual_level == Schedule.Level.BACKGROUND:
		body.visible = false
		wake.visible = false
		trails.visible = false
		return
	var ahead := route.sample_baked(minf(distance + 2, route.get_baked_length()))
	var direction := ahead - route.sample_baked(maxf(0, distance - 2))
	body.basis = Basis.looking_at(direction, Vector3.UP, true)
	var phase := fposmod(seconds / LOOP, 1.0)
	var spread := smoothstep(0.0, LANDING, minf(distance, remaining))
	body.set_instance_shader_parameter("phase", phase)
	body.set_instance_shader_parameter("fold", 1.0 - spread)
	sleeper.visible = false
	body.visible = true
	var lift := smoothstep(0.9, 1.0, spread)
	wake.visible = lift > 0.0 and visual_level < Schedule.Level.FAR
	if wake.visible:
		wake.transform = body.transform
		wake.set_instance_shader_parameter("phase", phase)
		var intensity := (1.0 - smoothstep(350.0, 560.0, range_m)) * lift
		wake.set_instance_shader_parameter("strength", intensity)
	trails.visible = lift > 0.0 and range_m < horizon
	if trails.visible:
		trails.transform = body.transform
		var fade := 1.0 - smoothstep(horizon * 0.86, horizon, range_m)
		trails.set_instance_shader_parameter("flight", Vector3(distance, phase, lift * fade))


func _process(delta: float) -> void:
	if resting:
		var player_pos: Vector3 = _course.player.body_center() if is_instance_valid(_course.player) else Vector3.INF
		rest_step(delta, player_pos)
		return
	_flight(_time + delta, false)
	if _offset + _time * SPEED >= route.get_baked_length():
		resting = true
		_time = 0.0
		sleeper.position = roost
		sleeper.rotation.y = PI
		sleeper.visible = true
		body.visible = false
		wake.visible = false
		trails.visible = false


func rest_step(delta: float, player_pos: Vector3) -> void:
	_visitor = player_pos.distance_to(roost) < (46.0 if _visitor else 36.0)
	alert = move_toward(alert, float(_visitor), delta * 1.5)
	_time += delta
	sleeper.set_instance_shader_parameter("alert", alert)
	sleeper.set_instance_shader_parameter("phase", fposmod(_time / LOOP, 1.0))
	if _time >= REST and alert == 0.0:
		resting = false
		_offset = 0.0
		seek_flight(0.0)
