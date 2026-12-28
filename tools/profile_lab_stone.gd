extends SceneTree
## Same seed, camera parameters and production 4K target as the spawn control.
## Read back pixels only outside the timing windows. Track mortar in world
## space instead of subtracting two moving high-frequency screen images.
const Room := preload("res://scripts/render/room_openings.gd")
const Stone := preload("res://scripts/render/lab_stone.gd")
const Entry := preload("res://scenes/play_test.tscn")
const SAMPLES := 72
const MARKS := [Vector3(0, 0.020, 9.28), Vector3(-6.0 / 11, 0.020, 8.6), Vector3(6.0 / 11, 0.020, 8.6)]
var _ok := true
var _maps: Stone
var _eye: Camera3D
var _rig: Node
var _room: Transform3D
var _lights: Array[Node]
var _energies := PackedFloat32Array()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if root.size != Vector2i(3840, 2160) or not RenderingServer.get_rendering_device():
		push_error("Requires a 4K renderer")
		quit(1)
		return
	# Only the comparison process loads the second reference atlas.
	OS.set_environment("SLIME_STONE_RESPONSE", "1")
	seed(2485)
	var entry := Entry.instantiate()
	var island := entry.get_node("Islet")
	island.weather_seed_override = 2485
	root.add_child(entry)
	current_scene = entry
	island.set_weather("sunset")
	island.weather.set_review_hour(17.7)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for i in 90:
		await RenderingServer.frame_post_draw
	var room := Room.at(root, island.camera.global_position)
	if not room or not room._host.has_meta(Stone.KEY):
		push_error("Missing laboratory material")
		quit(1)
		return
	_maps = room._host.get_meta(Stone.KEY)
	_room = room._host.global_transform * room._pose
	_lights = room._host.find_children("*", "OmniLight3D", true, false)
	for light in _lights:
		_energies.append(light.light_energy)
	paused = true
	_eye = island.camera
	_rig = island._weather_rig
	_rig._update_shelter()
	_rig._update_local_shadows()
	_ok = _ok and _rig._sheltered_camera == _eye and is_equal_approx(root.scaling_3d_scale, 1.0)
	if "--motion" in OS.get_cmdline_user_args():
		await _motion()
	else:
		await _compare("spawn")
		_move(0.5)
		await _compare("joints")
	paused = false
	unload_current_scene()
	for i in 6:
		await process_frame
	print("PASS_stone_profile=", _ok)
	quit(0 if _ok else 1)


func _compare(view: String) -> void:
	var vp := root.get_viewport_rid()
	var reference: Image
	for mode in [0, 1, 2, 2, 1, 0]:
		_maps.select(mode)
		for i in 28:
			await RenderingServer.frame_post_draw
		var times := PackedFloat32Array()
		for i in SAMPLES:
			await RenderingServer.frame_post_draw
			times.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		times.sort()
		var image := root.get_texture().get_image().get_region(Rect2i(480, 400, 2880, 1600))
		if not reference:
			reference = image
		var rmse := float(image.compute_image_metrics(reference, false).root_mean_squared) / 255.0
		_ok = _ok and _maps.mode == mode and times[36] > 0 and rmse < 0.012
		print("STONE ", view, " mode=", _maps.mode, " ms=", times[36], " p95=", times[68], " rmse=", rmse)


func _move(u: float) -> void:
	var angle := sin(TAU * u)
	var offset := Vector3(-0.6 + 1.2 * u, 1.7, 10.85 + 0.23 * angle)
	var aim := Vector3(-0.48 + 0.96 * u, 0, 8.65 + 0.22 * angle)
	_eye.look_at_from_position(_room * offset, _room * aim)
	_rig._update_shelter()
	_rig._update_local_shadows()
	_ok = _ok and _rig._sheltered_camera == _eye


func _measure(image: Image) -> PackedFloat32Array:
	var levels := PackedFloat32Array()
	for joint: Vector3 in MARKS:
		for z in [-0.006, 0.0, 0.006]:
			for x in [-0.012, 0.0, 0.012]:
				var point := _room * (joint + Vector3(x, 0, z))
				var pixel := Vector2i(_eye.unproject_position(point))
				if not Rect2i(1, 1, 3838, 2158).has_point(pixel):
					_ok = false
					levels.append(0.0)
					continue
				var level := 0.0
				for dx in range(-1, 2):
					for dy in range(-1, 2):
						level += image.get_pixel(pixel.x + dx, pixel.y + dy).get_luminance()
				levels.append(level * 255.0 / 9.0)
	return levels


func _motion() -> void:
	_ok = _ok and not _lights.is_empty()
	# Fourth pass loses each atlas while moving through the same path.
	var control_p95 := 0.0
	var control_max := 0.0
	for mode in [0, 1, 2, 3]:
		_maps.select(mode % 3)
		_move(0)
		for i in 30:
			await RenderingServer.frame_post_draw
		var changes := PackedFloat32Array()
		var last := PackedFloat32Array()
		var highest := 0.0
		for i in 120:
			var u := i / 119.0
			_move(u)
			for k in _lights.size():
				_lights[k].light_energy = _energies[k] * (1.0 + 0.24 * sin(TAU * u))
			if mode == 3:
				if i == 40 and _maps.response:
					_maps.response.emit_changed()
				if i == 80 and _maps.minerals:
					_maps.minerals.emit_changed()
				_ok = _ok and _maps.mode == i / 40
			else:
				_ok = _ok and _maps.mode == mode
			await RenderingServer.frame_post_draw
			var levels := _measure(root.get_texture().get_image())
			_ok = _ok and levels.size() == 27
			for k in levels.size():
				highest = maxf(highest, levels[k])
				if not last.is_empty():
					changes.append(absf(levels[k] - last[k]))
			last = levels
		changes.sort()
		var p95 := changes[floori(changes.size() * 0.95)]
		print("JOINTS mode=", mode, " samples=", changes.size(), " p95=", p95,
				" max_step=", changes[-1], " peak=", highest)
		_ok = _ok and changes.size() == 119 * 27 and highest > 5.0 and changes[-1] < 32.0
		if mode == 0:
			control_p95 = p95
			control_max = changes[-1]
		else:
			_ok = _ok and p95 <= control_p95 + 1.0 and changes[-1] <= control_max + 4.0
