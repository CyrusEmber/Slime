extends SceneTree

## Bake the validated Blender export once. Runtime loads one compressed resource per species.
const Plant = preload("res://scripts/environment/harvest_lod.gd")
const Model = preload("res://scripts/environment/harvest_model.gd")
const SOURCE := "res://screenshots/harvest/lod/harvest_lods.json"


func _initialize() -> void:
	quit(0 if bake(SOURCE, Plant.DATA, Plant.BOUNDARIES.size() + 1) else 1)


static func bake(source: String, destination: String, level_count: int) -> bool:
	if not FileAccess.file_exists(source):
		push_error("Missing Blender export " + source)
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(source))
	if not data is Dictionary or data.size() != 4:
		return false
	if DirAccess.make_dir_recursive_absolute(destination.get_base_dir()) != OK:
		return false
	var material := ShaderMaterial.new()
	material.shader = Plant.SURFACE
	for id: String in data:
		if not id.is_valid_ascii_identifier() or data[id].levels.size() != level_count:
			return false
		var model := Model.new()
		for raw: Array in data[id].anchors:
			var v := _vectors(raw)
			model.anchors.append(Transform3D(v[0], v[1], v[2], v[3]))
		for raw: Dictionary in data[id].levels:
			model.bases.append(_mesh(raw.base, material))
			if not model.anchors.is_empty():
				model.items.append(_mesh(raw.item, material))
		if model.bases.has(null) or model.items.has(null):
			return false
		var path := destination % id
		if ResourceSaver.save(model, path, ResourceSaver.FLAG_COMPRESS) != OK:
			return false
		print("Baked ", path)
	return true


static func _vectors(values: Array) -> PackedVector3Array:
	return PackedFloat32Array(values).to_byte_array().to_vector3_array()


static func _mesh(data: Dictionary, material: Material) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vectors(data.points)
	arrays[Mesh.ARRAY_NORMAL] = _vectors(data.normals)
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(data.indices)
	var colors := PackedColorArray()
	var pigments := _vectors(data.colors)
	for i in pigments.size():
		var c := pigments[i]
		colors.append(Color(c.x, c.y, c.z, float(data.surfaces[i]) / 255.0))
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if mesh.get_surface_count() != 1 or mesh.surface_get_array_index_len(0) != data.indices.size():
		return null
	mesh.surface_set_material(0, material)
	return mesh
