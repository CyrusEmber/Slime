extends "res://tests/batch_case.gd"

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
		_case_done(1)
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
	ok = _check_trees(library) and ok
	print("PASS_PROCEDURAL_PROPS=", ok)
	_case_done(0 if ok else 1)


func _check_trees(library: MaterialLibrary) -> bool:
	var recipes := PropRecipes.new()
	var rebuilt := PropRecipes.new()
	if not recipes.load_config(library, MeshBatch.TREES) or not rebuilt.load_config(library, MeshBatch.TREES):
		return false
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MeshBatch.TREES))
	var forest := MeshBatch.tree_recipes(library)
	if not forest or forest != MeshBatch.tree_recipes(library):
		return false
	var foliage := library.get_material("beach_frond")
	var willow := preload("res://scripts/environment/woodland_crown.gd").willow_atlas()
	var mask := PropRecipes.card_coverage(willow)
	var pixels := willow.get_data()
	var coverage := mask.get_data()
	if mask.get_format() != Image.FORMAT_R8 or mask.get_size() != willow.get_size() \
			or mask.get_mipmap_count() != willow.get_mipmap_count() or coverage.size() * 4 != pixels.size():
		return false
	for i in coverage.size():
		if coverage[i] != pixels[i * 4 + 3]:
			push_error("Card coverage changed at texel %d" % i)
			return false
	for key in [&"pine_mask", &"willow_mask", &"oak_mask"]:
		if not foliage.get_shader_parameter(key) is Texture2D:
			push_error("Missing coverage texture %s" % key)
			return false
	if not foliage.has_meta(&"willow_atlas") or not willow.has_mipmaps():
		push_error("Willow needs its own mipmapped sprays")
		return false
	var left := willow.get_region(Rect2i(0, 0, 256, 128))
	var right := willow.get_region(Rect2i(256, 0, 256, 128))
	if left.get_used_rect().size.x < 190 or right.get_used_rect().size.x < 190 or left.get_data() == right.get_data():
		push_error("Expected two distinct willow sprays")
		return false
	if not _pine_coverage(table.pine, library, forest):
		push_error("Pine whorl sampling or ecological bounds changed")
		return false
	if not _field_oak_study(table.oak):
		return false
	var alternate := PropRecipes.new()
	var alternate_rebuilt := PropRecipes.new()
	var settings: Dictionary = table.oak.duplicate(true)
	settings.adult_crown = "sprays" if settings.get("adult_crown", "sprays") == "lobes" else "lobes"
	if not alternate.configure({"oak": settings}, library):
		return false
	if not alternate_rebuilt.configure({"oak": settings}, library):
		return false
	for id in ["oak", "pine", "cypress", "willow", "shore_pine"]:
		var variants := int(table[id].variant_count)
		if not _check_variants(id, recipes, rebuilt, variants):
			return false
		for i in variants:
			var parts := recipes.get_parts(id, i)
			if not _forest_cards(parts, forest.get_parts(id, i), id, i, table[id].shape):
				push_error("Invalid forest canopy %s %d" % [id, i])
				return false
			if parts.size() != 2 or parts[0].lod_role != "trunk" or parts[1].lod_role != "crown":
				return false
			if not parts[0].mesh.get_meta("part_ranges").has_all(["bark", "root"]):
				return false
			for wood_level: ArrayMesh in parts[0].levels:
				var grain = wood_level.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
				var tag: int = {"oak": 4, "pine": 5, "shore_pine": 6, "willow": 7, "cypress": 8}[id]
				if grain == null or grain[0].x != tag or grain[0].y < 2.0:
					push_error("Missing trunk grain for %s variant %d" % [id, i])
					return false
			if not parts[1].mesh.get_meta("part_ranges").has("blade"):
				return false
			for part in parts:
				if part.levels.size() != 3 or part.mesh != part.levels.front():
					return false
			var wood: AABB = parts[0].mesh.get_aabb()
			var leaves: AABB = parts[1].mesh.get_aabb()
			if wood.position.y >= 0 or not wood.intersects(leaves) or leaves.position.y <= 0:
				return false
			if id == "willow":
				if leaves.position.y > 1.3 or leaves.size.x < 3.0:
					return false
			elif id == "shore_pine":
				# The root flare is asymmetric. Check the upper stem itself.
				var top := Vector3.ZERO
				var count := 0
				for point: Vector3 in parts[0].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					if point.y > wood.end.y * 0.8:
						top += point
						count += 1
				if count == 0 or top.x / count < 1.0 or leaves.get_center().x < 1.5:
					return false
			elif (leaves.size.x > leaves.size.y) != (id == "oak"):
				return false
			if id == "pine" or (id == "oak" and i != table.oak.adult_variant):
				if not _woodland(parts[1].levels, id == "pine"):
					return false
			if id == "oak" and i == table.oak.adult_variant:
				if not _adult_oak(parts, rebuilt.get_parts(id, i)) or not _oak_collision(library, i):
					return false
				var other := alternate.get_parts(id, i)
				if not _adult_oak(other, alternate_rebuilt.get_parts(id, i)):
					return false
				if _geometry(parts[0].mesh) != _geometry(other[0].mesh):
					return false
				if parts[1].mesh.get_meta("part_ranges").has("lobe") == other[1].mesh.get_meta("part_ranges").has("lobe"):
					return false
		print("TREE ", id, " variants=", variants)
	return true


func _pine_coverage(row: Dictionary, library: MaterialLibrary, forest: PropRecipes) -> bool:
	const Cards := preload("res://scripts/environment/tree_cards.gd")
	var builder := PropRecipes.BeachParts.new()
	if not builder.load_parts():
		return false
	var entry: Dictionary = row.duplicate(true)
	var seed_value := PropRecipes.variant_seed("pine", int(row.seed), 0)
	for tiers in range(4, 15):
		entry.shape.branches = tiers
		var meshes := builder.build_variant(entry, seed_value, 0, true)
		if meshes.crown.size() != 1:
			return false
		var source: ArrayMesh = meshes.crown.front()
		var rings: Array[PackedVector3Array] = source.get_meta(&"pine_whorls")
		var order := Cards.pine_order(rings)
		var arms := 0
		for ring in rings:
			arms += ring.size() / 2
		for stride: int in [1, 4, 16]:
			var seen := {}
			var layers := {}
			var slots := 0
			for i in range(0, order.size(), stride):
				if i % Cards.LEADER_INTERVAL != 0:
					seen[order[i]] = true
					layers[order[i].x] = true
					slots += 1
			if layers.size() != tiers or seen.size() != mini(arms, slots):
				return false
	entry.shape.branches = row.shape.branches
	entry.shape.card_scale = 0.6
	entry.shape.spray_spread = 0.35
	var alternate := PropRecipes.new()
	entry.variant_count = 1
	if not alternate.configure({"pine": entry}, library, true):
		return false
	var a: Mesh = forest.get_parts("pine", 0).back().mesh
	var b: Mesh = alternate.get_parts("pine", 0).back().mesh
	if a.get_aabb() == b.get_aabb() or a.get_meta(&"placement_bounds") != b.get_meta(&"placement_bounds"):
		return false
	for control in ["card_scale", "spray_spread", "needle_aspect", "droop", "taper"]:
		var invalid: Dictionary = entry.shape.duplicate()
		invalid[control] = -1
		if builder.invalid_field("tree", invalid) != control:
			return false
	return true


func _forest_cards(source: Array, runtime: Array, species: String, variant: int, shape: Dictionary) -> bool:
	if source[0].mesh.get_faces() != runtime[0].mesh.get_faces():
		return false
	var original: ArrayMesh = runtime[0].levels.back()
	var wood: Array = original.get_meta(&"forest_trunks", [])
	if wood.size() != 2 or source[0].levels.back().get_faces() != original.get_faces():
		return false
	var limit := original.surface_get_array_len(0)
	var forked := species in ["oak", "willow"]
	var budgets := [136, 36] if forked else [72, 24]
	for tier in wood.size():
		var proxy: ArrayMesh = wood[tier]
		var triangles := proxy.get_faces().size() / 3
		if triangles != budgets[tier]:
			push_error("%s variant %d trunk tier %d has %d triangles" % [species, variant, tier, triangles])
			return false
		var arrays := proxy.surface_get_arrays(0)
		var count := proxy.surface_get_array_len(0)
		if count >= limit or proxy.get_aabb().size.y < original.get_aabb().size.y * 0.95:
			return false
		for channel in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR, Mesh.ARRAY_NORMAL]:
			if arrays[channel] == null or arrays[channel].size() != count:
				return false
		limit = count
	var levels: Array = runtime[1].levels
	var builder := preload("res://scripts/environment/tree_cards.gd").new()
	var baked := builder.build(source[1].mesh, species, PropRecipes.variant_seed(species, 0, variant), shape)
	var expected: int = {"oak": 1668, "pine": 960, "cypress": 540, "willow": 1870, "shore_pine": 960}[species]
	var reference: PackedFloat32Array
	for level in 3:
		var mesh: ArrayMesh = levels[level]
		if mesh.get_meta(&"placement_bounds") != source[1].mesh.get_aabb() or mesh.get_faces().size() != expected * 6:
			return false
		var data := mesh.surface_get_arrays(0)
		if data != baked[level].surface_get_arrays(0):
			push_error("Runtime cards differ from full source at level %d" % level)
			return false
		var centers: PackedFloat32Array = data[Mesh.ARRAY_CUSTOM0]
		var tags: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
		if centers.size() != expected * 16:
			return false
		var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		var seen := {}
		var last_height := INF
		for offset in range(0, indices.size(), 6):
			var first := indices[offset]
			if first % 4 != 0 or seen.has(first) or centers[4 * first + 1] > last_height:
				return false
			seen[first] = true
			last_height = centers[4 * first + 1]
			for corner in 6:
				if indices[offset + corner] != first + [0, 1, 2, 0, 2, 3][corner]:
					return false
		if level == 0:
			reference = centers
			if species == "willow":
				var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
				var fixed := false
				var flexible := false
				for color in colors:
					fixed = fixed or color.a < 0.01
					flexible = flexible or color.a > 0.99
				if not fixed or not flexible:
					push_error("Willow sprays need fixed shoulders and flexible tips")
					return false
		for i in expected:
			var first := i * 16
			var parent := first << (level * 2)
			for k in 3:
				if centers[first + k] != reference[parent + k]:
					return false
			if centers[first + 3] <= 0 or tags[i * 4].x != 4 or (tags[i * 4].y < 2) != (species == "oak"):
				return false
			if (tags[i * 4].y >= 8.0) != (species in ["pine", "shore_pine"]):
				return false
			if (tags[i * 4].y in [2.0, 3.0]) != (species == "willow"):
				return false
			if species == "pine" and level == 0:
				var bounds: AABB = mesh.get_meta(&"placement_bounds")
				if centers[first + 1] > bounds.end.y - bounds.size.y * 0.1:
					if Vector2(centers[first], centers[first + 2]).length() > 0.6:
						return false
		expected = ceili(expected / 4.0)
	return levels.back().get_meta(&"volume_source").get_faces() == source[1].levels.back().get_faces()


func _field_oak_study(row: Dictionary) -> bool:
	var oak := preload("res://scripts/environment/field_oak_study.gd").new()
	if not oak.load_parts():
		return false
	var seed_value := PropRecipes.variant_seed("oak", int(row.seed), 0)
	var pair := oak.specimen(row.shape, seed_value)
	var repeated := oak.specimen(row.shape, seed_value)
	for i in 2:
		if _geometry(pair[i]) != _geometry(repeated[i]):
			return false
		var faces := pair[i].get_faces()
		for j in range(0, faces.size(), 3):
			var normal := (faces[j + 1] - faces[j]).cross(faces[j + 2] - faces[j])
			if not normal.is_finite() or normal.length_squared() == 0:
				return false
	var wood: Dictionary = pair[0].get_meta("part_ranges")
	var leaves: Dictionary = pair[1].get_meta("part_ranges")
	if not wood.has_all(["root", "limb", "branch", "twig"]) or not leaves.has_all(["blade", "fork", "oak_leaf"]):
		return false
	var tags: PackedVector2Array = pair[1].surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	var dark := 3.0
	var bright := 2.0
	for tag in tags:
		dark = minf(dark, tag.x)
		bright = maxf(bright, tag.x)
	return (pair[0].get_aabb().intersects(pair[1].get_aabb()) and wood.twig.size() > wood.branch.size()
			and wood.branch.size() > wood.limb.size() and bright - dark > 0.3)


func _woodland(levels: Array, pine: bool) -> bool:
	var ranges: Dictionary = levels[0].get_meta("part_ranges")
	if ranges.get("twig", []).is_empty() or ranges.blade.is_empty():
		return false
	var previous := 2147483647
	for level in levels.size():
		var arrays: Array = levels[level].surface_get_arrays(0)
		var data: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		if data.is_empty() or data.size() >= previous or arrays[Mesh.ARRAY_TANGENT].size() != data.size() * 4:
			return false
		previous = data.size()
		var tiles := {}
		for uv in data:
			if uv.y == 8 and level == 0:
				continue
			if uv.x < 2 or uv.x > 3 or uv.y not in ([6.0, 7.0] if pine else [0.0, 1.0]):
				return false
			tiles[uv.y] = true
		if tiles.size() != 2:
			return false
	return true


func _adult_oak(parts: Array[Dictionary], repeated: Array[Dictionary]) -> bool:
	var wood: ArrayMesh = parts[0].mesh
	var crown: ArrayMesh = parts[1].mesh
	var ranges: Dictionary = wood.get_meta("part_ranges")
	if not ranges.has_all(["root", "limb", "branch", "twig"]):
		return false
	if ranges.twig.size() <= ranges.branch.size() or ranges.branch.size() <= ranges.limb.size():
		return false
	var foliage: Dictionary = crown.get_meta("part_ranges")
	var blades: Array = foliage.blade
	var hybrid := foliage.has("lobe")
	if not hybrid and blades.size() < ranges.twig.size() * 4:
		return false
	for i in parts.size():
		var mesh: Mesh = parts[i].mesh
		if _geometry(mesh) != _geometry(repeated[i].mesh):
			return false
		var arrays := mesh.surface_get_arrays(0)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		if uvs.size() != positions.size():
			return false
		for j in range(0, positions.size(), 3):
			var normal := (positions[j + 2] - positions[j]).cross(positions[j + 1] - positions[j])
			if not normal.is_finite() or normal.length_squared() == 0:
				return false
			for k in 3:
				if not uvs[j + k].is_finite() or (i == 0 and absf(uvs[j + k].x - uvs[j].x) > 0.501):
					return false
		if i == 1:
			var forks: Array = foliage.get("fork", [])
			if forks.is_empty() or forks.size() % 2:
				return false
			if hybrid:
				if not _oak_lobes(arrays, foliage, ranges.twig.size()):
					return false
			elif blades.size() + forks.size() / 2 != ranges.twig.size() * 6:
				return false
			if not _oak_atlas(arrays, blades, forks) or not _oak_sprays(arrays, blades):
				return false
	var triangles := (wood.get_faces().size() + crown.get_faces().size()) / 3
	print("OAK sprays=", blades.size(), " triangles=", triangles)
	return triangles <= 10000 and wood.has_meta(&"trunk_capsule") and not wood.has_meta(&"wood_contacts")


func _oak_lobes(arrays: Array, foliage: Dictionary, shoots: int) -> bool:
	if not foliage.has("oak_leaf") or foliage.lobe.size() * 2 != shoots or foliage.oak_leaf.size() != shoots:
		return false
	if foliage.blade.size() != shoots or foliage.fork.size() != shoots * 4:
		return false
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var markers: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	for span: Vector2i in foliage.lobe + foliage.oak_leaf:
		var volume := markers[span.x].y == 4
		if span.y != (60 if volume else 42):
			return false
		var edges := {}
		for i in range(span.x, span.x + span.y, 3):
			if is_zero_approx((uv[i + 1] - uv[i]).cross(uv[i + 2] - uv[i])):
				return false
			for k in 3:
				if not normals[i + k].is_normalized() or markers[i + k].y != (4 if volume else 5):
					return false
				var a := positions[i + k]
				var b := positions[i + (k + 1) % 3]
				var edge := [a, b] if a < b else [b, a]
				edges[edge] = edges.get(edge, 0) + 1
		# The UV seam must not split the lobe. The real leaf has a free rim.
		if volume and (edges.size() != 30 or edges.values().count(2) != 30):
			return false
		if not volume and edges.values().count(1) != 14:
			return false
	return true


func _oak_atlas(arrays: Array, blades: Array, forks: Array) -> bool:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var marker: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	if tangents.size() != vertices.size() * 4:
		return false
	var tiles := {}
	var darkest := 3.0
	var lightest := 2.0
	for span: Vector2i in blades + forks:
		var tag := marker[span.x]
		if tag.x < 2 or tag.x > 3 or tag.y not in [0.0, 1.0, 2.0, 3.0]:
			return false
		if span.y != (24 if tag.y < 2 else 12):
			return false
		tiles[tag.y] = true
		darkest = minf(darkest, tag.x)
		lightest = maxf(lightest, tag.x)
		for j in range(span.x, span.x + span.y):
			if marker[j] != tag or uvs[j] != uvs[j].clamp(Vector2.ZERO, Vector2.ONE):
				return false
			var k := 4 * j
			var tangent := Vector3(tangents[k], tangents[k + 1], tangents[k + 2])
			if not normals[j].is_normalized() or not tangent.is_normalized() or absf(tangents[k + 3]) != 1.0:
				return false
	for i in range(0, forks.size(), 2):
		# The first two corners on the UV0 root edge straddle the twig socket.
		var a: int = forks[i].x
		var b: int = forks[i + 1].x
		var root_a := vertices[a].lerp(vertices[a + 2], 0.5)
		var root_b := vertices[b].lerp(vertices[b + 2], 0.5)
		if root_a.distance_to(root_b) > 0.0001:
			return false
		var side_a := vertices[a].direction_to(vertices[a + 2])
		var side_b := vertices[b].direction_to(vertices[b + 2])
		if absf(side_a.dot(side_b)) > 0.7:
			return false
	print("OAK exposed forks=", forks.size() / 2, " sky range=", lightest - darkest)
	return tiles.size() == 4 and lightest - darkest > 0.3


func _oak_sprays(arrays: Array, blades: Array) -> bool:
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var outward_gain := 0.0
	for span: Vector2i in blades:
		var points := {}
		var middle := Vector2(0.5, 0.5)
		var geometric := Vector3.ZERO
		for j in range(span.x, span.x + span.y, 3):
			var face := (positions[j + 2] - positions[j]).cross(positions[j + 1] - positions[j])
			for k in range(j, j + 3):
				if not normals[k].is_normalized():
					return false
				points[uvs[k]] = k
				if uvs[k] == middle:
					geometric += face.normalized()
		if not points.has_all([middle, Vector2(0, 0.5), Vector2(1, 0.5), Vector2(0.5, 0), Vector2(0.5, 1)]):
			return false
		var center := positions[points[middle]]
		var base := positions[points[Vector2(0, 0.5)]]
		var tip := positions[points[Vector2(1, 0.5)]]
		var left := positions[points[Vector2(0.5, 0)]]
		var right := positions[points[Vector2(0.5, 1)]]
		var width := left.distance_to(right)
		if center.distance_to(left.lerp(right, 0.5)) < 0.13 * width:
			return false
		if center.distance_to(base.lerp(tip, 0.5)) < 0.14 * width:
			return false
		# Across the crown, shading normals lean away from the twig.
		var delta := normals[points[middle]] - geometric.normalized()
		outward_gain += delta.dot((center - base).normalized())
	print("OAK mean outward normal gain=", outward_gain / blades.size())
	return outward_gain / blades.size() > 0.2


func _oak_collision(library: MaterialLibrary, seed_value: int) -> bool:
	var pose := Transform3D(Basis(Vector3.RIGHT, 0.17).scaled(Vector3.ONE * 1.3), Vector3(3, 2, 1))
	var samples: Array[Dictionary] = [{"asset": "oak", "seed": seed_value, "transform": pose}]
	for physics in [false, true]:
		var host := Node3D.new()
		var valid := MeshBatch.attach_trees(host, samples, library, physics)
		var bodies := host.find_children("*", "StaticBody3D", true, false)
		var shapes := host.find_children("*", "CollisionShape3D", true, false)
		valid = valid and bodies.size() == int(physics) and shapes.size() == int(physics)
		if physics and valid:
			var collider := shapes[0] as CollisionShape3D
			var capsule := collider.shape as CapsuleShape3D
			var local: Transform3D = pose.affine_inverse() * bodies[0].transform * collider.transform
			valid = capsule != null and local.basis.is_equal_approx(Basis.IDENTITY)
			valid = valid and is_equal_approx(local.origin.y - capsule.height * 0.5, -0.12)
			valid = valid and is_equal_approx(capsule.radius, 0.31 * 0.97)
		host.free()
		if not valid:
			return false
	# Distant copies of a single variant must also split on the island POI path.
	var props := preload("res://scripts/environment/island_props.gd").new()
	var island := preload("res://scripts/environment/islet_graybox.gd").new()
	props._host = island
	props._regions = island
	props._library = library
	samples.append({"asset": "oak", "seed": seed_value, "transform": pose.translated(Vector3.RIGHT * 36)})
	var split := props._attach("NaturalPOI", samples)
	props._publish_props(null)
	var trees := island.find_children("*", "MultiMeshInstance3D", true, false)
	split = split and trees.size() >= 2
	for tree: MultiMeshInstance3D in trees:
		split = split and tree.multimesh.instance_count == 1 and tree.layers & props.SHORE_MASK != 0 \
				and is_equal_approx(tree.extra_cull_margin, 0.25) \
				and tree.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	island.free()
	if not split:
		return false
	var material := library.get_material("beach_frond")
	var sprays := material.get_shader_parameter(&"oak_sprays") as Texture2D
	var detail := material.get_shader_parameter(&"oak_leaf_detail") as Texture2D
	return sprays != null and detail != null and sprays.get_size() == detail.get_size()


func _check_variants(id: String, recipes: PropRecipes, rebuilt: PropRecipes, count := 2) -> bool:
	var first := recipes.get_parts(id, 0)
	var second := recipes.get_parts(id, 1)
	var repeated := rebuilt.get_parts(id, 0)
	for index in first.size():
		var mesh: Mesh = first[index]["mesh"]
		if (mesh != recipes.get_parts(id, count)[index]["mesh"]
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
	var batch := controller.track(node, group)
	var ok: bool = batch.multi.instance_count == 2 and batch.multi.visible_instance_count in [-1, 2] \
			and batch.multi.mesh == group.mesh and not controller._detail.has(batch)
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
	var longest := 0.0
	for i in island._coastline.size():
		longest = maxf(longest, island._coastline[i].distance_to(island._coastline[i - 1]))
	var deep := island.height_at(120, 0)
	var shelf_ok := longest < 4.0 and deep <= -50.0
	for angle in [1.64, 1.81, 2.0, 4.48, 4.62]:
		var previous := 0.1
		for i in range(10, 71):
			var p := island._expand(island.ORIGIN + Vector2.from_angle(angle) * island.RADII
					* island._coast_radius(angle) * i / 10.0)
			var h := island.height_at(p.x, p.y)
			shelf_ok = shelf_ok and h <= previous + 0.001 and previous - h < 2.0
			previous = h
	print("SHORE longest_edge=", longest, " offshore=", deep, " continuous=", shelf_ok)
	var first := props.Understory.new()
	var replay := props.Understory.new()
	var blocked := props.Understory.new()
	first.scatter(island, env, ground, props._coast_clear, wood)
	replay.scatter(island, env, ground, props._coast_clear, wood)
	blocked.scatter(island, env, ground, func(_p, _margin): return false, wood)
	var ok := (shelf_ok and first.reeds == replay.reeds and first.logs == replay.logs and first.shrubs == replay.shrubs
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
