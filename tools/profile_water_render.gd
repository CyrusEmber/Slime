extends SceneTree
## Measure water rendering in an isolated viewport with non-water geometry hidden.
const RUNS := "res://docs/performance/water/runs/"

var _gpu: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var label := args[0] if not args.is_empty() else ""
	var profile := "baseline"
	for arg in args:
		if arg.begins_with("--render-profile="):
			profile = arg.trim_prefix("--render-profile=")
	if not label.is_valid_filename() or label.is_empty() or FileAccess.file_exists(RUNS + label + ".json"):
		push_error("Supply a fresh water render label")
		quit(1)
		return
	seed(2485)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.weather_preset = "sunset"
	root.add_child(entry)
	current_scene = entry
	var sea := entry.get_node("Islet/Water/Sea")
	for geometry in island.find_children("*", "GeometryInstance3D", true, false):
		if not entry.get_node("Islet/Water").is_ancestor_of(geometry):
			geometry.visible = false
	for layer in entry.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	for frame in 180:
		await process_frame
		if sea.crest_preview.ready:
			break
	if not sea.crest_preview.ready:
		quit(1)
		return
	_configure(sea, profile)
	var vram := preload("res://scripts/render/vram_monitor.gd").new()
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for frame in 180:
		await process_frame
		if frame >= 60:
			vram.sample()
			_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
	vram.report()
	var ordered := _gpu.duplicate()
	ordered.sort()
	var report := {
		"schema": 1, "kind": "isolated_water_render", "label": label, "profile": profile,
		"resolution": [root.size.x, root.size.y], "seed": 2485,
		"gpu": RenderingServer.get_video_adapter_name(), "count": _gpu.size(),
		"p50": ordered[ordered.size() / 2], "p95": ordered[floori(0.95 * ordered.size())],
		"max": ordered.back(), "mean": float(_gpu.reduce(func(a, b): return a + b)) / _gpu.size(),
		"samples": _gpu}
	var file := FileAccess.open(RUNS + label + ".json", FileAccess.WRITE)
	if not file or DirAccess.make_dir_recursive_absolute(RUNS) != OK:
		push_error("Cannot save water render record")
		quit(1)
		return
	file.store_line(JSON.stringify(report))
	file.close()
	print("WATER_RENDER_RECORD ", RUNS + label + ".json", " p50=", report.p50, " p95=", report.p95)
	quit(0)


func _configure(sea: Node, profile: String) -> void:
	var surface := sea.get_parent().material_override as ShaderMaterial
	match profile:
		"foam":
			surface.set_shader_parameter("_Crest_FoamEnabled", false)
			surface.set_shader_parameter("_Crest_ShorelineFoam", false)
		"reflection":
			surface.set_shader_parameter("reflection_active", false)
			if sea._camera and sea._camera._target:
				sea._camera._target.render_target_update_mode = SubViewport.UPDATE_DISABLED
		"caustics": surface.set_shader_parameter("_Crest_CausticsEnabled", false)
		"optics":
			surface.set_shader_parameter("_Crest_RefractionEnabled", false)
			surface.set_shader_parameter("_Crest_RefractionStrength", 0.0)
		"normals": surface.set_shader_parameter("_Crest_NormalMapEnabled", false)
		"surface-off": sea.get_parent().mesh = null
		"volume-off":
			if sea._camera:
				sea._camera._quad.visible = false
				sea._camera._line.visible = false
		_:
			if profile != "baseline":
				push_error("Unknown water render profile: " + profile)
