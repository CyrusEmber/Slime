extends SceneTree
## Playable 4K route. GPU timestamps belong to the completed frame, not the CPU tick.

const FRAMES := 120
const DEPTH := "Render Depth Pre-Pass"
const OPAQUE := "Render Opaque Pass"
const CAMERAS := {
	"spawn": Vector3(-218.085, 1.659, 78.592),
	"edge": Vector3(-132.857, 4.361, 169.971),
	"dense": Vector3(-106.640, 2.992, 194.454),
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rd := RenderingServer.get_rendering_device()
	if not rd or root.size != Vector2i(3840, 2160):
		quit(1)
		return
	print("DEVICE ", RenderingServer.get_video_adapter_name(), " ", root.size)
	seed(2485)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.weather_seed_override = 5821
	root.add_child(entry)
	current_scene = entry
	island.weather.set_review_hour(10.0)
	for tick in 150:
		await RenderingServer.frame_post_draw
	var sim = island.get_node("Water/Sea").crest_preview._sim
	if not sim or sim.config.slices != 9 or sim.config.layers[sim.Data.WAVES].size_px != 384:
		push_error("Expected Island water, 9 cascades at 384")
		quit(1)
		return
	for key in [0, sim.Data.DYNAMIC, sim.Data.WAVES, sim.BEACH_INPUT, sim.BEACH_BLEND]:
		if not sim._field_pipelines.has(key):
			push_error("Missing specialized field pipeline %d" % key)
			quit(1)
			return
	sim.profile_gpu_total = true
	for site in ["spawn", "edge", "dense"]:
		if site != "spawn":
			var point := Vector2(-129, 171) if site == "edge" else Vector2(-106, 194)
			var at := Vector3(point.x, island.pcg_plan.valley.field.height(point) + 0.85, point.y)
			island.course.player_state.spawn("primitive", at)
			island.camera.arrive(at, at + (Vector3(26, 0, 7) if site == "edge" else Vector3(17, 0, -12)))
		# Flush timestamps from the previous view, including the warm-up without water markers.
		for tick in (12 if site == "spawn" else 90):
			await RenderingServer.frame_post_draw
		if not await _sample(rd, site):
			push_error("Incomplete GPU route at " + site)
			quit(1)
			return
	print("PASS_GPU_ROUTE=true")
	quit()


func _sample(rd: RenderingDevice, site: String) -> bool:
	var totals: Array[float] = []
	var sums := Vector3.ZERO
	var previous := -1
	var camera := root.get_camera_3d()
	print("CAMERA ", site, " ", camera.global_position)
	for tick in FRAMES:
		await RenderingServer.frame_post_draw
		if camera != root.get_camera_3d() or camera.global_position.distance_to(CAMERAS[site]) > 1.0:
			return false
		var frame := rd.get_captured_timestamps_frame()
		var count := rd.get_captured_timestamps_count()
		if frame <= previous or count < 2 or root.msaa_3d != Viewport.MSAA_4X or root.scaling_3d_scale != 1.0:
			return false
		previous = frame
		var start := -1
		var times := Vector3.ZERO
		for j in count:
			var label := rd.get_captured_timestamp_name(j)
			var stamp := rd.get_captured_timestamp_gpu_time(j)
			if label == "Water/Begin":
				if start >= 0:
					return false
				start = stamp
			elif label == "Water/Publish":
				if start < 0 or stamp <= start:
					return false
				times.x += (stamp - start) * 0.000001
				start = -1
			elif label == DEPTH or label == OPAQUE:
				if j + 1 >= count:
					return false
				var duration := rd.get_captured_timestamp_gpu_time(j + 1) - stamp
				times[1 if label == DEPTH else 2] += duration * 0.000001
		var total := (rd.get_captured_timestamp_gpu_time(count - 1) - rd.get_captured_timestamp_gpu_time(0)) * 0.000001
		if start >= 0 or times[times.min_axis_index()] <= 0 or total <= 0:
			return false
		totals.append(total)
		sums += times
	totals.sort()
	sums /= FRAMES
	print("GPU_ROUTE %s frames=%d mean=%.5f p95=%.5f water=%.5f depth=%.5f opaque=%.5f" % [
			site, FRAMES, totals.reduce(func(a, b): return a + b) / FRAMES, totals[int(FRAMES * 0.95)],
			sums.x, sums.y, sums.z])
	return true
