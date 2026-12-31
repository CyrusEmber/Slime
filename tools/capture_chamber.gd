extends "res://tests/test_form_station.gd"


func _run() -> void:
	seed(2485)
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(args[0])
	root.get_node("Language").set_language("zh_CN", false)
	_state = _start_at_den().get_node("Islet").course.player_state
	_state.resize(1.0)
	_menu = _state.station.menu
	await _ticks(30)
	_state.spawn("primitive", _state.station.global_position + Vector3(0.46, 0.53, 0.75))
	await _ticks(30)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(3840, 2160) if args[3] == "3840x2160" else Vector2i(1280, 720)
	await process_frame
	await _select("primitive")
	_menu._edit.pressed.emit()
	var editor: Control = _menu.editor
	if not editor.visible:
		quit(1)
		return
	var paddles := "paddles" in args
	if paddles and args[2] == "v2":
		_check("paddles", editor.call("grow_paddles"))
	elif not paddles and args[2] == "v2":
		_check("growth", editor.call("grow"))
	var large := root.size.x > 2000
	print("Chamber ", root.size)
	for frame in 180:
		if paddles and frame == 12 and args[2] == "v2":
			editor.call("stroke", "both")
		if not paddles and frame in [12, 49]:
			_pointer(editor, Vector2(785, 345), MOUSE_BUTTON_LEFT, frame == 12)
		if not paddles and frame == 66 and args[2] == "v2":
			editor.call("pulse")
		if frame >= 108:
			editor._rotate_gel(Vector3.UP * TAU / 72)
		await RenderingServer.frame_post_draw
		if frame % 2:
			continue
		var shot := frame in [10, 48, 96, 124, 142]
		if large and not shot:
			continue
		var img := root.get_texture().get_image()
		if img.get_size() != root.size or large != (args[3] == "3840x2160"):
			quit(1)
			return
		if not large:
			_check("frame", img.save_png(args[1].path_join("%03d.png" % (frame / 2))) == OK)
		if shot:
			var file := ("4k-" if large else "") + str(frame) + ".png"
			_check("shot", img.save_png(args[0].path_join(file)) == OK)
	_menu.close_game_menu()
	await process_frame
	quit(0 if _passed else 1)
