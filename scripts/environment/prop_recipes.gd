extends RefCounted

const BeachParts = preload("res://scripts/environment/beach_parts.gd")
const OakParts = preload("res://scripts/environment/oak_parts.gd")
const FurnitureParts = preload("res://scripts/environment/furniture_parts.gd")
const MaterialLibrary = preload("res://scripts/materials/material_library.gd")
const CONFIG_PATH := "res://data/props.json"
const HIGH_ROCK := "res://assets/models/demo_high/%s_%d.res"
const SAFE_INTEGER := 9007199254740991
const INTEGER_RANGES := {
	"seed": [-SAFE_INTEGER, SAFE_INTEGER],
	"variant_count": [1, 16],
	"blades": [1, 64],
}
const PARTS_BY_KIND := {
	"furniture": ["body"],
	"grass": ["body"], "stone": ["body"], "palm": ["trunk", "crown"],
	"deadwood": ["body"], "shell": ["body"], "tree": ["trunk", "crown"],
}

var _variants: Dictionary[String, Array] = {}
var native_grass := false
var _beach: BeachParts
var _oak: OakParts
var _furniture: FurnitureParts


static func variant_seed(id: String, seed_number: int, index: int) -> int:
	return ("%s|%d|%d" % [id, seed_number, index]).hash()


# Keep the source's exact alpha at every mip, including the smallest levels.
static func card_coverage(image: Image) -> Image:
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	var rgba := image.get_data()
	var alpha := PackedByteArray()
	alpha.resize(rgba.size() >> 2)
	for i in alpha.size():
		alpha[i] = rgba[4 * i + 3]
	return Image.create_from_data(image.get_width(), image.get_height(), image.has_mipmaps(),
			Image.FORMAT_R8, alpha)


func load_config(library: MaterialLibrary, path := CONFIG_PATH, forest := false) -> bool:
	return configure(JSON.parse_string(FileAccess.get_file_as_string(path)), library, forest)


func configure(entries: Variant, library: MaterialLibrary, forest := false) -> bool:
	if not entries is Dictionary:
		return _invalid("<table>", "expected an object")
	var key := &"forest_cache" if forest else &"island_prop_cache"
	var cache: Dictionary = library.get_meta(key, {})
	var reuse: bool = cache.get("entries") == entries and cache.get("native_grass") == native_grass
	for id: String in entries:
		if not _validate(id, entries[id], library):
			return false
		if forest and (entries[id].kind != "tree" or entries[id].shape.type != id):
			return _invalid(id, "expected a matching forest species")
		if reuse:
			continue
		if entries[id].has("adult_variant") and _oak == null:
			var oak := OakParts.new()
			if not oak.load_parts():
				return _invalid(id, "could not load oak templates")
			_oak = oak
		if entries[id].kind == "furniture":
			if _furniture == null:
				var builder := FurnitureParts.new()
				if not builder.load_parts():
					return _invalid(id, "could not load furniture templates")
				_furniture = builder
		elif _beach == null:
			var beach := BeachParts.new()
			if not beach.load_parts():
				return _invalid(id, "could not load Blender mesh parts")
			_beach = beach
	var variants: Dictionary[String, Array] = {}
	for id: String in entries:
		var entry: Dictionary = entries[id]
		var recipe_variants: Array[Array] = []
		if entry.kind == "tree" and entry.shape.type in ["pine", "shore_pine"]:
			var foliage := library.get_material(entry.materials.crown)
			if forest and entry.shape.type == "pine":
				foliage.set_shader_parameter(&"pine_aspect", entry.shape.get("needle_aspect", 0.57))
			if not foliage.has_meta(&"needle_atlas"):
				var atlas: Texture2D = cache.get("needles")
				if not atlas:
					var image := preload("res://scripts/environment/woodland_crown.gd").needle_atlas()
					atlas = ImageTexture.create_from_image(image)
					cache.pine_mask = ImageTexture.create_from_image(card_coverage(image))
					cache.needles = atlas
				foliage.set_shader_parameter(&"pine_needles", atlas)
				foliage.set_shader_parameter(&"pine_mask", cache.pine_mask)
				foliage.set_meta(&"needle_atlas", atlas)
		elif entry.kind == "tree" and entry.shape.type == "willow":
			var foliage := library.get_material(entry.materials.crown)
			if not foliage.has_meta(&"willow_atlas"):
				var atlas: Texture2D = cache.get("willow")
				if not atlas:
					var image := preload("res://scripts/environment/woodland_crown.gd").willow_atlas()
					atlas = ImageTexture.create_from_image(image)
					cache.willow_mask = ImageTexture.create_from_image(card_coverage(image))
					cache.willow = atlas
				foliage.set_shader_parameter(&"willow_sprays", atlas)
				foliage.set_shader_parameter(&"willow_mask", cache.willow_mask)
				foliage.set_meta(&"willow_atlas", atlas)
		elif entry.kind == "tree" and entry.shape.type == "oak":
			var foliage := library.get_material(entry.materials.crown)
			if not foliage.get_shader_parameter(&"oak_mask"):
				if not cache.has("oak_mask"):
					cache.oak_mask = ImageTexture.create_from_image(card_coverage(OakParts.SPRAYS.get_image()))
				foliage.set_shader_parameter(&"oak_mask", cache.oak_mask)
			foliage.set_shader_parameter(&"oak_sprays", OakParts.SPRAYS)
			foliage.set_shader_parameter(&"oak_leaf_detail", OakParts.LEAF_DETAIL)
			foliage.set_shader_parameter(&"oak_lobes", OakParts.LOBES)
			foliage.set_shader_parameter(&"oak_lobes_detail", OakParts.LOBES_DETAIL)
		if reuse:
			continue
		for index in int(entry["variant_count"]):
			var seed_value := variant_seed(id, int(entry["seed"]), index)
			var meshes: Dictionary
			if entry.kind == "furniture":
				meshes = _furniture.build(entry, seed_value, index)
			elif entry.get("adult_variant", -1) == index:
				meshes = _oak.build(entry, seed_value, index, forest)
			else:
				_beach.native_grass = native_grass
				meshes = _beach.build_variant(entry, seed_value, index, forest)
			if forest:
				var cards := preload("res://scripts/environment/tree_cards.gd").new()
				var levels := cards.build(meshes.crown.front(), id, variant_seed(id, 0, index), entry.shape)
				if levels.is_empty():
					return false
				levels.back().set_meta(&"volume_source", meshes.crown.back())
				meshes.crown = levels
			var parts: Array[Dictionary] = []
			for part: String in PARTS_BY_KIND[entry["kind"]]:
				parts.append({"mesh": meshes[part][0], "levels": meshes[part],
						"lod_role": entry.kind if part == "body" else part,
						"material_id": entry["materials"][part]})
			recipe_variants.append(parts)
		variants[id] = recipe_variants
	# Keep a pristine template. Mounting trees adds contact shapes to mesh metadata.
	if reuse:
		_variants = cache.variants.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)
	else:
		_variants = variants
		if library.has_meta(key):
			cache.native_grass = native_grass
			cache.entries = entries.duplicate(true)
			cache.variants = variants.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)
	cache.hit = reuse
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
		return _invalid(id, "kind: unsupported recipe family")
	var shape_field := FurnitureParts.invalid_field(entry.get("shape")) if kind == "furniture" \
			else BeachParts.invalid_field(kind, entry.get("shape"))
	if not shape_field.is_empty():
		return _invalid(id, "invalid shape." + shape_field)
	for field: String in INTEGER_RANGES:
		if field == "blades" and kind != "grass":
			continue
		var bounds: Array = INTEGER_RANGES[field]
		if not _is_whole_number(entry.get(field), bounds[0], bounds[1]):
			return _invalid(id, "%s: expected an integer in %d..%d" % [field, bounds[0], bounds[1]])
	if entry.has("adult_variant") and (kind != "tree" or entry.shape.type != "oak"
			or not _is_whole_number(entry.adult_variant, 0, int(entry.variant_count) - 1)):
		return _invalid(id, "adult_variant: expected an existing oak variant index")
	if entry.has("adult_crown") and (not entry.has("adult_variant") or entry.adult_crown not in ["sprays", "lobes"]):
		return _invalid(id, "adult_crown: expected sprays or lobes on an adult oak")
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


func _invalid(id: String, reason: String) -> bool:
	push_error("Prop recipe '%s': %s" % [id, reason])
	return false
