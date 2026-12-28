extends RefCounted

## Static props, one shared variant pool per site. Poses are rigid and in site metres.
const Recipes = preload("res://scripts/environment/prop_recipes.gd")
const Library = preload("res://scripts/materials/material_library.gd")
const Batch = preload("res://scripts/environment/mesh_batch.gd")
const CONFIG := "res://data/props/furniture.tres"

var recipes := Recipes.new()
var materials := Library.new()


func load_config() -> bool:
	if not materials.load_config(Library.CONFIG_PATH, ["outpost_masonry", "outpost_wood"]):
		return false
	for id in ["outpost_masonry", "outpost_wood"]:
		var material := materials.get_material(id)
		material.set_shader_parameter("use_vertex_tint", true)
		material.set_shader_parameter("joinery", 1.0 if id == "outpost_wood" else 2.0)
		material.set_shader_parameter("joinery_uv", true)
	return recipes.load_config(materials, CONFIG)


func mesh(asset: String, placement_seed: int) -> ArrayMesh:
	return recipes.get_parts(asset, placement_seed)[0].mesh


func place(asset: String, placement_seed: int, center: Vector3, basis: Basis) -> Dictionary:
	var source := mesh(asset, placement_seed)
	var bounds := source.get_aabb()
	var pose := Transform3D(basis, center - basis * bounds.get_center())
	return {"asset": asset, "seed": placement_seed, "transform": pose, "box": pose * bounds}


func contacts(samples: Array[Dictionary]) -> Array[PackedVector3Array]:
	# Keep hollows, narrow legs and trim. Do not apply the village box size filter.
	var chunks: Array[PackedVector3Array] = []
	for sample in samples:
		var source := mesh(sample.asset, sample.seed)
		chunks.append(sample.transform * source.get_faces())
	return chunks


func attach(host: Node3D, samples: Array[Dictionary]) -> void:
	for group in Batch.group_placements(samples, recipes, materials):
		var node := Batch.build_group(group)
		node.name = "Furniture"
		host.add_child(node, true)
