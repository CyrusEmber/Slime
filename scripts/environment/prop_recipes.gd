extends RefCounted

const BeachParts = preload("res://scripts/environment/beach_parts.gd")
const IsletAssets = preload("res://scripts/environment/islet_assets.gd")
const MaterialLibrary = preload("res://scripts/materials/material_library.gd")
const PropsGen = preload("res://scripts/gen/props.gd")
const CONFIG_PATH := "res://data/props.json"
const SAFE_INTEGER := 9007199254740991
const INTEGER_RANGES := {
	"seed": [-SAFE_INTEGER, SAFE_INTEGER],
	"variant_count": [1, 16],
	"blades": [1, 64],
}
const PARTS_BY_KIND := {"grass": ["body"], "stone": ["body"], "palm": ["trunk", "crown"]}

var _variants: Dictionary[String, Array] = {}
var _beach: BeachParts


func load_config(library: MaterialLibrary, path := CONFIG_PATH) -> bool:
	return configure(JSON.parse_string(FileAccess.get_file_as_string(path)), library)


func configure(entries: Variant, library: MaterialLibrary) -> bool:
	if not entries is Dictionary:
		return _invalid("<table>", "expected an object")
	for id: String in entries:
		if not _validate(id, entries[id], library):
			return false
		if entries[id].has("shape") and _beach == null:
			var beach := BeachParts.new()
			if not beach.load_parts():
				return _invalid(id, "missing Blender mesh parts")
			_beach = beach
	var variants: Dictionary[String, Array] = {}
	for id: String in entries:
		var entry: Dictionary = entries[id]
		var recipe_variants: Array[Array] = []
		for index in int(entry["variant_count"]):
			var seed_value := ("%s|%d|%d" % [id, int(entry["seed"]), index]).hash()
			var meshes := _make_variant(entry, seed_value)
			var parts: Array[Dictionary] = []
			for part: String in PARTS_BY_KIND[entry["kind"]]:
				parts.append({"mesh": meshes[part], "material_id": entry["materials"][part]})
			recipe_variants.append(parts)
		variants[id] = recipe_variants
	_variants = variants
	return true


func has_recipe(id: String) -> bool:
	return _variants.has(id)


func get_parts(id: String, placement_seed: int) -> Array[Dictionary]:
	if not has_recipe(id):
		push_error("Unknown prop recipe '%s'" % id)
		return []
	var variants: Array = _variants[id]
	return variants[posmod(placement_seed, variants.size())]


func _validate(id: String, entry: Variant, library: MaterialLibrary) -> bool:
	if not entry is Dictionary:
		return _invalid(id, "expected an object")
	var kind: Variant = entry.get("kind")
	if not kind is String or not PARTS_BY_KIND.has(kind):
		return _invalid(id, "kind: expected grass, stone or palm")
	if entry.has("shape"):
		var field := BeachParts.invalid_field(kind, entry.shape)
		if not field.is_empty():
			return _invalid(id, "invalid shape." + field)
	for field: String in INTEGER_RANGES:
		if field == "blades" and kind != "grass":
			continue
		var bounds: Array = INTEGER_RANGES[field]
		if not _is_whole_number(entry.get(field), bounds[0], bounds[1]):
			return _invalid(id, "%s: expected an integer in %d..%d" % [field, bounds[0], bounds[1]])
	var materials: Variant = entry.get("materials")
	if not materials is Dictionary:
		return _invalid(id, "materials: expected an object")
	var parts: Array = PARTS_BY_KIND[kind]
	for part: String in parts:
		var material_id: Variant = materials.get(part)
		if not material_id is String or not library.has_material(material_id):
			return _invalid(id, "materials.%s: unknown material '%s'" % [part, material_id])
	for part: String in materials:
		if part not in parts:
			return _invalid(id, "materials.%s: unsupported part" % part)
	return true


func _is_whole_number(value: Variant, min_value: int, max_value: int) -> bool:
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	var number := float(value)
	return is_finite(number) and number >= min_value and number <= max_value and floorf(number) == number


func _make_variant(entry: Dictionary, seed_value: int) -> Dictionary:
	if entry.has("shape"):
		return _beach.build(entry, seed_value)
	match entry["kind"]:
		"grass":
			return {"body": IsletAssets.grass_tuft(int(entry["blades"]), seed_value)}
		"stone":
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value
			return {"body": PropsGen.make_shore_stone(rng)}
		"palm":
			return PropsGen.make_palm_parts(seed_value)
	return {}


func _invalid(id: String, reason: String) -> bool:
	push_error("Prop recipe '%s': %s" % [id, reason])
	return false
