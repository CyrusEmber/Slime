extends SceneTree

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var report = JSON.parse_string(FileAccess.get_file_as_string(args[0] + "/report.json"))
	var finish := ShaderMaterial.new()
	finish.shader = preload("res://assets/shaders/hero1_vespers_baked.gdshader")
	finish.set_shader_parameter("facets", report.get("facets", false))
	for key: String in ["base", "field", "light"]:
		var data := FileAccess.get_file_as_bytes(args[1] + "/" + key + ".bin")
		if data.size() != int(report.atlas[0]) * int(report.atlas[1]) * 4:
			quit(2)
			return
		var image := Image.create_from_data(report.atlas[0], report.atlas[1], false, Image.FORMAT_RGBA8, data)
		if image.generate_mipmaps() != OK:
			quit(3)
			return
		finish.set_shader_parameter("light_map" if key == "light" else key, ImageTexture.create_from_image(image))
	quit(ResourceSaver.save(finish, args[0] + "/finish.res", ResourceSaver.FLAG_COMPRESS))
