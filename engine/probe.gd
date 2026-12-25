extends SceneTree

## The probe splits two test populations independently of gameplay roles.
const GROUP_A := 1 << 0
const GROUP_B := 1 << 1
const RADIUS := 0.45
const SPEED := 1.2
const INWARD_RATIO := 0.22
const REFINE_TICK := 27
var points := PackedVector3Array()
var bodies: Array[SoftBody3D] = []
var args := OS.get_cmdline_user_args()
var capture := ""
var custom := ClassDB.class_exists("SlimeCage3D")
var block: RigidBody3D
var wall := "wall" in args
var single := "offcenter" in args
var paired := "shared" in args or "coupled" in args
var push := paired or "separate" in args or wall or single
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


func _valid_cage(state: Dictionary) -> bool:
	return (state.min_volume > 0 and state.min_total_volume > 0
			and state.com_velocity.is_finite() and state.angular_momentum.is_finite()
			and is_finite(state.slip_loss) and state.slip_loss >= 0)


# Header: body ID, leader ID, job index, group size, outgoing count, peer IDs.
# The group clock advances at each completion and each projection boundary.
func _check_group(traces: Array, steps: int, edges: Array) -> bool:
	var ids := []
	for t in traces:
		if t.size() < 6 or t[0] in ids:
			return false
		ids.append(t[0])
	var sorted := ids.duplicate()
	sorted.sort()
	var size := ids.size()
	var leader: int = traces[0][1]
	if not leader in ids:
		return false
	for t in traces:
		if t[1] != leader or t[2] != traces[0][2] or t[3] != size or t[-1] != int(t[0] == leader):
			return false
		var peers := PackedInt64Array()
		for edge in edges:
			var a: int = ids[edge[0]]
			var b: int = ids[edge[1]]
			if t[0] == mini(a, b):
				peers.append(maxi(a, b))
		peers.sort()
		var offset := 5 + peers.size()
		if t[4] != peers.size() or t.slice(5, offset) != peers or t.size() != offset + steps * 6 + 1:
			return false
		var rank := sorted.find(t[0]) + 1
		for step in steps:
			var base := step * (2 * size + 3)
			var start := base + size + 1
			var expected := PackedInt64Array([step, base + rank, start, start + 1,
					start + 1 + rank, base + 2 * size + 3])
			if t.slice(offset, offset + 6) != expected:
				return false
			offset += 6
	return true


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


func _make_body(side: int, parent: Node = null, surface: Mesh = null) -> SoftBody3D:
	var body: SoftBody3D = ClassDB.instantiate("SlimeCage3D") if custom else SoftBody3D.new()
	body.mesh = _cage() if surface == null else surface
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
		if "coupled" in args:
			# Close the side gap in the same time as the gap to the front face.
			body.position.x = side * (RADIUS + (body.position.z - 0.2 - RADIUS) * INWARD_RATIO)
		if single and side > 0:
			body.position.x = 3.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("41bdf4") if side < 0 else Color("ff915d")
	mat.roughness = 0.34
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	body.material_override = mat
	if "masked" in args:
		body.collision_layer = GROUP_A if side < 0 else GROUP_B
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


func _make_block() -> void:
	block = RigidBody3D.new()
	block.mass = 3
	block.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	block.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(3, 1, 0.4)
	block.add_child(shape)
	root.add_child(block)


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
		_make_block()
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
		if ("wake" in args or single) and i == 1:
			continue
		var impulse := Vector3.RIGHT * SPEED * (1 - 2 * i)
		if push:
			impulse = Vector3.FORWARD * SPEED + impulse * (INWARD_RATIO if paired or wall else 0.0)
		bodies[i].apply_central_impulse(impulse)
	var min_gap := INF
	var previous := Vector3.ZERO
	var momentum := Vector3.ZERO
	var state := PackedFloat32Array()
	var surface := PackedFloat32Array()
	var head_on := "head" in args or "reverse" in args or "skin" in args
	var compression := [0.0, 0.0]
	var quiet_ticks := 0
	var previous_contact := []
	var valid := true
	var start_steps := []
	var slept := false
	var woke := false
	var joined := false
	var released := false
	var reactions := preload("rigid_probe.gd").new()
	if custom:
		var version: int = bodies[0].call("get_metrics").jolt_version
		print("PROBE versions Godot ", Engine.get_version_info().string, " Jolt ",
				version >> 16, ".", (version >> 8) & 255, ".", version & 255)
		valid = valid and version == 0x050500 and Engine.get_version_info().hex == 0x040702
		for body in bodies:
			start_steps.append(body.call("get_metrics").steps)
	var low := INF
	var wall_travel := 0.0
	var skins := []
	var skin_costs := []
	var frame_costs := []
	var render_skin := "skin" in args and DisplayServer.get_name() != "headless"
	if "verify_draw" in args and (not render_skin or "cpu_skin" in args
			or RenderingServer.get_current_rendering_method() != "forward_plus"):
		printerr("FAIL draw check requires a Forward+ GPU skin")
		quit(1)
		return
	if "skin" in args:
		for b in bodies:
			var skin = load(get_script().resource_path.get_base_dir().path_join("probe_skin.gd")).new()
			root.add_child(skin)
			skin.bind(b, points)
			skins.append(skin)
	for tick in 120:
		if stretch and tick % 30 == 0 and custom:
			bodies[0].call("set_stretch", 0.65 if tick % 60 == 0 else 1.0, 1.0)
		var frame_start := Time.get_ticks_usec()
		await physics_frame
		if custom and "trace" in args:
			var states := [bodies[0].call("get_metrics"), bodies[1].call("get_metrics")]
			var a: PackedInt64Array = states[0].schedule
			var b: PackedInt64Array = states[1].schedule
			if "wake" in args:
				var sleeping: bool = PhysicsServer3D.soft_body_get_state(
						bodies[1].get_physics_rid(), PhysicsServer3D.BODY_STATE_SLEEPING)
				slept = slept or sleeping
				woke = woke or (slept and not sleeping)
			if a.size() >= 4 and a[3] == 2:
				joined = true
				quiet_ticks = 0
				valid = valid and _check_group([a, b], 5, [[0, 1]])
			else:
				released = released or joined
				valid = valid and _check_group([a], 5, []) and _check_group([b], 5, [])
			if head_on or "glancing" in args:
				var contact := [states[0].contacts, states[1].contacts, states[0].slip_loss, states[1].slip_loss]
				if joined and a[3] == 1:
					quiet_ticks += 1
					valid = valid and contact == previous_contact
				# Geometry is current. The adapter copies this tick's contact
				# counters at the next pre-step, one signal after the switch.
				if tick == REFINE_TICK + 1 and "skin" in args:
					valid = valid and a[3] == 2 and contact[0] > previous_contact[0]
				previous_contact = contact
			if not valid:
				print("Invalid schedule at ", tick, " ", a, " ", b)
				quit(1)
				return
			if push and not reactions.sample(tick, block, states, bodies, points.size(), 2 * RADIUS):
				print("Invalid rigid write at ", tick, " ", states[0].reactions, " ", states[1].reactions)
				quit(1)
				return
		if wall:
			wall_travel = maxf(wall_travel, absf(block.position.z))
		if custom and tick == 119 and "wake" not in args:
			# Count at the same physics phase as start_steps, before any draw.
			for i in 2:
				valid = valid and bodies[i].call("get_metrics").steps - start_steps[i] == 600
		if stretch:
			low = minf(low, _height(bodies[0]))
			valid = valid and absf(_height(bodies[1]) - 2 * RADIUS) < 0.005
		var x1 := _center(bodies[0])
		var x2 := _center(bodies[1])
		valid = valid and x1.is_finite() and x2.is_finite()
		if head_on:
			valid = valid and Vector2(x1.y, x1.z).length() < 0.03 and Vector2(x2.y, x2.z).length() < 0.03
			if custom and tick == REFINE_TICK and "skin" in args:
				valid = valid and x2.x - x1.x < 2 * RADIUS
			if custom and "trace" in args:
				for i in 2:
					var left := INF
					var right := -INF
					for j in points.size():
						var p := bodies[i].get_point_transform(j)
						valid = valid and p.is_finite()
						left = minf(left, p.x)
						right = maxf(right, p.x)
						surface.append_array([p.x, p.y, p.z])
					compression[i] = maxf(compression[i], 2 * RADIUS - (right - left))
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
		if not skins.is_empty():
			# physics_frame precedes Jolt's step. Both render paths need
			# the new pose by the time the native surface would draw.
			if render_skin:
				await process_frame
			var started := Time.get_ticks_usec()
			for skin in skins:
				if tick == REFINE_TICK:
					skin.refine()
				valid = skin.update_vertices() and valid
			if tick >= 35:
				skin_costs.append(Time.get_ticks_usec() - started)
				frame_costs.append(Time.get_ticks_usec() - frame_start)
			if "verify_draw" in args and tick >= REFINE_TICK:
				await RenderingServer.frame_pre_draw
				for skin in skins:
					if skin.gpu == null or not skin.gpu.matches_draw_pose():
						printerr("FAIL stale water skin at draw ", tick)
						quit(1)
						return
		if not capture.is_empty() and tick % 2 == 0:
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(capture.path_join("%03d.png" % (tick / 2))) != OK:
				quit(1)
				return
	if not skin_costs.is_empty():
		skin_costs.sort()
		frame_costs.sort()
		print("SKIN CPU us per pair median/p95 ", skin_costs[42], " ", skin_costs[80])
		print("FRAME us with skin median/p95 ", frame_costs[42], " ", frame_costs[80])
		for skin in skins:
			valid = valid and skin.refined
			if DisplayServer.get_name() != "headless" and not "cpu_skin" in args:
				valid = valid and skin.gpu != null and skin.gpu.uploads == 93
	print("PROBE native=", custom, " minimum_gap=", min_gap)
	var collide := custom and not "masked" in args
	var expected := Vector3.FORWARD * 2 * SPEED if push else Vector3.ZERO
	if single:
		expected = Vector3.FORWARD * SPEED
	if "wake" in args:
		expected = Vector3.RIGHT * SPEED
	var scalar_momentum := SPEED if single or "wake" in args else 2.0 * SPEED
	var passed := valid and (wall or momentum.distance_to(expected) <= 0.02 * scalar_momentum)
	if custom:
		var loss := 0.0
		for i in 2:
			var metrics: Dictionary = bodies[i].call("get_metrics")
			print("METRICS ", metrics)
			passed = passed and _valid_cage(metrics)
			passed = passed and metrics.particles == points.size() + 1 and metrics.cells == 32 and metrics.edges == 67
			loss += metrics.slip_loss
			var contacts := not ("separate" in args or "masked" in args or stretch or single)
			passed = passed and (metrics.contacts > 0) == contacts
		if "glancing" in args:
			passed = passed and loss > 0.0
		if "trace" in args and (head_on or "glancing" in args):
			print("SEPARATION quiet ", quiet_ticks, " compression ", compression)
			passed = passed and quiet_ticks >= 10
			if head_on:
				passed = passed and compression.min() >= 0.001
				print("SURFACE ", JSON.stringify(surface))
	if stretch:
		print("HEIGHT ", low, " recovered ", _height(bodies[0]))
		passed = passed and low < 0.7 and absf(_height(bodies[0]) - 2 * RADIUS) < 0.01
	if "wake" in args:
		passed = passed and _center(bodies[1]).x > 1.1
		if custom and "trace" in args:
			# Dissipate the remaining drift only after the momentum sample.
			for body in bodies:
				body.damping_coefficient = 2.0
			var resting := false
			for tick in 300:
				await physics_frame
				resting = true
				for body in bodies:
					resting = resting and PhysicsServer3D.soft_body_get_state(
							body.get_physics_rid(), PhysicsServer3D.BODY_STATE_SLEEPING)
				if resting:
					break
			print("WAKE ", slept, " ", woke, " ", joined, " ", released, " ", resting)
			passed = passed and slept and woke and joined and released and resting
	if custom and "trace" in args and ("masked" in args or "separate" in args):
		passed = passed and not joined
	if push:
		if custom and "trace" in args:
			passed = reactions.check(block, single, "coupled" in args, wall, expected.length()) and passed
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
