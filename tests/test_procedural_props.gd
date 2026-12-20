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
	for id: String in ["meadow", "reed", "tuft", "stone", "palm"]:
		ok = _check_variants(id, recipes, rebuilt) and ok
	ok = _check_meadow() and ok
	ok = _check_coast() and ok
	ok = _check_shingle(recipes, library) and ok
	ok = _check_inland(library, entries.deadwood.shape) and ok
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


func _check_meadow() -> bool:
	var island := preload("res://scripts/environment/islet_graybox.gd").new()
	# A flat, dry terrace isolates scatter from the lake and shoreline cutoffs.
	island._terrace = Vector3.UP
	var props := preload("res://scripts/environment/island_props.gd").new()
	props._host = island
	props._seed = 2485
	var center := island.ORIGIN
	var patch := {"grass_patches": [[center.x, center.y, 1.0, 1.0]],
			"flower_groups_xz": [], "land_stones_xz": []}
	var samples := props._meadow(patch, Vector2.ZERO)
	var repeated := props._meadow(patch, Vector2.ZERO)
	props._level = 1.0
	var submerged := props._meadow(patch, Vector2.ZERO)
	island.free()
	if samples != repeated or not submerged.is_empty():
		return false
	# The patch should read as a single mass with shorter shoots along its edge.
	var core := 0
	var rim := 0
	var core_size := 0.0
	var rim_size := 0.0
	for sample in samples:
		var at: Vector3 = sample.transform.origin
		var radius := Vector2(at.x, at.z).distance_to(center)
		if sample.asset != "meadow" or radius > 1.0:
			return false
		if radius < 0.4:
			core += 1
			core_size += sample.transform.basis.x.length()
		elif radius > 0.68:
			rim += 1
			rim_size += sample.transform.basis.x.length()
	return core > 0 and rim > 0 and core_size / core > rim_size / rim


func _check_coast() -> bool:
	var island := preload("res://scripts/environment/islet_graybox.gd").new()
	island._island_scale = 2.0
	island._stretch = Vector2(3.8, 2.25)
	island._terrace = Vector3(-14, 1, 3)
	var props := preload("res://scripts/environment/island_props.gd").new()
	props._host = island
	props._seed = 2485
	var center := island.scale_point(Vector2(-0.64, -0.18))
	var reef: Array[Dictionary] = []
	var repeat_reef: Array[Dictionary] = []
	var samples := props._strandline(center, reef)
	var repeated := props._strandline(center, repeat_reef)
	island.free()
	if samples != repeated or reef != repeat_reef:
		return false
	var palms: Array[Vector3] = []
	var shells: Array[Vector3] = []
	var stones: Array[Vector3] = []
	for sample in samples:
		var pos: Vector3 = sample.transform.origin
		match sample.asset:
			"palm":
				palms.append(pos)
			"shell":
				shells.append(pos)
			"boulder":
				stones.append(pos)
	# Verify neighbouring trees and shell beds, not just the island-wide prop count.
	for pos in palms:
		if not palms.any(func(p: Vector3) -> bool: return p != pos and p.distance_to(pos) < 2.0):
			return false
	var beds := 0
	for pos in stones:
		if shells.filter(func(p: Vector3) -> bool: return p.distance_to(pos) < 0.6).size() >= 3:
			beds += 1
	return (palms.size() > 4 and beds > 1 and reef.any(func(s): return s.asset == "fault")
			and reef.any(func(s): return s.asset == "terrace"))


func _check_shingle(recipes: PropRecipes, library: MaterialLibrary) -> bool:
	var props := preload("res://scripts/environment/island_props.gd").new()
	var shells: Array[Dictionary] = []
	for x in [-0.75, 0.75]:
		shells.append({"asset": "shell", "seed": 0,
				"transform": Transform3D(Basis.IDENTITY, Vector3(x, 0.03, 0))})
	props._seat_shingle(shells, PlaneMesh.new().generate_triangle_mesh())
	if not is_zero_approx(shells[0].transform.origin.y):
		return false
	var group := MeshBatch.group_placements(shells, recipes, library)[0]
	var node := MeshBatch.build_group(group)
	var controller := preload("res://scripts/environment/prop_lod.gd").new()
	var batch := controller.track(node.multimesh, group, true)
	var view: Array[Plane] = [Plane(Vector3.RIGHT, 0.0)]
	batch.filter_visible(view, Vector3.LEFT, -9.0)
	var ok := batch.multi.visible_instance_count == 1 and batch.active[0] == 0
	batch.filter_visible([], Vector3.LEFT, -9.0)
	ok = ok and batch.multi.visible_instance_count == 2 and batch.multi.mesh == group.mesh
	controller.free()
	node.free()
	return ok


func _check_inland(library: MaterialLibrary, wood: Dictionary) -> bool:
	var island := preload("res://scripts/environment/islet_graybox.gd").new()
	var props := preload("res://scripts/environment/island_props.gd").new()
	props._host = island
	var env: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/environment.json"))
	island._island_scale = 2.0
	island._stretch = Vector2(env.west.stretch[0], env.west.stretch[1])
	var den: Array = env.west.den_origin
	island._terrace = Vector3(den[0], den[1], den[2])
	for group in [env.grass_patches, env.land_stones_xz]:
		for anchor in group:
			var p := island.scale_point(Vector2(anchor[0], anchor[1]))
			anchor[0] = p.x
			anchor[1] = p.y
	island._build_land(env, library.get_material("islet_sand"))
	var ground: TriangleMesh = island.get_node("SandPoint").mesh.generate_triangle_mesh()
	var first := props.Understory.new()
	var replay := props.Understory.new()
	var blocked := props.Understory.new()
	first.scatter(island, env, ground, props._coast_clear, wood)
	replay.scatter(island, env, ground, props._coast_clear, wood)
	blocked.scatter(island, env, ground, func(_p, _margin): return false, wood)
	var ok := (first.reeds == replay.reeds and first.logs == replay.logs and first.shrubs == replay.shrubs
			and first.mushrooms == replay.mushrooms and blocked.contacts.is_empty()
			and first.shrubs.size() > 1 and first.logs.size() >= 3 and first.mushrooms.size() >= 3
			and first.reeds.size() > 1)
	for sample in first.reeds:
		var foot: Vector3 = sample.transform.origin
		var bank := ((Vector2(foot.x, foot.z) - island.ORIGIN) / island.LAKE_RADII).length()
		ok = ok and bank >= 1.0 and bank <= 1.10 and foot.y > env.water.level - 0.04
	for cap in first.mushrooms:
		var near_wood := false
		for log_sample in first.logs:
			var tr: Transform3D = log_sample.transform
			var end := tr * Vector3(0, wood.height, 0)
			var nearest := Geometry3D.get_closest_point_to_segment(cap.origin, tr.origin, end)
			near_wood = near_wood or nearest.distance_to(cap.origin) < 0.85
		ok = ok and near_wood
	island.free()
	return ok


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
