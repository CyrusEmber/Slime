extends SceneTree

const Clip := preload("res://scripts/environment/dragon_clip.gd")


func _initialize() -> void:
	var source := OS.get_cmdline_user_args()[0]
	for part in ["body", "wake", "sleep"]:
		var file := FileAccess.open(source.path_join(part + ".bin"), FileAccess.READ)
		if not file:
			quit(1)
			return
		var count := file.get_32()
		var indices := file.get_32()
		var frames := file.get_32()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_INDEX] = file.get_buffer(indices * 4).to_int32_array()
		arrays[Mesh.ARRAY_TEX_UV] = file.get_buffer(count * 8).to_vector2_array()
		arrays[Mesh.ARRAY_VERTEX] = file.get_buffer(count * 12).to_vector3_array()
		var pixels := file.get_buffer(count * frames * 6)
		if pixels.size() != count * frames * 6 or file.get_position() != file.get_length():
			quit(1)
			return
		var clip := Clip.new()
		clip.mesh = ArrayMesh.new()
		clip.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var image := Image.create_from_data(count, frames, false, Image.FORMAT_RGBH, pixels)
		clip.poses = ImageTexture.create_from_image(image)
		print("DRAGON ", part, " ", count, " vertices ", indices / 3, " triangles ", frames, " poses")
		if clip.mesh.get_surface_count() != 1 or ResourceSaver.save(clip,
				"res://assets/models/dragon_%s.res" % part, ResourceSaver.FLAG_COMPRESS) != OK:
			quit(1)
			return
	quit()
