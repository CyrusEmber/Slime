extends "res://tests/test_nursery_mat.gd"


func _run() -> void:
	var child := await _start_mat_nap()
	if child == null:
		quit(1)
		return
	var camera := Camera3D.new()
	root.add_child(camera)
	var focus := child.position
	camera.position = focus + Vector3(0.32, 0.36, -0.83)
	camera.look_at(focus + Vector3.UP * 0.07)
	camera.fov = 58
	camera.near = 0.51
	camera.make_current()
	family.get_parent().camera.process_mode = Node.PROCESS_MODE_DISABLED
	for layer in root.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	var folder := OS.get_cmdline_user_args()[0]
	for i in 120:
		if i % 15 == 0:
			print("frame ", i, " time ", family.nursery.minds[child].settled)
		await process_frame
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(folder.path_join("%03d.png" % i)) != OK:
			quit(1)
			return
	quit(0 if _passed else 1)
