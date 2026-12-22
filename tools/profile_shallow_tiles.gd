extends "res://tools/measure_island_water.gd"
## Compare full-grid and indirect dispatch with the same incident water and clock.
var _original: RID
var _direct: RID
var _coverage := {}


func _select(sim: Solver, indirect: bool) -> void:
	var solver := sim.shallow.solver
	if not _original.is_valid():
		_original = solver._pipeline
		var flag := RDPipelineSpecializationConstant.new()
		flag.constant_id = 2
		flag.value = false
		_direct = solver._rd.compute_pipeline_create(solver._shader, [flag])
		if not _direct.is_valid():
			return
	sim.profile_gpu = true
	solver._rd.buffer_clear(solver._activity, 0, solver._groups * solver._groups * solver.TILE_WORDS * 4)
	solver._planned = false
	solver.compact = indirect
	solver._pipeline = _original if indirect else _direct


func _finish(sim: Solver) -> void:
	var solver := sim.shallow.solver
	var counts := solver._rd.buffer_get_data(solver._commands).to_int32_array()
	var flags := solver._rd.buffer_get_data(solver._activity).to_int32_array()
	var n := solver._groups * solver._groups
	solver._rd.free_rid(_direct)
	call_deferred("_record", {"total": n, "physics": counts[0], "display": counts[4],
			"dry_interior": flags.slice(4 * n, 5 * n).count(1)})


func _record(result: Dictionary) -> void:
	_coverage = result


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_valid_filename() or args[0] in ["", ".", ".."]:
		quit(1)
		return
	seed(2485)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.weather_preset = "sunset"
	root.add_child(entry)
	current_scene = entry
	var sea := island.get_node("Water/Sea")
	for frame in 180:
		await process_frame
		if sea.crest_preview.ready and sea._camera:
			break
	var sim: Solver = sea.crest_preview._sim
	if not sea.crest_preview.ready or not sim.shallow.solver._commands.is_valid():
		quit(1)
		return
	island.set_weather("sunset")
	island.weather.set_review_hour(14.0)
	var results := [{}, {}]
	for row in results:
		for key in ["Beach", "BeachInput", "FlowAndUpload", "Total"]:
			row[key] = []
	for batch in 6:
		for mode in ([0, 1] if batch % 2 == 0 else [1, 0]):
			RenderingServer.call_on_render_thread(_select.bind(sim, mode == 1))
			var old := _gpu_frames.size()
			for frame in 42:
				await process_frame
				RenderingServer.call_on_render_thread(_read_gpu_frame)
			if not _direct.is_valid() or _gpu_frames.size() - old < 30:
				push_error("Missing shallow solver pipeline or GPU timestamps")
				quit(1)
				return
			for item in _gpu_frames.slice(-30):
				for key in results[mode]:
					results[mode][key].append(item[key])
	RenderingServer.call_on_render_thread(_select.bind(sim, true))
	for frame in 30:
		await process_frame
	RenderingServer.call_on_render_thread(_finish.bind(sim))
	for frame in 30:
		await process_frame
		if not _coverage.is_empty():
			break
	if _coverage.is_empty() or _coverage.dry_interior <= 0 or _coverage.display >= _coverage.total \
			or _coverage.physics >= _coverage.total or mini(_coverage.physics, _coverage.display) <= 0:
		push_error("Missing active or retired tiles")
		quit(1)
		return
	print("COVER ", _coverage)
	for mode in 2:
		for key in results[mode]:
			var stats := _series(results[mode][key])
			results[mode][key] = stats
			print("GRID ", mode, " ", key, " ", stats.p50, " ", stats.p95)
	var saved := _save_run(args[0], {"kind": "shallow_dispatch", "seed": 2485, "hour": 14,
			"resolution": [root.size.x, root.size.y], "coverage": _coverage,
			"direct_ms": results[0], "indirect_ms": results[1],
			"planner_sha256": FileAccess.get_sha256("res://assets/shaders/environment/crest_shallow_tiles.glsl")})
	quit(int(not saved))
