extends RefCounted

const MaterialLibrary = preload("res://scripts/materials/material_library.gd")
const PropRecipes = preload("res://scripts/environment/prop_recipes.gd")


static func group_placements(
		placements: Array[Dictionary], recipes: PropRecipes, library: MaterialLibrary
) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	var group_indices := {}
	for placement in placements:
		var parts := recipes.get_parts(placement["asset"], placement["seed"])
		if parts.is_empty():
			return []
		for part in parts:
			var mesh: Mesh = part["mesh"]
			var material_id: String = part["material_id"]
			var key := [mesh, material_id, placement.get("lod_group", "")]
			if not group_indices.has(key):
				var material := library.get_material(material_id)
				if material == null:
					return []
				group_indices[key] = groups.size()
				groups.append({
					"mesh": mesh,
					"levels": part["levels"],
					"lod_role": part.lod_role,
					"lod_group": placement.get("lod_group", ""),
					"material": material,
					"transforms": [] as Array[Transform3D],
					"tints": PackedColorArray(),
					"custom_data": PackedColorArray(),
					"has_tint": false,
					"has_custom_data": false,
				})
			var group := groups[group_indices[key]]
			group["transforms"].append(placement["transform"])
			group["tints"].append(placement.get("tint", Color.WHITE))
			group["custom_data"].append(placement.get("custom_data", Color(0, 0, 0, 0)))
			group["has_tint"] = group["has_tint"] or placement.has("tint")
			group["has_custom_data"] = group["has_custom_data"] or placement.has("custom_data")
	return groups


## Reuse a single mesh from an existing asset with the same visibility and batching path.
static func fixed_group(mesh: ArrayMesh, transforms: Array[Transform3D], role: String) -> Dictionary:
	return {
		"mesh": mesh, "levels": [mesh] as Array[ArrayMesh], "transforms": transforms,
		"material": mesh.surface_get_material(0),
		"lod_role": role, "lod_group": "", "has_tint": false, "has_custom_data": false,
		"tints": PackedColorArray(), "custom_data": PackedColorArray(),
	}


static func build_group(group: Dictionary) -> MultiMeshInstance3D:
	var tints: PackedColorArray = group["tints"] if group["has_tint"] else PackedColorArray()
	var custom: PackedColorArray = (
			group["custom_data"] if group["has_custom_data"] else PackedColorArray())
	return build(group["mesh"], group["material"], group["transforms"], tints, custom)


static func build(
		mesh: Mesh, material: Material, transforms: Array[Transform3D],
		tints := PackedColorArray(), custom_data := PackedColorArray()
) -> MultiMeshInstance3D:
	var count := transforms.size()
	if (not tints.is_empty() and tints.size() != count
			or not custom_data.is_empty() and custom_data.size() != count):
		push_error("MeshBatch: instance channel length must match the transform count")
		return null
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = not tints.is_empty()
	batch.use_custom_data = not custom_data.is_empty()
	batch.mesh = mesh
	batch.instance_count = count
	for index in count:
		batch.set_instance_transform(index, transforms[index])
		if batch.use_colors:
			batch.set_instance_color(index, tints[index])
		if batch.use_custom_data:
			batch.set_instance_custom_data(index, custom_data[index])
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.material_override = material
	return node
