extends SceneTree
## Headless --script res://tools/simplify_hero1_inlay.gd -- <scratch> <python.exe>
## Produces two independent review meshes sharing the approved inlay texture.

const BASE := preload("res://assets/textures/hero1/pauldron_inlay.res")
const STREAMS := {"POSITION": Mesh.ARRAY_VERTEX, "NORMAL": Mesh.ARRAY_NORMAL,
		"UV": Mesh.ARRAY_TEX_UV, "indices": Mesh.ARRAY_INDEX}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var folder := args[0] + "/"
	var arrays := BASE.surface_get_arrays(0)
	for key in STREAMS:
		var file := FileAccess.open(folder + key, FileAccess.WRITE)
		file.store_buffer(arrays[STREAMS[key]].to_byte_array())
		file.close()
	var output := []
	if OS.execute(args[1], ["-B", "tools/simplify_hero1_inlay.py", folder], output, true) != 0:
		push_error(str(output))
		quit(1)
		return
	var detail := {}
	if FileAccess.file_exists(folder + "normal2k.bin"):
		for spec in [["gold_mask", "gold4k.bin", 4096, Image.FORMAT_R8],
				["object_normal", "normal2k.bin", 2048, Image.FORMAT_RGB8]]:
			var data := FileAccess.get_file_as_bytes(folder + spec[1])
			var image := Image.create_from_data(spec[2], spec[2], false, spec[3], data)
			if image.is_empty() or image.generate_mipmaps() != OK:
				quit(1)
				return
			detail[spec[0]] = ImageTexture.create_from_image(image)
	for level: String in ["p25", "p10"]:
		var path := folder + level + "/"
		arrays.fill(null)
		arrays[Mesh.ARRAY_VERTEX] = FileAccess.get_file_as_bytes(path + "POSITION").to_vector3_array()
		arrays[Mesh.ARRAY_NORMAL] = FileAccess.get_file_as_bytes(path + "NORMAL").to_vector3_array()
		arrays[Mesh.ARRAY_TEX_UV] = FileAccess.get_file_as_bytes(path + "UV").to_vector2_array()
		arrays[Mesh.ARRAY_INDEX] = FileAccess.get_file_as_bytes(path + "indices").to_int32_array()
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		for key in BASE.get_meta_list():
			mesh.set_meta(key, BASE.get_meta(key))
		for key in detail:
			mesh.set_meta(key, detail[key])
		if mesh.get_surface_count() != 1 or ResourceSaver.save(mesh, folder + level + ".res", ResourceSaver.FLAG_COMPRESS) != OK:
			quit(1)
			return
	quit()
