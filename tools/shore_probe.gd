extends RefCounted

## Opt-in. GPU counters are delayed observations, not synchronous CPU spans.
var _sea: Node
var _course: Node
var _rig: Node
var _rows := []
var _gpu := []
var _start := 0
var _physics := 0
var _steps := 0
var _compiles := 0
var _air := RID()
var _active := false
var _last_gpu_frame := -1


func start(tree: SceneTree, island: Node) -> void:
	_sea = island.get_node("Water/Sea")
	_course = island.course
	_rig = island._weather_rig
	_compiles = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)
	tree.physics_frame.connect(_begin)
	tree.process_frame.connect(_end)
	_active = true
	RenderingServer.call_on_render_thread(_profile.bind(_sea.crest_preview._sim, true))


func _profile(sim: RefCounted, enabled: bool) -> void:
	sim.profile_gpu = enabled


func stop(tree: SceneTree) -> void:
	if not _active:
		return
	_active = false
	tree.physics_frame.disconnect(_begin)
	tree.process_frame.disconnect(_end)
	RenderingServer.call_on_render_thread(_profile.bind(_sea.crest_preview._sim, false))


func _begin() -> void:
	_end()
	_start = Time.get_ticks_usec()


func _end() -> void:
	if _start:
		_physics += Time.get_ticks_usec() - _start
		_steps += 1
		_start = 0


func record(index: int, stage: String, vp: RID) -> void:
	var player: Node = _course.player_state
	var surface: ShaderMaterial = _sea._camera._surface
	var view: SubViewport = _sea._camera.optics._air_view
	var active := bool(surface.get_shader_parameter("air_active"))
	var air_gpu := -1.0
	var air_cpu := -1.0
	if view and active:
		if view.get_viewport_rid() != _air:
			_air = view.get_viewport_rid()
			RenderingServer.viewport_set_measure_render_time(_air, true)
		else:
			air_gpu = RenderingServer.viewport_get_measured_render_time_gpu(_air)
			air_cpu = RenderingServer.viewport_get_measured_render_time_cpu(_air)
	var compiles := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)
	var visible := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
	var shadow := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
	var draws := RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
	var drops: CPUParticles3D = _course.colony._view._drips
	_rows.append({"frame": index, "stage": stage, "steps": _steps, "physics_us": _physics,
			"draw_compiles": compiles - _compiles, "contact": _course.resources.touches_water(player.body),
			"depth": surface.get_shader_parameter("crest_view_depth"), "water": player.water_amount,
			"air": active, "air_width": view.size.x if view else 0, "air_gpu": air_gpu, "air_cpu": air_cpu,
			"sky": bool(surface.get_shader_parameter("outer_active")), "drops": drops.amount if drops and drops.emitting else 0,
			"sheltered": _rig._sheltered_camera == _course.camera,
			"mirror": bool(surface.get_shader_parameter("reflection_active")),
			"render_cpu": RenderingServer.viewport_get_measured_render_time_cpu(vp),
			"draws": RenderingServer.viewport_get_render_info(vp, visible, draws),
			"shadows": RenderingServer.viewport_get_render_info(vp, shadow, draws),
			"primitives": RenderingServer.viewport_get_render_info(vp, visible, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)})
	_physics = 0
	_steps = 0
	_compiles = compiles
	RenderingServer.call_on_render_thread(_read_water.bind(index))


func _read_water(index: int) -> void:
	var rd := RenderingServer.get_rendering_device()
	var frame := rd.get_captured_timestamps_frame()
	if frame == _last_gpu_frame:
		return
	_last_gpu_frame = frame
	var start := -1
	var last := -1
	var sample := {}
	for i in rd.get_captured_timestamps_count():
		var key := rd.get_captured_timestamp_name(i)
		if not key.begins_with("Water/"):
			continue
		var stamp := rd.get_captured_timestamp_gpu_time(i)
		if key == "Water/Begin":
			start = stamp
			sample = {}
		elif start >= 0:
			var name := key.trim_prefix("Water/")
			sample[name] = sample.get(name, 0.0) + (stamp - last) / 1e6
			if name == "Publish":
				sample["Total"] = (stamp - start) / 1e6
				_gpu.append.call_deferred([index, frame, sample])
				start = -1
		last = stamp


func finish(tree: SceneTree) -> bool:
	stop(tree)
	for i in range(0, _rows.size(), 64):
		print("SHORE_ROWS ", JSON.stringify(_rows.slice(i, i + 64)))
	for i in range(0, _gpu.size(), 64):
		print("SHORE_GPU ", JSON.stringify(_gpu.slice(i, i + 64)))
	return not _rows.is_empty() and not _gpu.is_empty()
