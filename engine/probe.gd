extends SceneTree

const RADIUS := 0.45
const SPEED := 1.2
var points := PackedVector3Array()
var bodies: Array[SoftBody3D] = []
var args := OS.get_cmdline_user_args()
var capture := ""
var custom := ClassDB.class_exists("SlimeCage3D")
var block: RigidBody3D
var wall := "wall" in args
var push := "shared" in args or "separate" in args or wall
var stretch := "stretch" in args


func _height(body: SoftBody3D) -> float:
	var lower := INF
	var upper := -INF
	for i in points.size():
		var y := body.get_point_transform(i).y
		lower = minf(lower, y)
		upper = maxf(upper, y)
	return upper - lower


func _initialize() -> void:
	call_deferred("_run")


func _cage() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var ring := [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]
	for pole in [Vector3.UP, Vector3.DOWN]:
		for i in 4:
			var a: Vector3 = pole
			var b: Vector3 = ring[i]
			var c: Vector3 = ring[(i + 1) % 4]
			if a.y < 0:
				var tmp := b
				b = c
				c = tmp
			var ab := (a + b).normalized()
			var bc := (b + c).normalized()
			var ca := (c + a).normalized()
			for p in [a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca]:
				var v: Vector3 = p * RADIUS
				if "ellipsoid" in args:
					v *= Vector3(1.15, 0.8, 1.0)
				if not vertices.has(v):
					vertices.append(v)
				indices.append(vertices.find(v))
	points = vertices
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _make_body(side: int, parent: Node = null) -> SoftBody3D:
	var body: SoftBody3D = ClassDB.instantiate("SlimeCage3D") if custom else SoftBody3D.new()
	body.mesh = _cage()
	body.simulation_precision = 5
	body.total_mass = 1
	body.damping_coefficient = 0
	body.linear_stiffness = 0.6
	body.position.x = side * 1.0
	if "glancing" in args or "ellipsoid" in args or "squashed" in args:
		body.position.y = side * 0.075
	if "wake" in args and side < 0:
		body.position.x = -1.5
	if push:
		body.position = Vector3(side * (0.55 if "shared" in args else 0.8), 0, 1.2)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("41bdf4") if side < 0 else Color("ff915d")
	mat.roughness = 0.34
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	body.material_override = mat
	if "masked" in args:
		body.collision_layer = 1 if side < 0 else 2
		body.collision_mask = body.collision_layer
	(parent if parent else root).add_child(body)
	return body


func _center(b: SoftBody3D) -> Vector3:
	var sum := Vector3.ZERO
	for i in points.size():
		sum += b.get_point_transform(i)
	return sum / points.size()


func _barrier(at: Vector3, dimensions: Vector3) -> StaticBody3D:
	var obstacle := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = dimensions
	obstacle.add_child(shape)
	obstacle.position = at
	root.add_child(obstacle)
	return obstacle


func _run() -> void:
	for arg in args:
		if arg.begins_with("frames="):
			capture = arg.trim_prefix("frames=")
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.0
	camera.position.z = 5
	root.add_child(camera)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-30, -35, 0)
	root.add_child(light)
	PhysicsServer3D.area_set_param(root.world_3d.space, PhysicsServer3D.AREA_PARAM_GRAVITY, 0.0)
	if push:
		if wall:
			_barrier(Vector3(0, 0, -0.31), Vector3(4, 2, 0.2))
		block = RigidBody3D.new()
		block.mass = 3
		block.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
		block.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(3, 1, 0.4)
		block.add_child(shape)
		root.add_child(block)
	if "reverse" in args:
		bodies = [_make_body(1), _make_body(-1)]
		bodies.reverse()
	else:
		bodies = [_make_body(-1), _make_body(1)]
	for i in 6:
		await physics_frame
	if "squashed" in args:
		bodies[0].call("set_stretch", 0.7, 1.0)
		for tick in 30:
			await physics_frame
	for i in 2:
		if stretch:
			break
		if "wake" in args and i == 1:
			continue
		var impulse := Vector3.RIGHT * SPEED * (1 - 2 * i)
		if push:
			impulse = Vector3.FORWARD * SPEED + impulse * (0.22 if "shared" in args or wall else 0.0)
		bodies[i].apply_central_impulse(impulse)
	var min_gap := INF
	var previous := Vector3.ZERO
	var momentum := Vector3.ZERO
	var state := PackedFloat32Array()
	var valid := true
	var start_steps := []
	if custom:
		for body in bodies:
			start_steps.append(body.call("get_metrics").steps)
	var low := INF
	var wall_travel := 0.0
	var skins := []
	var skin_costs := []
	if "skin" in args:
		for b in bodies:
			var skin = load(get_script().resource_path.get_base_dir().path_join("probe_skin.gd")).new()
			root.add_child(skin)
			skin.bind(b, points)
			skins.append(skin)
	for tick in 120:
		if stretch and tick % 30 == 0 and custom:
			bodies[0].call("set_stretch", 0.65 if tick % 60 == 0 else 1.0, 1.0)
		await physics_frame
		if wall:
			wall_travel = maxf(wall_travel, absf(block.position.z))
		var started := Time.get_ticks_usec()
		for skin in skins:
			if tick == 27:
				skin.refine()
			valid = skin.update_vertices() and valid
		if tick >= 35 and not skins.is_empty():
			skin_costs.append(Time.get_ticks_usec() - started)
		if stretch:
			low = minf(low, _height(bodies[0]))
			valid = valid and absf(_height(bodies[1]) - 2 * RADIUS) < 0.005
		var x1 := _center(bodies[0])
		var x2 := _center(bodies[1])
		if "head" in args or "reverse" in args:
			valid = valid and Vector2(x1.y, x1.z).length() < 0.03 and Vector2(x2.y, x2.z).length() < 0.03
		min_gap = minf(min_gap, x2.x - x1.x)
		if tick == 109:
			previous = x1 + x2
		if tick == 119:
			momentum = (x1 + x2 - previous) * 6.0
			if push:
				momentum += block.linear_velocity * block.mass
		for p in [x1, x2, block.position if push else Vector3.ZERO,
				block.angular_velocity if push else Vector3.ZERO]:
			state.append_array([p.x, p.y, p.z])
		if tick % 20 == 0:
			print("PROBE ", tick, " ", x1, " ", x2)
		if not capture.is_empty() and tick % 2 == 0:
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(capture.path_join("%03d.png" % (tick / 2))) != OK:
				quit(1)
				return
	if not skin_costs.is_empty():
		skin_costs.sort()
		print("SKIN CPU us per pair median/p95 ", skin_costs[42], " ", skin_costs[80])
		for skin in skins:
			valid = valid and skin.refined
			if DisplayServer.get_name() != "headless" and not "cpu_skin" in args:
				valid = valid and skin.gpu != null and skin.gpu.uploads == 93
	print("PROBE native=", custom, " minimum_gap=", min_gap)
	var collide := custom and not "masked" in args
	var expected := Vector3.FORWARD * 2 * SPEED if push else Vector3.ZERO
	if "wake" in args:
		expected = Vector3.RIGHT * SPEED
	var passed := valid and (wall or momentum.distance_to(expected) <= 0.04 * SPEED)
	if custom:
		var loss := 0.0
		for i in 2:
			var metrics: Dictionary = bodies[i].call("get_metrics")
			print("METRICS ", metrics)
			passed = passed and metrics.min_volume > 0
			passed = passed and metrics.slip_loss >= 0
			loss += metrics.slip_loss
			if "wake" not in args:
				passed = passed and metrics.steps - start_steps[i] == 600
			var contacts := not ("separate" in args or "masked" in args or stretch)
			passed = passed and (metrics.contacts > 0) == contacts
		if "glancing" in args:
			passed = passed and loss > 0.0
	if stretch:
		print("HEIGHT ", low, " recovered ", _height(bodies[0]))
		passed = passed and low < 0.7 and absf(_height(bodies[0]) - 2 * RADIUS) < 0.01
	if "wake" in args:
		passed = passed and _center(bodies[1]).x > 1.1
	if push:
		if wall:
			print("WALL ", wall_travel)
			passed = passed and wall_travel > 0.001 and wall_travel < 0.06 and block.linear_velocity.length() < 0.1
		else:
			passed = passed and block.linear_velocity.z < -0.01
		passed = passed and min_gap > 0.0
		print("BLOCK ", block.linear_velocity, " spin ", block.angular_velocity)
	else:
		passed = passed and (min_gap > 0.0 if collide else min_gap < 0.0)
	print("RESULT ", passed, " momentum ", momentum)
	if "trace" in args:
		print("TRACE ", JSON.stringify(state))
	quit(0 if passed else 1)
