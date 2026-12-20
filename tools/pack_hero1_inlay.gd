extends SceneTree
## Package the Cycles bake and UV split as a single, offline Godot resource.

func _initialize() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file("res://production/runtime/hero1/assembly.glb", state) != OK:
		quit(1)
		return
	var scene := doc.generate_scene(state)
	var plate := scene.find_child("Pauldron_R", true, false) as MeshInstance3D
	var original := plate.mesh.surface_get_arrays(0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = FileAccess.get_file_as_bytes(folder + "/positions.bin").to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL] = FileAccess.get_file_as_bytes(folder + "/normals.bin").to_vector3_array()
	arrays[Mesh.ARRAY_TEX_UV] = FileAccess.get_file_as_bytes(folder + "/uv.bin").to_vector2_array()
	arrays[Mesh.ARRAY_INDEX] = FileAccess.get_file_as_bytes(folder + "/indices.bin").to_int32_array()
	var before: PackedInt32Array = original[Mesh.ARRAY_INDEX]
	var after: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if before.size() != after.size():
		quit(1)
		return
	for i in before.size():
		var a: Vector3 = original[Mesh.ARRAY_VERTEX][before[i]]
		var b: Vector3 = arrays[Mesh.ARRAY_VERTEX][after[i]]
		if a.distance_to(b) > 0.00001:
			push_error("Shoulder triangle mismatch at %s: %s vs %s" % [i, a, b])
			quit(1)
			return
	var mask := FileAccess.get_file_as_bytes(folder + "/mask.bin")
	var size := roundi(sqrt(mask.size()))
	if size < 1 or mask.size() != size * size:
		quit(1)
		return
	var image := Image.create_from_data(size, size, false, Image.FORMAT_R8, mask)
	image.generate_mipmaps()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.set_meta("gold_mask", ImageTexture.create_from_image(image))
	mesh.set_meta("source_positions", hash(original[Mesh.ARRAY_VERTEX]))
	mesh.set_meta("source_indices", hash(before))
	scene.free()
	quit(ResourceSaver.save(mesh, "res://assets/textures/hero1/pauldron_inlay.res", ResourceSaver.FLAG_COMPRESS))
