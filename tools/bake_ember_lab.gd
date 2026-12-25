extends SceneTree

## Convert the evaluated Blender triangle stream into named mesh resources.
## The game never parses interchange data or instantiates a GLB scene.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not _bake(args[0], args[1]):
		push_error("Expected valid Blender EL01 stream and MeshLibrary output path")
		quit(1)
		return
	quit()


func _bake(source: String, output: String) -> bool:
	var file := FileAccess.open(source, FileAccess.READ)
	if not file or file.get_buffer(4).get_string_from_ascii() != "EL01":
		return false
	var kit := MeshLibrary.new()
	var total := 0
	var count := file.get_32()
	for i in count:
		var length := file.get_32()
		var tris := file.get_32()
		var id := file.get_buffer(length).get_string_from_ascii()
		if id.is_empty() or kit.find_item_by_name(id) >= 0 or tris == 0:
			return false
		var data := file.get_buffer(144 * tris).to_float32_array()
		if data.size() != 36 * tris:
			return false
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in range(0, data.size(), 12):
			var pos := Vector3(data[k], data[k+1], data[k+2])
			var normal := Vector3(data[k+3], data[k+4], data[k+5])
			if not pos.is_finite() or not normal.is_normalized():
				push_error("Invalid vertex in %s at %d" % [id, k])
				return false
			surface.set_normal(normal)
			surface.set_uv(Vector2(data[k+6], data[k+7]))
			surface.set_uv2(Vector2(data[k+8], 0))
			surface.set_color(Color(data[k+9], data[k+10], data[k+11]))
			surface.add_vertex(pos)
		surface.index()
		var mesh := surface.commit()
		mesh.resource_name = id
		kit.create_item(i)
		kit.set_item_name(i, id)
		kit.set_item_mesh(i, mesh)
		total += tris
	print("EMBER_LAB modules=", count, " triangles=", total)
	return count > 0 and file.get_position() == file.get_length() and ResourceSaver.save(
			kit, output, ResourceSaver.FLAG_COMPRESS) == OK
