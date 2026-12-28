extends SceneTree


func _initialize() -> void:
	_check.call_deferred()

func _check() -> void:
	var entry: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	var main := entry.instantiate()
	root.add_child(main)
	current_scene = main
	var islet := main.get_node_or_null("Islet")
	if islet == null:
		push_error("Project entry did not launch the islet.")
		quit(1)
		return
	var slime := islet.course.player.get_node_or_null("Slime") as SoftBody3D
	if not slime:
		push_error("Expected an active soft body at island spawn.")
		quit(1)
		return
	var spawn_origin := slime.global_position
	var camera := root.get_camera_3d()
	if camera == null or not camera.has_method("movement_basis"):
		push_error("Islet did not activate its follow camera.")
		quit(1)
		return
	var sky_material: ShaderMaterial = camera.get_world_3d().environment.sky.sky_material
	# Before the first update the shader uses its declared zero default.
	var initial_phase = sky_material.get_shader_parameter("cloud_phase")
	var initial_drift: Vector2 = islet.weather.state.drift
	for frame in 90:
		await physics_frame
	var live_phase = sky_material.get_shader_parameter("cloud_phase")
	var drift: Vector2 = islet.weather.state.drift - initial_drift
	var start_phase: Vector2 = Vector2.ZERO if initial_phase == null else initial_phase
	if not live_phase is Vector2 or (live_phase - start_phase).dot(drift) <= 0.0:
		push_error("The playable cloud phase did not advance.")
		quit(1)
		return
	var outside := 0
	# Leave the broken vessel through its opening before testing lateral movement.
	if islet.pcg_plan.valley.mainland:
		var to_cave: Transform3D = islet.pcg_plan.valley.mainland.cave.frame.affine_inverse()
		var escaped := false
		Input.action_press("move_forward")
		for tick in 180:
			await physics_frame
			if not camera.is_position_in_frustum(slime.body_center()):
				outside += 1
			if (to_cave * slime.body_center()).z <= 4.6:
				escaped = true
				break
		Input.action_release("move_forward")
		if not escaped:
			push_error("Could not leave the laboratory vessel.")
			quit(1)
			return
	var start: Vector3 = slime.body_center()
	var right: Vector3 = camera.movement_basis().x
	Input.action_press("move_right")
	for frame in 50:
		await physics_frame
		if not camera.is_position_in_frustum(slime.body_center()):
			outside += 1
	Input.action_release("move_right")
	var end: Vector3 = slime.body_center()
	var height := _clearance(islet, slime, end)
	var sideways := (end - start).dot(right)
	print("ISLET_WALK right_m=%.3f center_above_ground=%.3f outside_frames=%d" % [
		sideways, height, outside])
	if sideways < 0.5 or height < 0.03 or height > 0.9 or outside != 0:
		push_error("Islet walk or camera check failed.")
		quit(1)
		return
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		var path := ProjectSettings.globalize_path("res://screenshots/islet/playable.png")
		if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK or root.get_texture().get_image().save_png(path) != OK:
			push_error("Could not save playable view.")
			quit(1)
			return
	var back: Vector3 = camera.movement_basis().z
	Input.action_press("move_back")
	for frame in 60:
		await physics_frame
		if not camera.is_position_in_frustum(slime.body_center()):
			outside += 1
	Input.action_release("move_back")
	var backward: float = (slime.body_center() - end).dot(back)
	for frame in 25:
		await physics_frame
	var jump_start: Vector3 = slime.body_center()
	Input.action_press("jump")
	for frame in ceili(slime.jump_charge_time * Engine.physics_ticks_per_second) + 1:
		await physics_frame
	Input.action_release("jump")
	var apex := jump_start.y
	for frame in 100:
		await physics_frame
		var point: Vector3 = slime.body_center()
		apex = maxf(apex, point.y)
		if not camera.is_position_in_frustum(point):
			outside += 1
	var landed: Vector3 = slime.body_center()
	var clearance := _clearance(islet, slime, landed)
	print("ISLET_JUMP back_m=%.3f rise=%.3f landing_clearance=%.3f outside_frames=%d" %
		[backward, apex-jump_start.y, clearance, outside])
	if backward < 0.5 or apex-jump_start.y < 0.35 or clearance < 0.03 or clearance > 0.9 or outside != 0:
		push_error("Islet jump, landing or backward walk failed.")
		quit(1)
		return
	var old_id := current_scene.get_instance_id()
	var restart := islet.get_node("WestTerrace/SlimePhysics").find_child("Restart", true, false) as Button
	restart.pressed.emit()
	restart.pressed.emit()
	for frame in 30:
		await physics_frame
	if not current_scene or current_scene.get_instance_id() == old_id:
		push_error("Restart did not reload the playable scene.")
		quit(1)
		return
	var fresh: SoftBody3D = current_scene.get_node("Islet").course.player.get_node("Slime")
	var spawn: Vector3 = fresh.body_center()
	print("ISLET_SPAWN start=", spawn_origin, " restart=", spawn)
	if Vector2(spawn.x-spawn_origin.x, spawn.z-spawn_origin.z).length() > 0.5:
		push_error("Restart did not restore the spawn position.")
		quit(1)
		return
	print("ISLET_RESTART passed")
	quit()


func _clearance(islet: Node3D, slime: SoftBody3D, center: Vector3) -> float:
	var colony: Node3D = islet.course.colony
	if not is_instance_valid(islet.valley_region) and not is_instance_valid(colony.kingdom):
		return center.y - islet.height_at(center.x, center.z)
	var ray := PhysicsRayQueryParameters3D.create(center, center + Vector3.DOWN * 8, PhysicsLayers.WORLD, [slime.get_physics_rid()])
	var hit := root.world_3d.direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return INF
	# Only the raised city lot requires a street above the underlying terrain.
	if colony.kingdom_bounds.has_point(Vector2(center.x, center.z)):
		if not is_instance_valid(colony.kingdom) or not colony.kingdom.is_ancestor_of(hit.collider):
			return INF
	elif not is_instance_valid(islet.valley_region) or hit.collider.name != &"Terrain" \
			or not islet.valley_region.is_ancestor_of(hit.collider):
		return INF
	return center.y - hit.position.y
