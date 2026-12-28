extends "res://tools/profile_valley.gd"
## One playable route per process, without the historical no-valley control.


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(1)
		return
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var vram := preload("res://scripts/render/vram_monitor.gd").new()
	process_frame.connect(vram.sample)
	if not await _visit(true, "--shore" in OS.get_cmdline_user_args(), false):
		quit(1)
		return
	process_frame.disconnect(vram.sample)
	vram.report()
	print("DEVICE ", RenderingServer.get_video_adapter_name(), " ", root.size)
	unload_current_scene()
	for frame in 12:
		await process_frame
	print("PASS_VISIT=true")
	quit(0)
