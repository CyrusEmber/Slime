extends RefCounted

const MaterialLibrary = preload("res://scripts/materials/material_library.gd")
const PropRecipes = preload("res://scripts/environment/prop_recipes.gd")
const TREES := "res://data/mainland_trees.json"


## One pool per material library, shared by terrain cells, POIs and sites.
static func tree_recipes(library: MaterialLibrary) -> PropRecipes:
	if library.has_meta(&"mainland_trees"):
		return library.get_meta(&"mainland_trees")
	var recipes := PropRecipes.new()
	if not recipes.load_config(library, TREES) or not recipes.prepare_canopies():
		return null
	library.set_meta(&"mainland_trees", recipes)
	return recipes


## Only the rigid wood gets a collider. Foliage moves independently.
static func attach_trees(host: Node3D, samples: Array[Dictionary], library: MaterialLibrary,
		physics: bool, extra_layers := 0) -> bool:
	if samples.is_empty():
		return true
	var recipes := tree_recipes(library)
	if not recipes:
		return false
	var groups := group_placements(samples, recipes, library)
	if groups.is_empty():
		return false
	var trees := Node3D.new()
	trees.name = "Trees"
	host.add_child(trees)
	for group in groups:
		var batch := build_group(group)
		batch.layers |= extra_layers
		batch.extra_cull_margin = 0.25
		trees.add_child(batch)
		if not physics or group.lod_role != "trunk":
			continue
		var proxy: ArrayMesh = group.levels.back()
		var contacts: Array[Shape3D] = []
		var center := Vector3.ZERO
		if proxy.has_meta(&"trunk_capsule"):
			contacts.append(proxy.get_meta(&"trunk_capsule"))
			center = proxy.get_meta(&"trunk_center")
		else:
			contacts.assign(_wood_contacts(proxy))
		for pose: Transform3D in group.transforms:
			var body := StaticBody3D.new()
			body.collision_layer = PhysicsLayers.SOLID_WORLD
			body.set_meta(&"surface_material", &"wood")
			body.transform = Transform3D(pose.basis.orthonormalized(), pose.origin)
			for shape in contacts:
				var collider := CollisionShape3D.new()
				collider.shape = shape
				collider.scale = pose.basis.get_scale()
				collider.position = center * collider.scale
				body.add_child(collider)
			trees.add_child(body)
	return true


## Keep each triangle intact and avoid one tall Jolt bound over the entire tree.
static func _wood_contacts(proxy: ArrayMesh) -> Array[ConcavePolygonShape3D]:
	if proxy.has_meta(&"wood_contacts"):
		return proxy.get_meta(&"wood_contacts")
	var faces := proxy.get_faces()
	var bins := {}
	for i in range(0, faces.size(), 3):
		var y := (faces[i].y + faces[i + 1].y + faces[i + 2].y) / 3.0
		var section := maxi(0, floori(y / 2.5))
		if not bins.has(section):
			bins[section] = PackedVector3Array()
		bins[section].append_array(faces.slice(i, i + 3))
	var contacts: Array[ConcavePolygonShape3D] = []
	for section: PackedVector3Array in bins.values():
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(section)
		contacts.append(shape)
	proxy.set_meta(&"wood_contacts", contacts)
	return contacts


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
