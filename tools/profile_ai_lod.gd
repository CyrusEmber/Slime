extends SceneTree

## Run in the hidden GPU runner with --fixed-fps 60. Append -- --occlusion
## for the independent collision proxy or -- --world-occlusion for generated geometry.
const Entry := preload("res://scenes/play_test.tscn")
const OWNERS := ["colony.gd", "settlement_life.gd", "settlement_watch.gd",
		"island_outpost.gd", "depths_encounters.gd", "mill_croft.gd", "croft_guard.gd"]

class Marker extends Node:
	var callback: Callable

	func _physics_process(_delta: float) -> void:
		callback.call()


var _start := 0
var _owner_start := 0
var _owner_usec := 0
var _steps: Array[int] = []
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(2485)
	var entry := Entry.instantiate()
	var island := entry.get_node("Islet")
	island.weather_seed_override = 5821
	root.add_child(entry)
	current_scene = entry
	var player: Node3D = island.course.player_state
	var city: Node3D = island.course.colony.kingdom
	var gate: Vector3 = player.body.body_center()
	var bridge := Vector3.INF
	for link in island.pcg_plan.valley.routes.bridges:
		if link.causeway:
			bridge = link.start + Vector3.UP * 0.85
			break
	if not bridge.is_finite() or DisplayServer.get_name() == "headless":
		push_error("Requires the playable causeway and a GPU")
		quit(1)
		return
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var generated := "--world-occlusion" in OS.get_cmdline_user_args()
	if not generated:
		island.weather.set_review_hour(22.0)
		player.spawn("primitive", bridge)
		island.camera.arrive(bridge, bridge + Vector3.FORWARD * 3)
	if generated:
		await _world_views(island, gate, bridge)
	elif "--occlusion" in OS.get_cmdline_user_args():
		# Isolate the historical collision experiment from production PCG occluders.
		for node in island.find_children("*", "OccluderInstance3D", true, false):
			node.hide()
		if not _add_proxy(city):
			quit(1)
			return
		for at: Vector3 in [gate, bridge]:
			player.spawn("primitive", at)
			island.camera.arrive(at, at + Vector3.FORWARD * 3)
			for frame in 100:
				await process_frame
			for enabled: bool in [false, true, true, false]:
				root.use_occlusion_culling = enabled
				for frame in 18:
					await process_frame
				await _sample(at, 75, false)
		root.use_occlusion_culling = false
	else:
		for tick in 130:
			await physics_frame
		_instrument()
		for at: Vector3 in [bridge, gate, gate, bridge]:
			player.spawn("primitive", at)
			island.camera.arrive(at, at + Vector3.FORWARD * 3)
			for tick in 65:
				await physics_frame
			await _sample(at, 150, true)
	print("DEVICE ", RenderingServer.get_video_adapter_name(), " ", root.size)
	unload_current_scene()
	for frame in 4:
		await process_frame
	quit(1 if _failed else 0)


func _world_views(island: Node3D, gate: Vector3, bridge: Vector3) -> void:
	root.use_occlusion_culling = false
	island.set_weather("sunset")
	island.weather.set_review_hour(14.0)
	for n in 80:
		await process_frame
	var dense: Node3D
	for grove in island.find_children("ForestHLOD", "Node3D", true, false):
		if not dense or grove._poses.size() > dense._poses.size():
			dense = grove
	var triangles := {}
	for node in island.find_children("*", "OccluderInstance3D", true, false):
		triangles[node.name] = triangles.get(node.name, 0) + node.occluder.indices.size() / 3
	if not dense or not triangles.has(&"MountainOcclusion") or not triangles.has(&"BuildingOcclusion"):
		push_error("Missing forest or generated occluders")
		_failed = true
		return
	print("NODES ", triangles)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var focus: Vector3 = dense.global_transform * dense._centers[0]
	var starts := [gate + Vector3(5, 4, 11), focus + Vector3(32, 21, 48),
			focus + Vector3(5, 1, 13), bridge + Vector3(0, 2, 3)]
	var town := gate + Vector3(0, 1, -8)
	var targets := [town, focus, focus - Vector3.UP * 2, town]
	var field = island.pcg_plan.valley.field
	var ridge := Vector3(-384, field.height(Vector2(-384, 157)) + 2, 157)
	starts.append_array([ridge, gate + Vector3(-5, 1, -10)])
	targets.append_array([ridge + Vector3(0, 2, 32), gate + Vector3(-14, 1, -11)])
	for n in 24:
		await process_frame
	for k in starts.size():
		camera.look_at_from_position(starts[k], targets[k], Vector3.UP)
		for n in 50:
			await process_frame
		for enabled: bool in [false, true, true, false]:
			root.use_occlusion_culling = enabled
			for n in 12:
				await process_frame
			await _sample(starts[k], 60, false)
	camera.queue_free()


## Preserve callback order. Markers bracket whole owner callbacks, including
## non-AI work in the colony. They do not measure animation or rendering.
func _instrument() -> void:
	var nodes := root.find_children("*", "Node", true, false).filter(
			func(node): return node.is_physics_processing())
	nodes.sort_custom(func(a, b):
		if a.process_physics_priority == b.process_physics_priority:
			return b.is_greater_than(a)
		return a.process_physics_priority < b.process_physics_priority)
	var priority := -20000
	for node in nodes:
		priority += 3
		node.process_physics_priority = priority
		if node.get_script() and node.get_script().resource_path.get_file() in OWNERS:
			_marker(priority - 1, func(): _owner_start = Time.get_ticks_usec())
			_marker(priority + 1, func(): _owner_usec += Time.get_ticks_usec() - _owner_start)
	physics_frame.connect(_begin)
	process_frame.connect(_finish)


func _marker(priority: int, callback: Callable) -> void:
	var marker := Marker.new()
	marker.process_physics_priority = priority
	marker.callback = callback
	root.add_child(marker)


func _begin() -> void:
	_finish()
	_start = Time.get_ticks_usec()


func _finish() -> void:
	if _start:
		_steps.append(Time.get_ticks_usec() - _start)
		_start = 0


func _sample(at: Vector3, frames: int, physics: bool) -> void:
	await process_frame
	_steps.clear()
	_owner_usec = 0
	var rid := root.get_viewport_rid()
	var cpu: Array[float] = []
	var gpu: Array[float] = []
	var times: Array[float] = []
	var draws := 0.0
	var primitives := 0.0
	var previous := Time.get_ticks_usec()
	for frame in frames:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - previous) * 0.001)
		previous = now
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	cpu.sort()
	gpu.sort()
	times.sort()
	var mid := frames >> 1
	print("DATA at=", at, " occlusion=", root.use_occlusion_culling, " median_frame_ms=", times[mid],
			" render_cpu_ms=", cpu[mid], " gpu_ms=", gpu[mid], " draws=", draws / frames,
			" primitives=", primitives / frames)
	if gpu[mid] <= 0 or (physics and (_owner_usec <= 0 or _steps.size() != frames)):
		push_error("Missing GPU measurements or inconsistent fixed steps")
		_failed = true
	elif physics:
		_steps.sort()
		print("TIME owner_ms=", _owner_usec * 0.001 / frames,
				" step_ms=", _steps.reduce(func(a, b): return a + b, 0) * 0.001 / frames,
				" p95_ms=", _steps[floori(frames * 0.95)] * 0.001)


## Test only. Large collision faces need visual validation before production use.
func _add_proxy(city: Node3D) -> bool:
	var faces := PackedVector3Array()
	for body in city.get_children():
		if not body is StaticBody3D:
			continue
		for shape in body.get_children():
			if not shape is CollisionShape3D or not shape.shape is ConcavePolygonShape3D:
				continue
			var triangles: PackedVector3Array = city.global_transform.affine_inverse() * shape.global_transform * shape.shape.get_faces()
			for n in range(0, triangles.size(), 3):
				var a := triangles[n + 1] - triangles[n]
				var b := triangles[n + 2] - triangles[n]
				if a.cross(b).length() > 4.0:
					faces.append_array(triangles.slice(n, n + 3))
	if faces.is_empty():
		push_error("No large city faces")
		return false
	var proxy := OccluderInstance3D.new()
	var mesh := ArrayOccluder3D.new()
	var indices := PackedInt32Array()
	for n in faces.size():
		indices.append(n)
	mesh.set_arrays(faces, indices)
	proxy.occluder = mesh
	city.add_child(proxy)
	print("NODES proxy_triangles=", faces.size() / 3)
	return true
