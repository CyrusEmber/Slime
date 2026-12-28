extends SceneTree

const Budget := preload("res://scripts/activity/particles.gd")
const Burst := preload("res://scripts/slime_forms/impact_burst.gd")
var _ok := true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if root.size != Vector2i(3840, 2160) or not RenderingServer.get_rendering_device():
		push_error("Requires a 4K renderer")
		quit(1)
		return
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	seed(2485)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.weather_seed_override = 2485
	root.add_child(entry)
	current_scene = entry
	for i in 72:
		await RenderingServer.frame_post_draw
	var weather: Node = island.weather
	var player: Node = island.course.player_state
	var feedback: Node = island.course.resources.feedback
	var city: Node3D = island.course.colony.kingdom
	var start := city.global_position + Vector3(1.7, 1.0, 15.0)
	player.spawn("fire", start)
	island.camera.arrive(start, city.global_position)
	weather.set_review_hour(14)
	if not weather.change({}, 0.0, "storm"):
		push_error("storm missing")
		quit(1)
		return
	var flames: Node3D = player.body.get_node("Flames")
	flames.intensity = 0.95
	for i in 75:
		await RenderingServer.frame_post_draw
	var budget: Budget = island.activity.particles
	var normal := budget.limit
	var cap := 16384
	var field: Node = weather.precipitation
	for preset in ["storm", "sleet", "blizzard"]:
		if not weather.change({}, 0.0, preset):
			_ok = false
			break
		for i in 24:
			await RenderingServer.frame_post_draw
		var at: Vector3 = player.body.body_center() + Vector3(0.2, 0.15, -0.3)
		var reserved := budget.protected
		feedback.show_impact(&"counter", at, Vector3(0.7, 0.55, 0.30).normalized(), 1.0)
		var flash := feedback.get_child(-1) as Burst
		_ok = _ok and flash._glint.light_energy > 0.0 and budget.protected == reserved + 7
		paused = true
		var phase: float = weather.state.rain_time
		_ok = _ok and budget.used == budget.requested
		var impacts: int = field._impacts.ray_count
		for slots in [65536, cap, cap, 65536]:
			budget.configure(slots)
			var rain: int = field._rain.multimesh.visible_instance_count
			var snow: int = field._snow.multimesh.visible_instance_count
			var near_count: int = field._impacts.multimesh.visible_instance_count
			if preset == "sleet":
				_ok = _ok and mini(rain, snow) >= 4000 and near_count > 0
			else:
				_ok = _ok and rain + snow == field.PARTICLES
			_ok = _ok and budget.used <= slots and flash._drops.visible_instance_count == 7
			_ok = _ok and flames._volume.visible and flames._sparks.visible
			var times := PackedFloat32Array()
			var vp := root.get_viewport_rid()
			for i in 28:
				await RenderingServer.frame_post_draw
			for i in 72:
				await RenderingServer.frame_post_draw
				times.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
			times.sort()
			_ok = _ok and times[36] > 0 and weather.state.rain_time == phase
			_ok = _ok and impacts == field._impacts.ray_count
			var primitives := RenderingServer.viewport_get_render_info(vp,
					RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
					RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
			print("PARTICLES ", preset, " cap=", slots, " rain=", rain, " snow=", snow,
					" contacts=", near_count, " total=", budget.used, " prim=", primitives,
					" gpu=", times[36], " p95=", times[68])
		# The hit and flame body survive deliberately extreme pressure.
		budget.configure(64)
		_ok = _ok and flash._drops.visible_instance_count == 7 and flames._volume.visible
		_ok = _ok and budget.used <= 64
		budget.configure(normal)
		paused = false
		var elapsed := 0
		while is_instance_valid(flash) and elapsed < 48:
			await RenderingServer.frame_post_draw
			elapsed += 1
		_ok = _ok and not is_instance_valid(flash) and budget.protected == reserved
		print("RECOVER ", preset, " frames=", elapsed, " ", budget.metrics())
	_ok = _ok and budget.reused >= 2
	unload_current_scene()
	for i in 5:
		await process_frame
	_ok = _ok and budget.used == 0
	print("PASS_particles=", _ok)
	quit(0 if _ok else 1)
