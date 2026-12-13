extends SceneTree

## Convert export_pickups.py output once. Gameplay loads native resources directly.
const SOURCE := "res://screenshots/harvest/pickups/"
const DEST := "res://assets/models/pickups/"
const SURFACE := preload("res://assets/shaders/environment/harvest.gdshader")


func _initialize() -> void:
	quit(0 if _bake() else 1)


func _bake() -> bool:
	var file := FileAccess.open(SOURCE + "pickups.bin", FileAccess.READ)
	var atlas := Image.load_from_file(SOURCE + "cargo.png")
	if not file or not atlas or file.get_buffer(4).get_string_from_ascii() != "PK01":
		push_error("Run assets/models/export_pickups.py in Blender first.")
		return false
	if DirAccess.make_dir_recursive_absolute(DEST) != OK:
		return false
	var colors := {}
	for row in JSON.parse_string(FileAccess.get_file_as_string("res://data/visuals/models.json")):
		if row.representation == "pickup":
			colors[row.id] = row.color
	var items := {}
	for row in JSON.parse_string(FileAccess.get_file_as_string("res://data/tables/items.json")):
		if colors.has(row.model_id):
			items[row.id] = Color(row.get("tint", colors[row.model_id]))
	var count := 0
	while file.get_position() < file.get_length():
		var kind := file.get_line()
		if not kind.is_valid_ascii_identifier():
			return false
		var material := ShaderMaterial.new()
		material.shader = SURFACE
		material.set_shader_parameter("pattern_scale", file.get_float())
		material.set_shader_parameter("reference_color", items[kind])
		material.set_shader_parameter("catalog_color", items[kind])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = file.get_buffer(file.get_32()).to_vector3_array()
		arrays[Mesh.ARRAY_NORMAL] = file.get_buffer(file.get_32()).to_vector3_array()
		arrays[Mesh.ARRAY_COLOR] = file.get_buffer(file.get_32()).to_color_array()
		arrays[Mesh.ARRAY_INDEX] = file.get_buffer(file.get_32()).to_int32_array()
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if mesh.get_surface_count() != 1 or mesh.surface_get_array_index_len(0) != arrays[Mesh.ARRAY_INDEX].size():
			return false
		count += 1
		mesh.surface_set_material(0, material)
		mesh.resource_name = kind
		mesh.set_meta("cargo_tile", count)
		print(kind, " triangles=", mesh.surface_get_array_index_len(0) / 3, " aabb=", mesh.get_aabb())
		if ResourceSaver.save(mesh, DEST + kind + ".res", ResourceSaver.FLAG_COMPRESS) != OK:
			return false
	if count != 5 or atlas.get_width() != count * atlas.get_height():
		return false
	atlas.fix_alpha_edges()
	atlas.generate_mipmaps()
	var texture := ImageTexture.create_from_image(atlas)
	return ResourceSaver.save(texture, DEST + "cargo.res", ResourceSaver.FLAG_COMPRESS) == OK
