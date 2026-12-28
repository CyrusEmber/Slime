extends SceneTree
## 4K output throughout. Warm-up peaks include potentially expensive reallocations.
## Report per-pass cost separately from realtime FPS and do not save a user profile.
const Entry := preload("res://scenes/play_test.tscn")
const Surface := preload("res://scripts/gen/kingdom_surface.gd")
const Graphics := preload("res://scripts/render/game_graphics.gd")
const VARIANTS := [
	["native", 1.0, Viewport.MSAA_4X, false],
	["aa2", 1.0, Viewport.MSAA_2X, false],
	["s875", 0.875, Viewport.MSAA_4X, false],
	["s75", 0.75, Viewport.MSAA_4X, false],
	["s67", 2.0 / 3.0, Viewport.MSAA_4X, false],
	["s75aa2", 0.75, Viewport.MSAA_2X, false],
	["t75", 0.75, Viewport.MSAA_4X, true],
	["t67", 2.0 / 3.0, Viewport.MSAA_4X, true],
]
var _ok := true
var _viewport: RID
var _history: RefCounted
var _island: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw


func _run() -> void:
	if not RenderingServer.get_rendering_device() or root.size != Vector2i(3840, 2160) \
			or not ClassDB.class_exists(&"SlimeTemporal"):
		push_error("Needs the project engine and 4K output")
		quit(1)
		return
	seed(2485)
	_viewport = root.get_viewport_rid()
	var entry := Entry.instantiate()
	_island = entry.get_node("Islet")
	_island.weather_seed_override = 2485
	root.add_child(entry)
	current_scene = entry
	RenderingServer.viewport_set_measure_render_time(_viewport, true)
	_island.set_weather("sunset")
	_island.weather.set_review_hour(17.7)
	await _frames(90)
	var camera: Camera3D = _island.camera
	var player: Node3D = _island.course.player_state
	var city: Node3D = _island.course.colony.kingdom
	var gate := city.to_global(Vector3(0, 0.85, Surface.WAYPOST.y))
	var water := Vector3(11.2, _island.course.resources.water.level - 0.2, -16.8)
	_history = ClassDB.instantiate(&"SlimeTemporal")
	_history.attach(_viewport)
	root.fsr_sharpness = Graphics.TEMPORAL_SHARPNESS
	_ok = _ok and root.scaling_3d_scale == 1.0 and root.msaa_3d == Viewport.MSAA_4X
	await _compare("spawn")
	player.water_learned = true
	player.spawn("water", water)
	camera.arrive(water, water + Vector3.FORWARD * 3.0)
	await _frames(90)
	await _compare("water")
	player.spawn("primitive", gate)
	camera.arrive(gate, gate + Vector3.FORWARD * 3.0)
	_island.set_weather("rainy")
	_island.weather.set_review_hour(22.0)
	await _frames(110)
	await _compare("town")
	await _cuts(camera)
	_history = null
	paused = false
	unload_current_scene()
	await _frames(6)
	print("PASS_scaling=", _ok)
	quit(0 if _ok else 1)


func _compare(label: String) -> void:
	paused = true
	for reverse in [false, true]:
		var rows := VARIANTS.duplicate()
		if reverse:
			rows.reverse()
		for variant in rows:
			await _sample(label, variant)
	paused = false


func _sample(label: String, row: Array) -> void:
	var peaks := PackedFloat64Array()
	var times := PackedFloat64Array()
	var begin := Time.get_ticks_usec()
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if row[3] else Viewport.SCALING_3D_MODE_BILINEAR
	root.scaling_3d_scale = row[1]
	root.msaa_3d = row[2]
	if row[3]:
		_history.invalidate()
	for i in 72:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if i < 24:
			peaks.append((now - begin) / 1000.0)
		else:
			times.append(RenderingServer.viewport_get_measured_render_time_gpu(_viewport))
		begin = now
	times.sort()
	peaks.sort()
	_ok = _ok and times[0] > 0.0 and root.size == Vector2i(3840, 2160) \
			and is_equal_approx(root.scaling_3d_scale, row[1])
	print("SCALE ", label, " ", row[0], " gpu=", times[24], " p95=", times[45],
			" peak_frame=", peaks[-1], " bytes=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))


func _cuts(camera: Camera3D) -> void:
	paused = true
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	root.scaling_3d_scale = 0.75
	_history.invalidate()
	await _frames(15)
	var resets: int = _history.get_reset_count()
	camera.global_position.x += 0.01
	await _frames(3)
	var stable: int = _history.get_reset_count()
	camera.global_position.z += 12.0
	camera.reset_physics_interpolation()
	await _frames(3)
	var jump: int = _history.get_reset_count()
	camera.rotate_y(1.5)
	camera.reset_physics_interpolation()
	await _frames(3)
	var turn: int = _history.get_reset_count()
	var second := Camera3D.new()
	root.add_child(second)
	second.fov = camera.fov
	second.global_transform = camera.global_transform
	second.make_current()
	await _frames(4)
	var switched: int = _history.get_reset_count()
	root.scaling_3d_scale = 2.0 / 3.0
	_history.invalidate()
	await _frames(4)
	var resized: int = _history.get_reset_count()
	print("TEMPORAL stable,jump,turn,cut,resize ", [resets, stable, jump, turn, switched, resized])
	_ok = _ok and resets > 0 and resets == stable and jump == stable + 1 and turn == jump + 1 \
			and switched == turn + 1 and resized == switched + 1
	second.free()
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	root.scaling_3d_scale = 1.0
