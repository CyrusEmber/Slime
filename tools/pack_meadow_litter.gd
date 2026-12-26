extends SceneTree


func _initialize() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	var layers: Array[Image] = []
	for i in 2:
		var data := FileAccess.get_file_as_bytes(folder.path_join("layer%d.bin" % i))
		if data.size() != 1024 * 1024 * 4:
			quit(1)
			return
		var image := Image.create_from_data(1024, 1024, false, Image.FORMAT_RGBA8, data)
		if image.generate_mipmaps() != OK:
			quit(2)
			return
		layers.append(image)
	var texture := Texture2DArray.new()
	if texture.create_from_images(layers) != OK:
		quit(3)
		return
	if not texture.get_layer_data(0) or not texture.get_layer_data(1):
		push_error("Texture packing needs a rendering device")
		quit(4)
		return
	quit(ResourceSaver.save(texture, "res://assets/textures/meadow_litter.res",
			ResourceSaver.FLAG_COMPRESS))
