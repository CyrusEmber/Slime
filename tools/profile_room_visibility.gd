extends "res://tools/check_room_visibility.gd"
## Compare the same frozen world and native occlusion with/without room sets.
var _eye := Camera3D.new()
var _rig: Node
var _ok := true
var _closed := 0


func _run() -> void:
	if not ClassDB.class_exists(&"SlimeRoomView") or root.size != Vector2i(3840, 2160):
		push_error("Requires the 4K project renderer")
		quit(1)
		return
	_secondary.free()
	seed(2485)
	var entry := Entry.instantiate()
	var island := entry.get_node("Islet")
	island.weather_seed_override = 2485
	root.add_child(entry)
	current_scene = entry
	island.set_weather("sunset")
	island.weather.set_review_hour(14.0)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for i in 75:
		await RenderingServer.frame_post_draw
	paused = true
	_rig = island._weather_rig
	_eye.fov = island.camera.fov
	_eye.near = island.camera.near
	_eye.far = island.camera.far
	_eye.cull_mask = island.camera.cull_mask
	root.add_child(_eye)
	_eye.make_current()
	_eye.global_transform = island.camera.get_camera_transform()
	var lab := Room.at(root, _eye.global_position) as Room
	if not lab:
		push_error("Missing laboratory room")
		quit(1)
		return
	await _pair("spawn")
	var frame: Transform3D = lab._host.global_transform * lab._pose
	for pose in [["rear", Vector3(0, 1.6, 7), Vector3(0, 1.6, 12)],
			["stairs", Vector3(0, 1.6, 1.5), Vector3(0, 3, -7)],
			["outside", Vector3(0, 4, -8.6), Vector3(0, 3, -20)]]:
		_eye.look_at_from_position(frame * pose[1], frame * pose[2])
		await _pair(pose[0])
	var count := 0
	var build := 0
	var tested := false
	for host in get_nodes_in_group(Room.GROUP):
		for room in host.get_meta(Room.GROUP):
			count += 1
			build += room.build_usec
			if tested or room == lab or not island.course.colony.kingdom.is_ancestor_of(host):
				continue
			if room.bounds.size.y > 4.0 or room.bounds.size.x < 5.5:
				continue
			var local: Vector3 = room.bounds.get_center()
			local.y = room.bounds.position.y + 1.45
			var center: Vector3 = (host.global_transform * room._pose) * local
			if Room.at(root, center) != room:
				continue
			for i in 24:
				_eye.look_at_from_position(center, center + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 24.0))
				if room.closed_set(_eye).has_volume():
					await _pair("house")
					_eye.rotate_y(PI)
					await _pair("turn")
					tested = true
					break
	print("PVS_BUILD count=", count, " us=", build, " clipped=", _closed, " tested=", tested)
	_rig.visibility.enabled = false
	_ok = _ok and _closed >= 2 and tested
	_eye.free()
	paused = false
	unload_current_scene()
	for i in 6:
		await process_frame
	print("PASS_room_profile=", _ok)
	quit(0 if _ok else 1)


func _pair(label: String) -> void:
	var vp := root.get_viewport_rid()
	var base := Vector4i.ZERO
	var reference: Image
	var pvs: RefCounted = _rig.visibility
	_rig._update_shelter()
	_rig._update_local_shadows()
	for enabled in [false, true, true, false]:
		pvs.enabled = enabled
		var start := Time.get_ticks_usec()
		for i in 200:
			if enabled:
				pvs.update(root, _eye)
		var query := (Time.get_ticks_usec() - start) / 200.0
		for i in 18:
			await RenderingServer.frame_post_draw
		var times := PackedFloat32Array()
		for i in 48:
			await RenderingServer.frame_post_draw
			times.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		times.sort()
		var counts := _info(root)
		var image := root.get_texture().get_image()
		var rmse := 0.0
		if not reference:
			reference = image
			base = counts
		else:
			# Image.compute_image_metrics uses 8-bit channels. Compare normalized RMSE.
			rmse = image.compute_image_metrics(reference, false).root_mean_squared / 255.0
			if counts.z != base.z or counts.w != base.w or (not pvs.clipped and counts != base) or rmse > 0.012 or counts.x > base.x:
				_ok = false
		if pvs.clipped:
			_closed += 1
		print("PVS ", label, " enabled=", enabled, " clip=", pvs.clipped, " counts=", counts,
				" query_us=", query, " gpu_ms=", times[24], " rmse=", rmse)
