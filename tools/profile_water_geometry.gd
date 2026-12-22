extends "res://tools/measure_island_water.gd"

## Experimental index updates for a rotating camera. No changes to the game mesh.
## Run through capture.py --fixed-fps 60 with a fresh label and optional --deep.

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_valid_filename() or args[0] in ["", ".", ".."]:
		quit(1)
		return
	seed(2485)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.weather_preset = "sunset"
	root.add_child(entry)
	current_scene = entry
	var sea := island.get_node("Water/Sea")
	for frame in 180:
		await process_frame
		if sea.crest_preview.ready and sea._camera:
			break
	if not sea.crest_preview.ready or not sea._camera:
		quit(1)
		return
	island.set_weather("sunset")
	island.weather.set_review_hour(14.0)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 62.0
	camera.near = island.camera.near
	camera.make_current()
	var level: float = sea.contacts.level
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var tiles := TrialMesh.new()
	tiles.camera = camera
	tiles.build(sea.crest_preview.renderer)
	sea._tiles = tiles
	var deep := args.has("--deep")
	var eye := Vector3(26, level - 3.6 if deep else level + 2.4, -46)
	var view := Vector3(0.47, 0.29, 0.38) if deep else Vector3(0.2, -0.16, -1.0)
	camera.look_at_from_position(eye, eye + view)
	for frame in 60:
		await process_frame
	var modes := ["base", "frustum", "detail", "both"]
	var samples := {}
	for mode in modes:
		samples[mode] = {"gpu": [], "cpu": [], "rejected": [], "coarse": []}
	for batch in 4:
		for mode in modes:
			tiles.frustum_enabled = mode in ["frustum", "both"]
			tiles.detail_enabled = mode in ["detail", "both"]
			for frame in 40:
				camera.look_at(eye + view.rotated(Vector3.UP, 0.52 * sin(TAU * frame / 40.0)))
				await process_frame
				if frame >= 10:
					var ms := RenderingServer.viewport_get_measured_render_time_gpu(viewport)
					if not is_finite(ms) or ms <= 0.0:
						quit(1)
						return
					samples[mode].gpu.append(ms)
					samples[mode].cpu.append(tiles.last_us)
					samples[mode].rejected.append(tiles.rejected)
					samples[mode].coarse.append(tiles.simplified)
		modes.reverse()
	if samples.frustum.rejected.max() == 0 or (not deep and samples.detail.coarse.max() == 0):
		push_error("Camera did not exercise patch selection")
		quit(1)
		return
	for mode in modes:
		var row: Dictionary = samples[mode]
		for k in row:
			row[k] = _series(row[k])
		print("MESH ", mode, " GPU ", row.gpu.p50, " ", row.gpu.p95,
				" CPU us ", row.cpu.p50, " ", row.cpu.p95, " hidden ", row.rejected.mean,
				" reduced ", row.coarse.mean)
	var ok := _save_run(args[0], {"kind": "water_mesh", "deep": deep,
			"resolution": [root.size.x, root.size.y], "modes": samples})
	quit(int(not ok))


class TrialMesh extends "res://scripts/environment/crest_mesh.gd":
	const TURN_PAD := 0.16
	const MOVE_PAD := 0.5
	var camera: Camera3D
	var frustum_enabled := true
	var detail_enabled := true
	var rejected := 0
	var simplified := 0
	var last_us := 0
	var _density := 0
	var _states := PackedByteArray()
	var _coarse := {}
	var _zero := {}
	var _view := []
	var _last_eye := Vector3.ZERO
	var _last_rotation := Quaternion.IDENTITY
	var _index_data := PackedByteArray()

	func build(renderer: Dictionary) -> ArrayMesh:
		super.build(renderer)
		_density = roundi(renderer._Resolution * 0.25 / renderer._GeometryDownSampleFactor)
		_states.resize(_ends.size())
		if _vertices.size() > 65536:
			_index_data = _indices.to_byte_array()
		return _full


	func visible_mesh(eye: Vector3, scale: float, margin: Vector3, distance: float) -> ArrayMesh:
		if is_inf(distance):
			update_view(camera.global_position - eye, scale, margin)
		return super.visible_mesh(eye, scale, margin, distance)


	static func outside_view(center: Vector3, half_size: Vector3, planes: Array[Plane]) -> bool:
		for plane in planes:
			if plane.distance_to(center) > plane.normal.abs().dot(half_size):
				return true
		return false


	# Keep a full-resolution border including the extended horizon skirt. Map
	# alternating interior vertices onto the next grid and drop collapsed faces.
	func _coarse_indices(tile: int, start: int, end: int) -> PackedByteArray:
		if _coarse.has(tile):
			return _coarse[tile]
		var base := _indices[start + 3]
		var stride := _indices[start] - base - 1
		var columns := stride - 1
		var rows := (end - start) / (6 * columns)
		var reduced := PackedInt32Array()
		for index in range(start, end):
			var local := _indices[index] - base
			var x := local % stride
			var y := local / stride
			if x > 1 and y > 1 and x < columns - 1 and y < rows - 1:
				local -= (x & 1) + (y & 1) * stride
			reduced.append(base + local)
		var bytes := reduced.to_byte_array()
		_coarse[tile] = bytes
		return bytes


	func update_view(origin: Vector3, scale: float, margin: Vector3) -> void:
		var start_us := Time.get_ticks_usec()
		last_us = 0
		if _index_data.is_empty():
			return
		var pose := camera.get_camera_transform()
		var projection := camera.get_camera_projection()
		var height := camera.get_viewport().get_visible_rect().size.y
		var eye := pose.origin - origin
		var key := [projection, height, scale, margin, frustum_enabled, detail_enabled]
		var rotation := pose.basis.get_rotation_quaternion()
		if _view == key and eye.distance_to(_last_eye) < MOVE_PAD and rotation.angle_to(_last_rotation) < TURN_PAD:
			last_us = Time.get_ticks_usec() - start_us
			return
		_view = key
		_last_eye = eye
		_last_rotation = rotation
		rejected = 0
		simplified = 0
		var planes := camera.get_frustum()
		var focal := 0.5 * height * projection.y.y
		var start := 0
		for i in _bounds.size():
			var end := _ends[i]
			var box := _bounds[i]
			var center := box.get_center() * scale
			var half_size := box.size * (scale * 0.5) + margin
			# In camera space the furthest corner moves by at most radius * angle.
			# Pad the frustum and the projected error until the next refresh.
			var pad := MOVE_PAD + TURN_PAD * ((center - eye).length() + half_size.length())
			var state := 0
			if frustum_enabled and outside_view(center + origin, half_size + Vector3.ONE * pad, planes):
				state = 1
				rejected += 1
			elif detail_enabled and i > 0 and camera.projection == Camera3D.PROJECTION_PERSPECTIVE:
				var nearest := (center - eye).dot(-pose.basis.z) - pose.basis.z.abs().dot(half_size) - pad
				var pitch := scale * float(1 << ((i - 1) / 12)) / _density
				# Project a grid step along the viewing direction at grazing angles.
				if nearest > 96.0 and focal * pitch * (absf(eye.y) + margin.y + MOVE_PAD) < 0.5 * nearest * nearest:
					state = 2
					simplified += 1
			if _states[i] != state:
				var bytes: PackedByteArray
				if state == 1:
					if not _zero.has(end - start):
						bytes.resize((end - start) * 4)
						_zero[end - start] = bytes
					bytes = _zero[end - start]
				elif state == 2:
					bytes = _coarse_indices(i, start, end)
				else:
					bytes = _index_data.slice(start * 4, end * 4)
				RenderingServer.mesh_surface_update_index_region(_full.get_rid(), 0, start * 4, bytes)
				_states[i] = state
			start = end
		last_us = Time.get_ticks_usec() - start_us
