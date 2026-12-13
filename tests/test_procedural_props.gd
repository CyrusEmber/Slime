extends SceneTree

const MaterialLibrary = preload("res://scripts/materials/material_library.gd")
const MeshBatch = preload("res://scripts/environment/mesh_batch.gd")
const PropRecipes = preload("res://scripts/environment/prop_recipes.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var library := MaterialLibrary.new()
	var recipes := PropRecipes.new()
	var rebuilt := PropRecipes.new()
	if not library.load_config() or not recipes.load_config(library) or not rebuilt.load_config(library):
		quit(1)
		return
	var entries: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PropRecipes.CONFIG_PATH))
	entries["tuft"]["blades"] = 12.5
	var ok := not recipes.configure(entries, library)
	entries["tuft"]["blades"] = 65
	ok = not recipes.configure(entries, library) and ok
	entries["tuft"]["blades"] = 12
	entries["tuft"]["variant_count"] = 17
	ok = not recipes.configure(entries, library) and ok
	entries["tuft"]["variant_count"] = 2
	var shell: Dictionary = entries["shell"].duplicate(true)
	shell.erase("shape")
	ok = not recipes.configure({"shell": shell}, library) and ok
	entries["palm"]["materials"]["crown"] = "missing"
	ok = not recipes.configure(entries, library) and ok
	for id: String in ["tuft", "stone", "palm"]:
		ok = _check_variants(id, recipes, rebuilt) and ok
	ok = _check_batches(recipes, library) and ok
	print("PASS_PROCEDURAL_PROPS=", ok)
	quit(0 if ok else 1)


func _check_variants(id: String, recipes: PropRecipes, rebuilt: PropRecipes) -> bool:
	var first := recipes.get_parts(id, 0)
	var second := recipes.get_parts(id, 1)
	var repeated := rebuilt.get_parts(id, 0)
	for index in first.size():
		var mesh: Mesh = first[index]["mesh"]
		if (mesh != recipes.get_parts(id, 2)[index]["mesh"]
				or _geometry(mesh) == _geometry(second[index]["mesh"])
				or _geometry(mesh) != _geometry(repeated[index]["mesh"])):
			return false
	return not first.is_empty()


func _check_batches(recipes: PropRecipes, library: MaterialLibrary) -> bool:
	var a := Transform3D.IDENTITY
	var b := Transform3D(Basis(Vector3.UP, 0.3), Vector3(3.0, 0.2, -2.0))
	var tint := Color(0.7, 0.8, 0.9)
	var custom := Color(0.5, 0, 0, 0)
	var groups := MeshBatch.group_placements([
		{"asset": "tuft", "seed": 0, "rule": "near", "transform": a, "tint": tint},
		{"asset": "tuft", "seed": 2, "rule": "far", "transform": b, "custom_data": custom},
		{"asset": "palm", "seed": 0, "transform": a},
		{"asset": "palm", "seed": 0, "transform": b},
	], recipes, library)
	if groups.size() != 3:
		return false
	var grass := groups[0]
	var ok: bool = grass["transforms"] == [a, b]
	ok = grass["tints"] == PackedColorArray([tint, Color.WHITE]) and ok
	ok = grass["custom_data"] == PackedColorArray([Color(0, 0, 0, 0), custom]) and ok
	ok = groups[1]["transforms"] == groups[2]["transforms"] and ok
	ok = groups[1]["material"] == library.get_material("beach_bark") and ok
	ok = groups[2]["material"] == library.get_material("beach_frond") and ok
	for group in groups:
		var instance := MeshBatch.build_group(group)
		ok = instance.get_child_count() == 0 and instance.multimesh.instance_count == 2 and ok
		ok = instance.multimesh.mesh == group["mesh"] and ok
		ok = instance.multimesh.use_colors == group["has_tint"] and ok
		ok = instance.multimesh.use_custom_data == group["has_custom_data"] and ok
		instance.free()
	return ok


func _geometry(mesh: Mesh) -> Array:
	var arrays := mesh.surface_get_arrays(0)
	return [arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_NORMAL], arrays[Mesh.ARRAY_COLOR]]
