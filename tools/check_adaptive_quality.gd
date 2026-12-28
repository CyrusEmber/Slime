extends SceneTree
## Use -- --test-quality in a fresh game process. The profile lives only for this run.
const Entry := preload("res://scenes/play_test.tscn")
const Graphics := preload("res://scripts/render/game_graphics.gd")
const Quality := preload("res://scripts/render/frame_quality.gd")
const Surface := preload("res://scripts/gen/kingdom_surface.gd")
var _graphics: Graphics
var _path := ""
var _ok := true


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, correct: bool) -> void:
	print("PASS_", label, "=", correct)
	_ok = _ok and correct


func _profile(node: Node) -> void:
	if node is Graphics:
		_graphics = node
		_graphics.profile_path = _path


func _select(control: OptionButton, index: int) -> void:
	control.select(index)
	control.item_selected.emit(index)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or "--test-quality" not in args or not args[0].is_absolute_path() \
			or not DirAccess.dir_exists_absolute(args[0]) or root.size != Vector2i(3840, 2160):
		push_error("Pass a scratch directory and --test-quality with 4K output")
		quit(1)
		return
	_path = args[0].path_join("quality_test.cfg")
	if FileAccess.file_exists(_path):
		push_error("Refusing to replace an existing graphics profile")
		quit(1)
		return
	var temporal := "--temporal" in args
	var reference := "--reference" in args
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "QualityMode", Quality.Mode.TEMPORAL_AUTO if temporal else Quality.Mode.BOTH)
	if reference:
		cfg.set_value("graphics", "QualityMode", Quality.Mode.TEMPORAL if temporal else Quality.Mode.MANUAL)
	if cfg.save(_path) != OK:
		quit(1)
		return
	var original_sharpness := root.fsr_sharpness
	seed(2485)
	node_added.connect(_profile)
	var entry := Entry.instantiate()
	var island := entry.get_node("Islet")
	island.weather_seed_override = 2485
	root.add_child(entry)
	current_scene = entry
	node_added.disconnect(_profile)
	var perf := island.course.get_node("SlimePhysics/Performance") as Label
	var ui_scale := perf.get_global_transform().get_scale()
	var tick_rate := Engine.physics_ticks_per_second
	var output := root.get_visible_rect()
	var sharpness := root.fsr_sharpness
	var quality := _graphics._quality
	var fixed := "--fixed-quality" in args
	for i in 80:
		await RenderingServer.frame_post_draw
	if fixed:
		_check("locked", quality.disabled and not _graphics.policy.automatic
				and not _graphics.policy.temporal and root.scaling_3d_scale == 1.0)
		for i in 650:
			_graphics.advance(38.0)
		_check("benchmark", _graphics.policy.changes == 0 and root.msaa_3d == Viewport.MSAA_4X)
	else:
		_check("applied", not quality.disabled and _graphics.policy.automatic != reference
				and _graphics.policy.temporal == temporal)
		_check("sharpening", is_equal_approx(sharpness, Graphics.TEMPORAL_SHARPNESS if temporal else original_sharpness))
		perf.hide()
		if reference:
			RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		# No injected pressure. Stress real raster work first with a storm at the city gate.
		var city: Node3D = island.course.colony.kingdom
		var gate := city.to_global(Vector3(0, 0.85, Surface.WAYPOST.y))
		island.course.player_state.spawn("primitive", gate)
		island.camera.arrive(gate, gate + Vector3.FORWARD * 3)
		island.set_weather("rainy")
		island.weather.set_review_hour(22.0)
		_select(_graphics._shadows, 3)
		_select(_graphics._indirect, 1)
		_select(_graphics._wet_ssr, 3)
		_select(_graphics._slime_ssr, 1)
		await _trace("storm", 540)
		_check("hud_hidden_timer", reference or _graphics.policy.last_ms > 0 or _graphics.policy.changes > 0)
		perf.show()
		_select(_graphics._indirect, 0)
		_select(_graphics._shadows, 2)
		_select(_graphics._wet_ssr, 1)
		_select(_graphics._slime_ssr, 0)
		island.set_weather("sunset")
		island.course.resources.respawn()
		await _trace("return", 480)
		# Feed the policy alone while normal frame sampling is paused, but let
		# the real viewport reallocate and render after each transition.
		paused = true
		if reference:
			_check("steady_reference", _graphics.policy.level == 0 and _graphics.policy.changes == 0)
			_select(quality, Quality.Mode.TEMPORAL_AUTO if temporal else Quality.Mode.BOTH)
		_graphics.policy.forget_load()
		await _trace("injected_high", 480, 25.0)
		_check("floor", is_equal_approx(root.scaling_3d_scale, 2.0 / 3.0)
				and root.msaa_3d == Viewport.MSAA_2X and perf.get_global_transform().get_scale() == ui_scale)
		var copies := ConfigFile.new()
		_check("unchanged_profile", copies.load(_path) == OK and copies.get_value("graphics", "RenderScale") == 0
				and copies.get_value("graphics", "MSAA") == Viewport.MSAA_4X)
		await _trace("injected_low", 960, 8.0)
		_check("restore", root.msaa_3d == Viewport.MSAA_4X and root.scaling_3d_scale == (0.75 if temporal else 1.0))
		_select(_graphics._scale, 1)
		for i in 480:
			_graphics.advance(25.0)
		_check("manual", quality.selected == Quality.Mode.MANUAL and not _graphics.policy.automatic
				and is_equal_approx(root.scaling_3d_scale, 0.75) and root.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR)
		if not temporal:
			_select(quality, Quality.Mode.TEMPORAL_AUTO)
			_check("defer_cold", not _graphics.policy.temporal and copies.load(_path) == OK
					and copies.get_value("graphics", "QualityMode") == Quality.Mode.TEMPORAL_AUTO)
		else:
			_select(quality, Quality.Mode.TEMPORAL_AUTO)
			_check("resume_warm", _graphics.policy.temporal and root.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2)
		paused = false
	_check("output", Engine.physics_ticks_per_second == tick_rate and root.get_visible_rect() == output
			and root.size == Vector2i(3840, 2160))
	unload_current_scene()
	for i in 6:
		await process_frame
	_check("cleanup", root.scaling_3d_scale == 1.0 and root.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR
			and is_equal_approx(root.fsr_sharpness, original_sharpness))
	print("PASS_adaptive=", _ok)
	quit(0 if _ok else 1)


func _trace(label: String, count: int, injected := 0.0) -> void:
	var times := PackedFloat64Array()
	var steps := []
	var previous := -1
	var last := Time.get_ticks_usec()
	var peak := 0.0
	var peak_i := 0
	var post_load := 0.0
	var switch_peak := 0.0
	var switched := -30
	var rid := root.get_viewport_rid()
	for i in count:
		if injected > 0.0:
			_graphics.advance(injected)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
		var duration := (now - last) / 1000.0
		if duration > peak:
			peak = duration
			peak_i = i
		if i >= 80:
			post_load = maxf(post_load, duration)
		last = now
		times.append(gpu)
		if previous != _graphics.policy.level:
			steps.append([i, snappedf(root.scaling_3d_scale, 0.001), root.msaa_3d, snappedf(gpu, 0.01)])
			if previous >= 0:
				switched = i
			previous = _graphics.policy.level
		if i - switched < 15:
			switch_peak = maxf(switch_peak, duration)
	var first := times.slice(15, 75)
	var finish := times.slice(-60)
	times.sort()
	first.sort()
	finish.sort()
	print("ADAPT ", label, " gpu=", times[count / 2], " p95=", times[ceili(count * 0.95) - 1],
			" first=", first[30], " last=", finish[30], " peak_frame=", peak, "@", peak_i,
			" post_load=", post_load, " switch_peak=", switch_peak, " steps=", steps)
