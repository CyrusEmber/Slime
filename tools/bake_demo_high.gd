extends SceneTree

## One source mesh per species and one full sculpt per rock variant for the survival demo.
const HarvestBake := preload("res://tools/bake_harvest.gd")
const Plant := preload("res://scripts/environment/harvest_lod.gd")
const Recipes := preload("res://scripts/environment/prop_recipes.gd")
const BeachPatch := preload("res://scripts/environment/beach_patch.gd")
const Rock := preload("res://scripts/environment/shore_rock.gd")
const SOURCE := "res://screenshots/harvest/demo_high/"
const GRID := 128


func _initialize() -> void:
	quit(0 if HarvestBake.bake(SOURCE + "plants.json", Plant.HIGH, 1) and _rocks() else 1)


func _rocks() -> bool:
	var file := FileAccess.open(SOURCE + "rock.bin", FileAccess.READ)
	if not file:
		push_error("Run assets/models/export_demo_high.py first.")
		return false
	var part := {
		"vertices": file.get_buffer(file.get_32()).to_vector3_array(),
		"uv": file.get_buffer(file.get_32()).to_vector2_array(),
		"chips": file.get_buffer(file.get_32()).to_float32_array(),
		"indices": file.get_buffer(file.get_32()).to_int32_array(),
		"moss_samples": PackedInt32Array(),
	}
	var count := 6 * (GRID + 1) * (GRID + 1)
	if part.vertices.size() != count or part.uv.size() != count or part.chips.size() != count \
			or part.indices.size() != 36 * GRID * GRID or file.get_position() != file.get_length():
		return false
	for face in 6:
		for y in Rock.STRIDE:
			for x in Rock.STRIDE:
				var row := face * (GRID + 1) + roundi(y * float(GRID) / Rock.GRID)
				part.moss_samples.append(row * (GRID + 1) + roundi(x * float(GRID) / Rock.GRID))
	for path in [Recipes.CONFIG_PATH, BeachPatch.CONFIG]:
		var entries: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		for id: String in entries:
			var entry: Dictionary = entries[id]
			if entry.kind != "stone":
				continue
			for i in int(entry.variant_count):
				var variant := Recipes.variant_seed(id, int(entry.seed), i)
				var mesh := Rock.new().build(part, entry.shape, variant)[0]
				var blocks := int(entry.shape.get("beds", 1)) * (2 if entry.shape.get("gap", 0) > 0 else 1)
				var dest := Recipes.HIGH_ROCK % [id, i]
				if mesh.get_surface_count() != 1 or mesh.surface_get_array_index_len(0) < blocks * part.indices.size():
					return false
				mesh.resource_name = "%s_%d" % [id, i]
				if ResourceSaver.save(mesh, dest, ResourceSaver.FLAG_COMPRESS) != OK:
					return false
				print(dest, " triangles=", mesh.surface_get_array_index_len(0) / 3)
	return true
