extends SceneTree
## Hidden 4K play fixture. Run via tools/capture.py --fixed-fps 60 --script res://tools/check_shallow_glint.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(2485)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.weather_seed_override = 2485
	root.add_child(entry)
	current_scene = entry
	for tick in 45:
		await physics_frame
	var field = island.pcg_plan.valley.field
	var at := Vector3(-88.3, 1.19, 73.01)
	island.course.player_state.spawn("primitive", at)
	var shore := preload("res://scripts/audio/shore_audio.gd").new()
	var edge := shore._beach(field, Vector2(at.x, at.z), field.water_level)
	# The wider PCG beach moved the specular lobe beside the bridge shadow.
	# Keep the pickup prompt out of the water-only crop.
	for layer in entry.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	var center := Vector3(edge.x - 0.4, field.water_level, edge.y + 0.55)
	var camera: Camera3D = island.camera
	camera.set_physics_process(false)
	camera.set_process(false)
	for tick in 141:
		camera.look_at_from_position(center + Vector3(3, 2.4, 2.2), center)
		await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if frame.get_size() != Vector2i(3840, 2160):
		push_error("Shore glint fixture requires 3840x2160")
		quit(1)
		return
	# Sample the continuous wet reflection, clear of the offshore whitecaps.
	quit(int(not _check_glint(frame.get_region(Rect2i(2740, 1520, 340, 420)))))


func _brightness(image: Image, x: int, y: int) -> float:
	var c := image.get_pixel(x, y)
	return (c.r + c.g + c.b) * 85.0


func _check_glint(image: Image) -> bool:
	# Average 4x4 blocks to exclude pixel noise. Folded UVs draw repeated
	# high-contrast lines across the highlight. A missing highlight must fail too.
	image.shrink_x2()
	image.shrink_x2()
	var edges := 0
	var bright := 0
	for y in range(1, image.get_height() - 1):
		for x in range(1, image.get_width() - 1):
			var dx := _brightness(image, x + 1, y) - _brightness(image, x - 1, y)
			var dy := _brightness(image, x, y + 1) - _brightness(image, x, y - 1)
			if Vector2(dx, dy).length() * 0.5 > 25.0:
				edges += 1
			if _brightness(image, x, y) > 240.0:
				bright += 1
	print("SHORE glint bright=", bright, " steep edges=", edges)
	if bright < 100 or edges > 25:
		push_error("Expected an intact mainland glint without repeated grid edges")
		return false
	return true
