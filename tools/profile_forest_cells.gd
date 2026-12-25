extends SceneTree

## Run the four forest batch policies through the same ForestHLOD selector.
const Entry := preload("res://scenes/play_test.tscn")
const Forest := preload("res://scripts/pcg/forest_hlod.gd")
const MODES := ["base", "fixed32", "fixed16", "adaptive"]
const STEPS := 60
var _sun: DirectionalLight3D
var _sources: Array[Forest] = []
var _active: Array[Forest] = []
var _camera: Camera3D
var _failed := false
var _total := 0
var _deep := 0
var _dense := 0


class Partition extends Forest:
	var keys := []

	func _key(tree: int, level: int, part: int) -> Array:
		return [_parts[tree][level][part], keys[level][tree]]

	func select_detail(view: Transform3D, scale: float, ortho := false, edge := 0.0) -> void:
		super.select_detail(view, scale, ortho, edge)
		# An all-LOD0 cell must still use the requested spatial partition.
		if _local.visible:
			_local.hide()
			show()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(2485)
	var entry := Entry.instantiate()
	var island := entry.get_node("Islet")
	island.weather_seed_override = 5821
	root.add_child(entry)
	current_scene = entry
	island.set_weather("sunset")
	island.weather.set_review_hour(14.0)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for n in 8:
		await process_frame
	_sun = island._weather_rig._sun
	print("INFO ", root.size, " ", RenderingServer.get_current_rendering_method(),
			" distance=", _sun.directional_shadow_max_distance, " mode=", _sun.directional_shadow_mode,
			" split=", _sun.directional_shadow_split_1, " fade=", _sun.directional_shadow_fade_start)
	if not _sun.shadow_enabled or _sun.directional_shadow_mode != DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS \
			or not is_equal_approx(_sun.directional_shadow_max_distance, 30.0):
		push_error("Expected Balanced shadows")
		quit(1)
		return
	var capacity: int = ProjectSettings.get_setting("rendering/limits/global_shader_variables/buffer_size")
	print("INFO capacity=", capacity)
	if capacity < 262144:
		push_error("Run with the isolated forest launcher")
		quit(1)
		return
	_camera = Camera3D.new()
	root.add_child(_camera)
	_camera.make_current()
	var field = island.pcg_plan.valley.field
	var views := [
		["dense", Vector2(-106, 194), Vector2(-98, 191), Vector2(-89, 182), 2.2, 0.0],
		["edge", Vector2(-129, 171), Vector2(-121, 172), Vector2(-103, 178), 2.8, 0.1],
		["summit", Vector2(-375, 204), Vector2(-368, 205), Vector2(-273, 187), 4.5, -0.30],
		["road", Vector2(-178, 188), Vector2(-187, 188), Vector2(-198, 185), 2.1, 0.0],
	]
	var paths := []
	for view in views:
		var path: Array[Transform3D] = []
		for i in range(STEPS + 1):
			var t := float(i) / STEPS
			var p: Vector2 = view[1].lerp(view[2], t)
			var axis: Vector2 = p.direction_to(view[3]).rotated(0.34 * (t - 0.5))
			var eye := Vector3(p.x, field.height(p) + view[4], p.y)
			var direction := Vector3(axis.x, view[5], axis.y)
			path.append(Transform3D(Basis.looking_at(direction, Vector3.UP), eye))
		paths.append(path)
	_camera.transform = paths[0][0]
	for n in 300:
		await process_frame
	paused = true
	for source in island.find_children("ForestHLOD", "Node3D", true, false):
		if not source is Forest or not "/Cover/ForestHLOD" in str(source.get_path()):
			continue
		_sources.append(source)
		_total += source._poses.size()
		source.hide()
		source._local.hide()
		if source._poses.size() >= Forest.DENSE:
			_dense += 1
			for count in source._capacity.slice(0, 4):
				if count >= 20:
					_deep += 1
	print("INFO cells=", _sources.size(), " trees=", _total, " dense=", _dense, " deep=", _deep)
	if not _deep or _total == 0:
		push_error("Missing dense forest")
		quit(1)
		return
	print("COLUMNS view pass mode state render_cpu_ms gpu_ms draws main_primitives shadow_primitives update_ms update_p95_ms")
	for k in views.size():
		var name: String = views[k][0]
		var path: Array = paths[k]
		print("INFO ", name, " ", path.front().origin, " ", path.back().origin)
		var signature := []
		var end_levels := []
		for cycle in 4:
			for index in [0, 1, 3, 2]:
				var mode: int = (cycle + index) % 4
				_build(mode)
				_camera.transform = path[0]
				_update()
				for n in 28:
					await process_frame
				var levels := _check()
				if signature.is_empty():
					signature = levels
				elif signature != levels:
					_failed = true
				await _sample(name, cycle, mode, path, false)
				await _sample(name, cycle, mode, path, true)
				var final_levels := _check()
				if end_levels.is_empty():
					end_levels = final_levels
				elif end_levels != final_levels:
					_failed = true
				if cycle == 0:
					var batches := 0
					for f in _active:
						batches += f._batches.size()
					print("INFO batches ", name, " ", MODES[mode], " ", batches)
				_clear()
		if "--capture" in OS.get_cmdline_user_args():
			for mode in 4:
				_build(mode)
				await _capture(k, mode, path)
				_clear()
	_camera.queue_free()
	unload_current_scene()
	for n in 5:
		await process_frame
	if _failed:
		push_error("Invalid timing or mismatched tree assignments")
	quit(1 if _failed else 0)


func _build(mode: int) -> void:
	for source in _sources:
		var f: Forest = Forest.new() if mode == 0 else Partition.new()
		f._poses = source._poses
		f._centers = source._centers
		f._heights = source._heights
		f._parts = source._parts
		f._bark = source._bark
		f._foliage = source._foliage
		f._local = source._local
		f._zones = source._zones
		f._capacity = source._capacity.duplicate()
		f._levels.resize(f._poses.size())
		f._levels.fill(-1)
		for slots: PackedInt32Array in f._slots:
			slots.resize(f._poses.size())
		if mode:
			_partition(f as Partition, source, mode)
		source.get_parent().add_child(f)
		f.transform = source.transform
		f.set_process(false)
		_active.append(f)


func _partition(f: Partition, source: Forest, mode: int) -> void:
	# IDs 0..3 address quadrants, 4..19 address 16 m squares. -1 is the parent.
	f._capacity.resize(20)
	f._capacity.fill(0)
	for level in 5:
		var zones := PackedInt32Array()
		for pose in f._poses:
			var p := pose.origin
			var x := clampi(floori(p.x / 16.0), 0, 3)
			var z := clampi(floori(p.z / 16.0), 0, 3)
			var half_cell := (x >> 1) + (z >> 1) * 2
			var small := 4 + x + 4 * z
			if level == 0:
				f._capacity[half_cell] += 1
				f._capacity[small] += 1
			var zone := -1
			if mode == 1:
				zone = half_cell
			elif mode == 2:
				zone = small
			elif level < 3 and f._poses.size() >= Forest.DENSE:
				zone = small if level < 2 and source._capacity[half_cell] >= 20 else half_cell
			zones.append(zone)
		f.keys.append(zones)


func _clear() -> void:
	for f in _active:
		f._local.hide()
		f.free()
	_active.clear()


func _update() -> float:
	var start := Time.get_ticks_usec()
	for f in _active:
		f._process(0.0)
	return (Time.get_ticks_usec() - start) * 0.001


func _check() -> Array:
	var levels := []
	var count := 0
	for f in _active:
		levels.append(f._levels.duplicate())
		if f.visible == f._local.visible:
			_failed = true
		var group: Node3D = f if f.visible else f._local
		for node in group.get_children():
			if node is MultiMeshInstance3D and node.visible:
				var mm: MultiMesh = node.multimesh
				count += mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
	if count != 2 * _total:
		_failed = true
	return levels


func _sample(label: String, cycle: int, mode: int, path: Array, moving: bool) -> void:
	var rid := root.get_viewport_rid()
	var cpu := []
	var gpu := []
	var update := []
	var draws := 0.0
	var main := 0.0
	var shadow := 0.0
	var samples := STEPS if moving else 25
	for i in samples:
		if moving:
			_camera.transform = path[i + 1]
		update.append(_update())
		await process_frame
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		main += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
				RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		shadow += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
				RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	cpu.sort()
	gpu.sort()
	update.sort()
	var mid := samples >> 1
	if cpu[mid] <= 0 or gpu[mid] <= 0 or main <= 0:
		_failed = true
	print("DATA %s %d %s %s %.3f %.3f %.2f %.0f %.0f %.3f %.3f" % [label, cycle, MODES[mode],
			"moving" if moving else "still", cpu[mid], gpu[mid], draws / samples, main / samples,
			shadow / samples, update[mid], update[ceili(samples * 0.95) - 1]])


func _capture(k: int, mode: int, path: Array) -> void:
	for i in STEPS:
		_camera.transform = path[i]
		_update()
		for n in (20 if not i else 1):
			await process_frame
		if i % 6:
			continue
		await RenderingServer.frame_post_draw
		var output := OS.get_environment("TMP").path_join("v%d-%03d.rgba" % [mode + 1, k * 10 + i / 6])
		var shot := root.get_texture().get_image()
		shot.convert(Image.FORMAT_RGBA8)
		var file := FileAccess.open(output, FileAccess.WRITE)
		file.store_buffer(shot.get_data())
		file.close()
