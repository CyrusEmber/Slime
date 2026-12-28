extends "res://tools/probe_form_water.gd"
## Repeat the same submitted transparent effects, preserving their opaque depth.
var ok := true


func _run() -> void:
	if root.size != Vector2i(3840, 2160) or not RenderingServer.get_rendering_device() \
			or not ClassDB.class_exists(&"SlimeAirView"):
		push_error("Requires the 4K Forward+ player")
		quit(1)
		return
	seed(2485)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.weather_seed_override = 2485
	root.add_child(entry)
	current_scene = entry
	var course: Node3D = island.course
	var player: Node3D = course.player_state
	var camera: Camera3D = course.camera
	var sea := entry.get_node("Islet/Water/Sea")
	var companion: Node3D = course.get_node("SpaceSlime")
	for i in 78:
		await RenderingServer.frame_post_draw
	camera.set_process(false)
	camera.set_physics_process(false)
	player.spawn("fire", Vector3(22, 0.72, -24))
	player.burn_intensity = 1.0
	for i in 10:
		var aim: Vector3 = player.body.body_center().lerp(companion.global_position, 0.42)
		camera.look_at_from_position(aim + Vector3(0.0, -2.9, 0.65), aim)
		await RenderingServer.frame_post_draw
	var optics: RefCounted = sea._camera.optics
	paused = true
	var world_pair := await _pair(optics, "fire")
	if not world_pair or not await _air_blocker(optics, camera, camera.unproject_position(player.body.body_center())):
		push_error("Lost transmitted attachments or their opaque depth")
		ok = false
	paused = false
	island.weather.change({}, 0.0, "storm")
	var cave: Transform3D = island.pcg_plan.valley.mainland.cave.frame
	player.spawn("primitive", cave * Vector3(0, 0.70, 5))
	for i in 65:
		var center: Vector3 = player.body.body_center()
		camera.look_at_from_position(Vector3(center.x, 0.44, center.z - 2.45), center)
		await RenderingServer.frame_post_draw
	if not await _check_lit_receiver(optics, sea):
		push_error("The air-only shadow opt-out did not track its receivers")
		ok = false
	paused = true
	if not await _pair(optics, "rain", camera):
		push_error("Changed storm transmission")
		ok = false
	if ok and "--cycles" in OS.get_cmdline_user_args():
		ok = await _cycles(optics, sea._camera, camera)
	if ok and "--waterline" in OS.get_cmdline_user_args():
		ok = await _cycles(optics, sea._camera, camera, true)
	paused = false
	unload_current_scene()
	for i in 5:
		await process_frame
	print("PASS_AIR_VIEW=", ok)
	quit(0 if ok else 1)


func _check_lit_receiver(optics: RefCounted, sea: Node) -> bool:
	if not optics._air_view or not optics._air_unlit:
		return false
	var receiver := MeshInstance3D.new()
	receiver.visible = false
	optics.register_air(receiver)
	sea.add_child(receiver)
	for i in 3:
		await RenderingServer.frame_post_draw
	var fallback := not bool(optics._air_unlit)
	receiver.free()
	for i in 3:
		await RenderingServer.frame_post_draw
	print("AIR_RECEIVER fallback=", fallback, " restored=", optics._air_unlit)
	return fallback and optics._air_unlit


func _pair(optics: RefCounted, label: String, camera: Camera3D = null) -> bool:
	var view: SubViewport = optics._air_view
	if not view or view.size != root.size or not optics._air_depth:
		return false
	var rid := view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var active := 0
	var same := true
	for mode in [0, 1, 2, 2, 1, 0]:
		var filtered := int(mode) > 0
		optics._air_depth.set_viewport(rid if filtered else RID(), mode == 2)
		var times := PackedFloat32Array()
		var costs := PackedFloat32Array()
		var calls := 0
		var shadows := 0
		for i in 72:
			view.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			if i >= 24:
				times.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
				costs.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
				calls += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
						RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
				shadows += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
						RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		times.sort()
		costs.sort()
		var skips: int = optics._air_depth.get_skips()
		print("AIR ", label, " enabled=", filtered, " unlit=", mode == 2, " skipped=", skips, " calls=", calls / 48.0,
				" shadows=", shadows / 48.0, " gpu=", times[24], " p95=", times[45], " cpu=", costs[24])
		if mode == 2 and shadows != 0:
			return false
		if filtered:
			active += skips
		elif skips != 0:
			return false
		same = same and times[24] > 0.0
	# Compare the original HDR byte streams in the same render frame.
	# Time-driven materials can change even if SceneTree is paused.
	var ref := SubViewport.new()
	ref.use_hdr_2d = true
	ref.transparent_bg = true
	ref.canvas_cull_mask = 0
	ref.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view.get_parent().add_child(ref)
	ref.size = view.size
	var cam := Camera3D.new()
	var source: Camera3D = optics._air_camera
	cam.cull_mask = source.cull_mask
	cam.environment = source.environment
	cam.compositor = source.compositor
	ref.add_child(cam)
	cam.keep_aspect = source.keep_aspect
	cam.set_perspective(source.fov, source.near, source.far)
	cam.global_transform = source.global_transform
	for mode in [0, 1, 2]:
		var filtered := int(mode) > 0
		optics._air_depth.set_viewport(rid if filtered else RID(), mode == 2)
		for n in 5:
			ref.render_target_update_mode = SubViewport.UPDATE_ONCE
			view.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
		var original := ref.get_texture().get_image()
		var current := view.get_texture().get_image()
		var exact := original.get_data() == current.get_data()
		print("SAME_FRAME ",label, " depth=",filtered, " unlit=", mode == 2, " exact=",exact, " skips=",optics._air_depth.get_skips())
		same = same and exact
	if camera and optics._release_idle:
		same = await _resume_air(optics, view.get_parent(), camera, ref) and same
	ref.free()
	# The open sea can have no opaque draws or a screen-reading slime.
	return same and (label == "fire" or active > 0)


# Run paused, step the idle clock explicitly and compare the very first
# reactivated frame with a still resident reference on the same draw.
func _resume_air(optics: RefCounted, owner: Node, camera: Camera3D, ref: SubViewport) -> bool:
	var surface: ShaderMaterial = owner._surface
	var id: int = optics._air_view.get_instance_id()
	optics.prepare_air(owner, camera, surface, true)
	optics.prepare_air(owner, camera, surface, false)
	if not optics._air_view or optics._air_view.get_instance_id() != id or surface.get_shader_parameter("air_active"):
		return false
	optics.prepare_air(owner, camera, surface, true)
	if optics._air_view.get_instance_id() != id or not surface.get_shader_parameter("air_active"):
		return false
	await RenderingServer.frame_post_draw
	var reserved := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	optics._air_last_use -= optics.AIR_IDLE_MS
	optics.prepare_air(owner, camera, surface, false)
	if not optics._air_view or optics._air_view.size != optics.IDLE_SIZE \
			or optics._air_view.render_target_update_mode != SubViewport.UPDATE_DISABLED \
			or surface.get_shader_parameter("air_active"):
		return false
	for frame in 12:
		await RenderingServer.frame_post_draw
	var idle := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	optics.prepare_air(owner, camera, surface, true)
	if not optics._air_view or optics._air_view.get_instance_id() != id or not optics._air_depth \
			or optics._air_view.size != root.size or not surface.get_shader_parameter("air_active"):
		return false
	ref.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var resumed: Image = optics._air_view.get_texture().get_image()
	var reference := ref.get_texture().get_image()
	var exact := resumed.get_data() == reference.get_data()
	print("AIR_RESUME saved_bytes=", reserved - idle, " exact=", exact)
	if not exact or reserved <= idle:
		return false
	if optics._keep_waterline:
		optics._air_last_use -= optics.AIR_IDLE_MS
		for frame in 5:
			optics.prepare_air(owner, camera, surface, false, true)
			await RenderingServer.frame_post_draw
			if optics._air_view.size != root.size or surface.get_shader_parameter("air_active"):
				return false
		optics.prepare_air(owner, camera, surface, true)
		ref.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		exact = optics._air_view.get_texture().get_image().get_data() == ref.get_texture().get_image().get_data()
		print("AIR_WATERLINE exact=", exact)
	return exact


# A separate pass without image readback. Sample the entire GPU queue horizon
# on either side of an inactive period, including the first allocation.
func _cycles(optics: RefCounted, owner: Node, camera: Camera3D, waterline := false) -> bool:
	var surface: ShaderMaterial = owner._surface
	var previous: bool = optics._release_idle
	var keep: bool = optics._keep_waterline
	var gap := 5 if waterline else 12
	for block in 4:
		for release in [false, true, true, false]:
			optics._release_idle = waterline or release
			optics._keep_waterline = waterline and not release
			for n in 10:
				optics.prepare_air(owner, camera, surface, true)
				await RenderingServer.frame_post_draw
			optics._air_last_use -= optics.AIR_IDLE_MS
			var dry := PackedInt64Array()
			var wet := PackedInt64Array()
			var transition_us := 0
			var start := Time.get_ticks_usec()
			for n in gap + 12:
				var active := n >= gap
				var before := Time.get_ticks_usec()
				optics.prepare_air(owner, camera, surface, active, waterline and not active)
				if n == 0 or n == gap:
					transition_us += Time.get_ticks_usec() - before
				await RenderingServer.frame_post_draw
				var now := Time.get_ticks_usec()
				if active:
					wet.append(now - start)
				else:
					dry.append(now - start)
				start = now
				if optics._air_view.size != (optics.IDLE_SIZE if release and not active else root.size):
					return false
			var row := {"release": release, "wet": Array(wet), "dry": Array(dry)}
			if waterline:
				row["transition_us"] = transition_us
			print("AIR_GAP " if waterline else "AIR_CYCLE ", JSON.stringify(row))
	optics._release_idle = previous
	optics._keep_waterline = keep
	return true
