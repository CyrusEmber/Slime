extends SceneTree

var samples := {"Gel/Full": [], "Gel/Local": []}
var last_frame := -1


func _read_gpu() -> void:
	var rd := RenderingServer.get_rendering_device()
	var frame := rd.get_captured_timestamps_frame()
	if frame == last_frame:
		return
	last_frame = frame
	var begin := -1
	var copy := -1
	var mode := ""
	var view := -1
	var end := -1
	for i in rd.get_captured_timestamps_count():
		var label := rd.get_captured_timestamp_name(i)
		var stamp := rd.get_captured_timestamp_gpu_time(i)
		if label.begins_with("vp_begin_"):
			view = stamp
		elif label == "Gel/Begin":
			begin = stamp
		elif label in ["Gel/Full", "Gel/Local"]:
			mode = label
			copy = stamp
		elif label == "Gel/End":
			end = stamp
		elif label.begins_with("vp_end_") and view >= 0 and begin >= view and copy >= begin and end >= copy:
			_record.call_deferred(mode, Vector3(end - copy, end - begin, stamp - view) / 1e6)
			return


func _record(mode: String, value: Vector3) -> void:
	samples[mode].append(value)


## Use capture.py --fixed-fps 60. Set SLIME_GEL_COPY=full for the reference.
## Keep every 14-frame drop in the same depth band. Sample after spawn settles.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not RenderingServer.get_rendering_device():
		quit(1)
		return
	seed(421)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.weather_seed_override = 421
	root.add_child(entry)
	current_scene = entry
	var camera: Camera3D = island.course.camera
	var state: Node = island.course.player_state
	for layer in entry.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	island.set_slime_ssr(true)
	for i in 55:
		await RenderingServer.frame_post_draw
	camera.set_process(false)
	camera.set_physics_process(false)
	state.water_learned = true
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	print("CONFIG ", root.size, " ", root.msaa_3d, " ", root.scaling_3d_scale, " ", OS.get_environment("SLIME_GEL_COPY"))
	var heights := {"air": 3.0, "split": 0.0, "deep": -2.8}
	var compare := OS.get_environment("SLIME_GEL_COPY") == "compare"
	for shot in ["air", "split", "deep", "split", "deep", "air"]:
		var times := PackedFloat32Array()
		for i in 84:
			if i % 14 == 0:
				state.spawn("water", Vector3(22, heights[shot], -24))
			var center: Vector3 = state.body.body_center()
			camera.look_at_from_position(center + Vector3(0, 0.38, 2.6), center)
			await RenderingServer.frame_post_draw
			if i >= 24 and i % 14 >= 4:
				times.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
				if compare:
					RenderingServer.call_on_render_thread(_read_gpu)
		times.sort()
		var shader: Shader = state.body.body_surface_material().shader
		print("GPU ", shot, " ", times.size(), " ", times[times.size() / 2], " ",
				times[int(times.size() * 0.95)], " ", shader.resource_path)
		if times[0] <= 0.0 or shader != preload("res://assets/shaders/slime_jelly_water.gdshader"):
			quit(1)
			return
	island.set_slime_ssr(false)
	for i in 5:
		await RenderingServer.frame_post_draw
	if compare:
		for mode in samples:
			var count: int = samples[mode].size()
			if count < 80:
				push_error("Missing GPU timestamps for %s (%d)" % [mode, count])
				quit(1)
				return
			for axis in 3:
				var values := PackedFloat64Array()
				for sample: Vector3 in samples[mode]:
					values.append(sample[axis])
				values.sort()
				print(mode, " ", ["copy", "resolve+copy", "viewport"][axis], " n=", count,
						" median=", values[count / 2], " p95=", values[int(count * 0.95)])
	quit()
