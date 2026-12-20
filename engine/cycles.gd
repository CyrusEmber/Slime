extends "probe.gd"


func _sleeping(body: SoftBody3D) -> bool:
	return PhysicsServer3D.soft_body_get_state(body.get_physics_rid(), PhysicsServer3D.BODY_STATE_SLEEPING)


func _check_impulses(body: SoftBody3D) -> bool:
	var top := points.find(Vector3.UP * RADIUS)
	var bottom := points.find(Vector3.DOWN * RADIUS)
	var impulse := Vector3.RIGHT * 0.01
	var expected := (body.get_point_transform(top) - body.get_point_transform(bottom)).cross(impulse)
	var launch := Vector3.BACK * 0.2
	body.call("set_stretch", 0.65, 1.7)
	body.apply_impulse(top, impulse)
	body.apply_impulse(bottom, -impulse)
	body.apply_central_impulse(launch)
	var error := 0.0
	for tick in 60:
		await physics_frame
		var state: Dictionary = body.call("get_metrics")
		error = maxf(error, state.angular_momentum.distance_to(expected))
		if not state.com_velocity.is_finite() or state.com_velocity.distance_to(launch) > 0.02:
			return false
		if not _valid_cage(state):
			return false
	print("SPIN expected ", expected, " max error ", error)
	return error <= 0.02 * expected.length() and _height(body) < 0.7


func _run() -> void:
	PhysicsServer3D.area_set_param(root.world_3d.space, PhysicsServer3D.AREA_PARAM_GRAVITY, 0.0)
	# One reference mesh. Godot owns a deformable output for each instance.
	var source := _cage()
	var driven: SoftBody3D = ClassDB.instantiate("SlimeCage3D")
	var passive: SoftBody3D = ClassDB.instantiate("SlimeCage3D")
	var native := SoftBody3D.new()
	driven.position.x = -2.0
	native.position.x = 2.0
	for body in [driven, passive, native]:
		body.mesh = source
		body.simulation_precision = 5
		body.total_mass = 1
		body.damping_coefficient = 0
		body.linear_stiffness = 0.6
		root.add_child(body)
	var frames := ""
	for arg in args:
		if arg.begins_with("frames="):
			frames = arg.trim_prefix("frames=")
	if not frames.is_empty():
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 1.5
		camera.position = Vector3(-2, 0, 5)
		root.add_child(camera)
		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-30, -35, 0)
		root.add_child(light)
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("41bdf4")
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		driven.material_override = material
	for tick in 75:
		await physics_frame
	var valid := _sleeping(driven) and _sleeping(passive)
	if "spin" in args:
		valid = await _check_impulses(driven) and valid
		print("SPIN valid ", valid)
		quit(0 if valid else 1)
		return
	var initial: Dictionary = driven.call("get_metrics")
	var peak_speed := 0.0
	var drift := 0.0
	var low := INF
	var high := 0.0
	var recovered := 0.0
	var moved := 0
	var top := points.find(Vector3.UP * RADIUS)
	var bottom := points.find(Vector3.DOWN * RADIUS)
	var tilt := 0.0
	var native_origin := _center(native)
	native.apply_central_impulse(Vector3.BACK * 0.2)
	for cycle in 3:
		for command in [Vector2(0.65, 1.7), Vector2(1.25, 0.6), Vector2.ONE]:
			driven.call("set_stretch", command.x, command.y)
			var state: Dictionary
			for tick in 60:
				await physics_frame
				moved += 1
				state = driven.call("get_metrics")
				if tick == 1:
					valid = valid and not _sleeping(driven)
				var v: Vector3 = state.com_velocity
				peak_speed = maxf(peak_speed, v.length())
				valid = valid and _valid_cage(state) and v.length() <= 0.02
				valid = valid and absf(state.mass - 1) <= 0.00001 and state.contacts == 0
				var offset := native_origin + Vector3.BACK * (0.2 * moved / 60.0)
				for i in points.size():
					drift = maxf(drift, passive.get_point_transform(i).distance_to(points[i]))
					drift = maxf(drift, native.get_point_transform(i).distance_to(points[i] + offset))
				if not frames.is_empty() and moved % 2 == 0:
					await RenderingServer.frame_post_draw
					if root.get_texture().get_image().save_png(frames.path_join("%03d.png" % (moved / 2 - 1))) != OK:
						quit(1)
						return
			var height := _height(driven)
			var axis := driven.get_point_transform(top) - driven.get_point_transform(bottom)
			tilt = maxf(tilt, rad_to_deg(axis.angle_to(Vector3.UP)))
			print("POSE ", moved, " axis ", axis, " height ", height, " speed ", state.com_velocity)
			valid = valid and absf(state.target_height - command.x) < 0.00001
			valid = valid and absf(state.compliance - initial.compliance * command.y) < 0.00000001
			if command == Vector2.ONE:
				recovered = maxf(recovered, absf(height - 2 * RADIUS))
				valid = valid and state.length_delta <= 0.000001 and state.compliance_delta <= 0.00000001
			else:
				valid = valid and state.length_delta > 0.01 and state.compliance_delta > 0
				valid = valid and (height < 0.7 if command.x < 1 else height > 1.0)
			low = minf(low, height)
			high = maxf(high, height)
	var untouched: Dictionary = passive.call("get_metrics")
	valid = valid and _valid_cage(untouched)
	valid = valid and _sleeping(passive) and untouched.length_delta == 0 and untouched.compliance_delta == 0
	valid = valid and drift <= 0.005 and recovered < 0.01 and tilt < 1.0
	print("CYCLES valid ", valid, " height ", low, " to ", high, " recovered error ", recovered,
			" peak COM speed ", peak_speed, " passive/native drift ", drift, " tilt ", tilt)
	quit(0 if valid else 1)
