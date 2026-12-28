extends SceneTree

const Bake := preload("res://tools/bake_harvest.gd")
const Model := preload("res://scripts/environment/meadow_model.gd")


func _initialize() -> void:
	var source := OS.get_cmdline_user_args()[0]
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source))
	var coat := StandardMaterial3D.new()
	coat.vertex_color_use_as_albedo = true
	coat.roughness = 0.78
	var recipes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/meadow_animals.json"))
	for species: String in recipes:
		if not data.has(species) or not species.is_valid_ascii_identifier():
			quit(1)
			return
		var model := Model.new()
		var triangles := 0
		for part: String in data[species]:
			var raw: Dictionary = data[species][part]
			var mesh := Bake._mesh(raw.mesh, coat)
			if not mesh:
				quit(1)
				return
			model.meshes[part] = mesh
			model.pivots[part] = Bake._vectors(raw.pivot)[0]
			triangles += mesh.surface_get_array_index_len(0) / 3
		var model_id: String = recipes[species].get("model_id", species)
		if not model_id.is_valid_ascii_identifier():
			quit(1)
			return
		var path := "res://assets/models/demo_high/%s.res" % model_id
		var fore := "wing" if species == "hen" else "front"
		if not model.meshes.has_all(["body", "head", fore + "_l", fore + "_r", "back_l", "back_r"]) \
				or ResourceSaver.save(model, path, ResourceSaver.FLAG_COMPRESS) != OK:
			quit(1)
			return
		print(species, " triangles=", triangles)
	quit(0)
