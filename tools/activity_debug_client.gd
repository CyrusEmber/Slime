extends SceneTree

## End-to-end debugger test. Use tools/check_activity_editor.py to launch both peers.

const Defaults := preload("res://scripts/activity/presets.gd")
var _ok := true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not EngineDebugger.is_active() or DisplayServer.get_name() != "headless":
		quit(1)
		return
	# Leave the SceneTree alive while the debugger sends its initial scene messages.
	var scene := load("res://scenes/play_test.tscn") as PackedScene
	for label in ["Basement", "Gate"]:
		var entry := scene.instantiate()
		entry.name = label
		root.add_child(entry)
		current_scene = entry
		var island := entry.get_node("Islet")
		var runtime: RefCounted = island.activity
		var initial: Dictionary = runtime.profile
		_ok = _ok and initial == Defaults.DEFAULTS and runtime.version == 1
		if label == "Basement":
			var started := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
			started.close()
		var observed := false
		var until := Time.get_ticks_msec() + 30000
		while runtime.version < 3 and Time.get_ticks_msec() < until:
			await process_frame
			if runtime.version == 2:
				observed = true
				if label == "Basement":
					_ok = _ok and runtime.profile.frame_usec == 991 and runtime.voices.limit == 12
				else:
					_ok = _ok and runtime.profile.frame_usec == 1060 and runtime.particles.limit == 3215
		_ok = _ok and observed and runtime.version == 3 and not runtime.snapshot().preview \
				and runtime.profile == initial and island.entry_folder.is_empty() and not runtime.undo()
		print("EDITOR_GAME ", label, " saw_preview=", observed, " version=", runtime.version, " ok=", _ok)
		for i in 8:
			await process_frame
		unload_current_scene()
		for i in 8:
			await process_frame
		if not _ok:
			break
	print("PASS_editor_session=", _ok)
	quit(0 if _ok else 1)
