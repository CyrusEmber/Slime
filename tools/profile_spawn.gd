extends RefCounted

## Real-time run. Preserve the live camera, physics clock and owner priorities.
var _start := 0
var _steps := PackedFloat64Array()


func _begin() -> void:
	_finish()
	_start = Time.get_ticks_usec()


func _finish() -> void:
	if _start:
		_steps.append((Time.get_ticks_usec() - _start) * 0.001)
		_start = 0


func connect_steps(tree: SceneTree) -> void:
	_start = 0
	_steps.clear()
	tree.physics_frame.connect(_begin)
	tree.process_frame.connect(_finish)


func disconnect_steps(tree: SceneTree) -> void:
	tree.physics_frame.disconnect(_begin)
	tree.process_frame.disconnect(_finish)


func print_steps() -> void:
	for first in range(0, _steps.size(), 200):
		print("PHYSICS_MS ", JSON.stringify(Array(_steps.slice(first, first + 200))))


func _stats(samples: PackedFloat64Array) -> Array:
	samples.sort()
	var total := 0.0
	for x in samples:
		total += x
	var n := samples.size()
	return [n, total / n, samples[n / 2], samples[int(n * 0.95)], samples[int(n * 0.99)]]


func measure(tree: SceneTree, body: Node3D) -> bool:
	var vp := tree.root.get_viewport_rid()
	RenderingServer.render_loop_enabled = true
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for i in 75:
		await RenderingServer.frame_post_draw
	var frames := PackedFloat64Array()
	var gpu := PackedFloat64Array()
	var hud := PackedFloat64Array()
	var begin: Vector3 = body.body_center()
	connect_steps(tree)
	var start := Time.get_ticks_usec()
	var prev := start
	for i in 600:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		frames.append((now - prev) * 0.001)
		prev = now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		hud.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	disconnect_steps(tree)
	if _steps.is_empty() or tree.root.size != Vector2i(3840, 2160) or begin.distance_to(body.body_center()) > 1.0:
		return false
	if "--timed-steps" in OS.get_cmdline_user_args():
		print_steps()
		print("FRAMES_MS ", JSON.stringify(Array(frames)))
		print("GPU_MS ", JSON.stringify(Array(gpu)))
	print("SPAWN ", JSON.stringify({"start": str(begin), "end": str(body.body_center()),
			"gpu": _stats(gpu), "physics": _stats(_steps), "frames": _stats(frames), "hud": _stats(hud),
			"fps": frames.size() * 1000000.0 / (prev - start), "physics_hz": Engine.physics_ticks_per_second,
			"device": RenderingServer.get_video_adapter_name(), "msaa": tree.root.msaa_3d}))
	return true
