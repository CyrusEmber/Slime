extends SceneTree


func _initialize() -> void:
	var image := Image.load_from_file(OS.get_cmdline_user_args()[0])
	if not image or image.get_size() != Vector2i(512, 512):
		quit(1)
		return
	image.convert(Image.FORMAT_RG8)
	var data := image.get_data()
	for channel in 2:
		var low := 255
		var high := 0
		for i in range(channel, data.size(), 2):
			low = mini(low, data[i])
			high = maxi(high, data[i])
		print("Channel ", channel, " range ", low, "..", high)
		if high - low < 20:
			quit(1)
			return
	image.generate_mipmaps()
	quit(ResourceSaver.save(ImageTexture.create_from_image(image),
			"res://assets/textures/chapel_stone.res", ResourceSaver.FLAG_COMPRESS))
