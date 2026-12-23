extends "res://tests/test_phase_one_water.gd"
## Isolate a vertical muscle contraction from walking, jumps and landing damping.
## Run with --fixed-fps 60. Optional user arguments: control, then a frame directory.

const EDGE := 0.44
const RISE := 0.18
const STRENGTH := 450.0


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var active := not args.has("control")
	var output := args[1] if args.size() > 1 else ""
	var floor_body := _add_floor(Vector3(0, -0.5, 0), Vector3(8, 1, 3))
	var step := _add_floor(Vector3(EDGE + 1, RISE / 2, 0), Vector3(2, RISE, 3))
	var form := WaterForm.new()
	form.setup(Profiles.load_form("water"), Vector3(0, 0.55, 0), Vector3.ZERO, 1.0, {})
	var cage := form.get_node("Slime") as SoftBody3D
	var pairs := _vertical_pairs(cage.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
	print("muscle_pairs=", pairs.size())
	root.add_child(form)
	if output:
		_setup_view(floor_body, step)
	await _ticks(100)
	cage.set_physics_process(false)
	var rest: PackedVector3Array = cage._points.duplicate()
	var center: Vector3 = cage._center
	var front := PackedInt32Array()
	var rear := PackedInt32Array()
	for i in rest.size():
		var offset := rest[i] - center
		if offset.x > 0.18 and offset.y < -0.27:
			front.append(i)
		if offset.x < -0.05 and offset.y < -0.27:
			rear.append(i)

	var rear_gap := 0.0
	var lift := 0.0
	var contact_frames := 0
	var max_overlap := 0.0
	var max_rise := 0.0
	for tick in 240:
		var effort := smoothstep(24, 72, tick) * (1.0 - smoothstep(156, 204, tick))
		var shear := 0.4 * smoothstep(90, 132, tick) * (1.0 - smoothstep(156, 204, tick))
		cage.set_drive(Vector3.FORWARD, 1.0, 1.0, shear)
		if active and effort > 0.0:
			_contract(cage, pairs, effort)
		await physics_frame
		cage._sample_points()
		var points: PackedVector3Array = cage._points
		var lowest := INF
		for i in rear:
			if points[i].x < cage._center.x:
				lowest = minf(lowest, points[i].y)
		rear_gap = maxf(rear_gap, lowest - cage.SKIN)
		max_rise = maxf(max_rise, cage._center.y - center.y)
		if tick == 89:
			for i in front:
				lift += points[i].y - rest[i].y
			lift /= front.size()
			print("lift_m=%.5f center_dy_m=%.5f" % [lift, cage._center.y - center.y])
		var overlap := 0.0
		for point in points:
			if absf(point.y - RISE - cage.SKIN) <= 0.001:
				overlap = maxf(overlap, point.x - EDGE)
		if overlap > 0.0:
			contact_frames += 1
		max_overlap = maxf(max_overlap, overlap)
		if tick in [155, 239]:
			print("tick=%d center=%s overlap_m=%.5f" % [tick, cage._center, overlap])
		if output and tick % 2 == 1:
			_capture(output.path_join("%04d.jpg" % (tick / 2)))
	if output:
		await RenderingServer.frame_post_draw
	var metrics: Dictionary = cage.get_metrics()
	print("rear_gap_m=%.6f max_rise_m=%.5f reach_m=%.5f contact_frames=%d min_volume=%.4f" % [
			rear_gap, max_rise, max_overlap, contact_frames, metrics.min_volume])
	_check(rear_gap < 0.001, "rear_support")
	_check(metrics.min_volume > 0.0 and metrics.min_total_volume > 0.85, "lift_volume")
	if active:
		_check(lift > 0.03 and max_rise < lift, "local_lift")
		_check(contact_frames > 0, "front_reaches_tread")
	quit(1 if _failed else 0)


func _capture(path: String) -> void:
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_jpg(path, 0.97) != OK:
		_failed = true


func _vertical_pairs(vertices: PackedVector3Array) -> Array[Vector3]:
	# The baked skin is symmetric about its equator. Match in material space.
	var pairs: Array[Vector3] = []
	for i in vertices.size():
		var r := vertices[i]
		if r.y >= -0.001:
			continue
		var target := Vector3(r.x, -r.y, r.z)
		var best := INF
		var other := -1
		for j in vertices.size():
			var distance := vertices[j].distance_squared_to(target)
			if distance < best:
				best = distance
				other = j
		pairs.append(Vector3(i, other, -8.0 * r.x * r.y))
	return pairs


func _contract(cage: SoftBody3D, pairs: Array[Vector3], effort: float) -> void:
	# Pull the front pairs together and spread the rear. Equal, collinear
	# forces on each pair give zero resultant and zero moment even when bent.
	var points: PackedVector3Array = cage._points
	var scale := STRENGTH * effort * cage.total_mass / points.size()
	for pair in pairs:
		var a := int(pair.x)
		var b := int(pair.y)
		var force := points[a].direction_to(points[b]) * pair.z * scale
		cage.apply_force(a, force)
		cage.apply_force(b, -force)


func _setup_view(floor_body: StaticBody3D, step: StaticBody3D) -> void:
	for body: StaticBody3D in [floor_body, step]:
		var visual := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = body.get_child(0).shape.size
		visual.mesh = box
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("b8ac97") if body == step else Color("857c6b")
		visual.material_override = material
		body.add_child(visual)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1.33
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("26374c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c7e4ff")
	env.ambient_light_energy = 0.65
	cam.environment = env
	var light := DirectionalLight3D.new()
	root.add_child(light)
	light.rotation_degrees = Vector3(-52,-35,0)
	light.shadow_enabled = true
	light.light_energy = 1.45
	cam.position = Vector3(0.12, 0.51, 4.0)
