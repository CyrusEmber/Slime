extends "res://tests/batch_case.gd"

const BeachPatch = preload("res://scripts/environment/beach_patch.gd")
const BeachParts = preload("res://scripts/environment/beach_parts.gd")
const FlameSites = preload("res://scripts/environment/flame_sites.gd")
const PropRecipes = preload("res://scripts/environment/prop_recipes.gd")
const MaterialLibrary = preload("res://scripts/materials/material_library.gd")
const MeshBatch = preload("res://scripts/environment/mesh_batch.gd")
const PropLod = preload("res://scripts/environment/prop_lod.gd")

var _failed := false
var _library := MaterialLibrary.new()
var _recipes := PropRecipes.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		_failed = true


func _check_export() -> void:
	var parts := BeachParts.new()
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BeachParts.SOURCE))
	_check(parts.decode_parts(source).is_empty(), "valid Blender export")
	var lod_index: int = source.daisy.lods[0][0]
	source.daisy.lods[0][0] = source.daisy.points.size()
	_check(parts.decode_parts(source) == "daisy.lods", "invalid petal index")
	source.daisy.lods[0][0] = lod_index
	var index: int = source.bark.indices[0]
	for bad in [-1, 0.5, source.bark.points.size()]:
		source.bark.indices[0] = bad
		_check(parts.decode_parts(source) == "bark.indices", "invalid vertex reference")
	source.bark.indices[0] = index
	var last: int = source.rock.indices.pop_back()
	_check(parts.decode_parts(source) == "rock.indices", "partial triangle")
	source.rock.indices.append(last)
	source.fibres.strand_count += 0.25
	_check(parts.decode_parts(source) == "fibres.strand_count", "fractional fibre count")
	source.fibres.strand_count -= 0.25
	var uv: Array = source.rock.uv[0]
	source.rock.uv[0] = [0.5]
	_check(parts.decode_parts(source) == "rock.uv", "incomplete chart coordinate")
	source.rock.uv[0] = uv
	source.frond.erase("leaf")
	_check(parts.decode_parts(source) == "frond.leaf", "missing leaflet coordinates")


func _check_fire_blades(recipe: Dictionary) -> void:
	var generator := BeachParts.new()
	if not generator.load_parts():
		_check(false, "load fire blade templates")
		return
	var material := ShaderMaterial.new()
	material.set_shader_parameter("wind_response", 1.0)
	material.set_shader_parameter("wind_stiffness", 0.5)
	var sites := FlameSites.new()
	for count in [1, 2, 12]:
		var entry := recipe.duplicate(true)
		entry.blades = count
		entry.shape.type = "reed" if count == 12 else "fan"
		var source: ArrayMesh = generator.build(entry, 1427, 0).body[0]
		var ranges: Dictionary = source.get_meta(&"part_ranges")
		_check(ranges.blade.size() == count, "only real blades are eligible")
		if count == 12:
			_check(ranges.has("reed_plume"), "keep the reed plume separate")
		sites.bind(source, Vector3.ZERO, "grass", material)
		var sheet := sites.surfaces[source]
		sheet.finish()
		sites.bind(source, Vector3.ZERO, "grass", material)
		_check(sites.surfaces[source] == sheet and sites.tips[source].size() == 1, "reuse grass fire")
		var points := _vertices(source)
		var selected := {}
		for point: Vector3 in sheet.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var k := points.find(point)
			for i in ranges.blade.size():
				var blade: Vector2i = ranges.blade[i]
				if k >= blade.x and k < blade.x + blade.y:
					selected[i] = true
					break
		var expected := [0, 4, 8] if count == 12 else range(count)
		_check(selected.keys() == expected and sheet.strips == expected.size(), "distinct fire blades %s" % count)


func _check_native_blades(entries: Dictionary) -> void:
	const Grass := preload("res://scripts/render/grass_indices.gd")
	var generator := BeachParts.new()
	if not generator.load_parts():
		_check(false, "load grass templates")
		return
	for id: String in entries:
		var entry: Dictionary = entries[id]
		if entry.kind != "grass":
			continue
		generator.native_grass = false
		var original: Array[ArrayMesh] = generator.build(entry, 2485, 0).body
		generator.native_grass = true
		var mesh: ArrayMesh = generator.build(entry, 2485, 0).body[0]
		var data := mesh.surface_get_arrays(0)
		var ranges: Dictionary = mesh.get_meta(&"part_ranges")
		_check(ranges == original[0].get_meta(&"part_ranges") and mesh.has_meta(&"grass_index_count"),
				id + " keeps every contact and flame anchor")
		for attribute in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV]:
			_check(data[attribute] == original[0].surface_get_arrays(0)[attribute], id + " near attributes")
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var levels := Grass.build(generator._parts, ranges, points.size())
		for i in 2:
			var selected := PackedVector3Array()
			for k in levels.get(Grass.EDGES[i], []):
				selected.append(points[k])
			_check(selected == _vertices(original[i + 1]), id + " authored lower triangles %d" % i)
		_check(Grass.build(generator._parts, ranges, points.size() - 1).is_empty(), id + " invalid fallback")


func _check_levels(part: Dictionary, label: String, totals: Array) -> void:
	var levels: Array = part.levels
	var expected := 1 if part.lod_role == "shell" else 3
	_check(levels.size() == expected and levels[0] == part.mesh, "LOD count " + label)
	var previous := 0
	for level in 3:
		var mesh: ArrayMesh = levels[mini(level, levels.size() - 1)]
		var points := _vertices(mesh)
		totals[level] += points.size() / 3
		if level > 0 and expected > 1:
			_check(points.size() > 0 and points.size() < previous, "LOD order " + label)
			var seen := {}
			for i in range(0, points.size(), 3):
				var normal := (points[i + 1] - points[i]).cross(points[i + 2] - points[i])
				var key := [points[i], points[i + 1], points[i + 2]]
				key.sort()
				if not normal.is_finite() or normal.length_squared() == 0 or seen.has(key):
					_check(false, "invalid or duplicate face %s LOD%d" % [label, level])
					break
				seen[key] = true
			var arrays := mesh.surface_get_arrays(0)
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			_check(uv.size() == arrays[Mesh.ARRAY_VERTEX].size(), "UVs " + label)
			if part.lod_role == "stone":
				var used := {}
				for index in arrays[Mesh.ARRAY_INDEX]:
					used[index] = true
				_check(used.size() == mesh.surface_get_array_len(0), "unused rock vertices " + label)
				_check(used.size() < levels[level - 1].surface_get_array_len(0), "rock vertex count " + label)
			if part.lod_role == "trunk":
				for i in range(0, uv.size(), 3):
					if absf(uv[i].x - uv[i + 1].x) > 0.5 or absf(uv[i].x - uv[i + 2].x) > 0.5:
						_check(false, "coarse bark UV wrap " + label)
						break
		previous = points.size()


func _check_selection(groups: Array[Dictionary]) -> void:
	var controller := PropLod.new()
	for group in groups:
		var node := MeshBatch.build_group(group)
		controller.track(node, group)
		var batch := controller.batches.back() as PropLod.Batch
		var count := batch.multi.instance_count
		var largest := batch.largest
		batch.update(Plane(Vector3.FORWARD, batch.center_bounds.position), 1.0, false)
		_check(batch.level == 0, "near instance controls batch")
		var middle := (batch.cuts.x + batch.cuts.y) * 0.5
		var fractions := [middle, batch.cuts.x * 1.04, batch.cuts.y * 0.96, 0.001, middle, 2.0]
		var expected := [1, 1, 1, 2, 1, 0]
		for i in fractions.size():
			batch.update(Plane(), fractions[i] / largest, true)
			_check(batch.level == expected[i], "bidirectional LOD and hysteresis")
			_check(batch.multi.mesh == batch.levels[batch.level], "mesh follows level")
			_check(batch.multi.instance_count == count, "preserve placements")
		node.free()
	controller.free()


func _check_projection(tuft: Dictionary) -> void:
	var recipes := PropRecipes.new()
	var changed := tuft.duplicate(true)
	changed.materials.body = "islet_grass"
	_check(recipes.configure({"tuft": changed}, _library), "alternate material")
	var placements: Array[Dictionary] = [{"asset": "tuft", "seed": 0, "transform": Transform3D.IDENTITY}]
	var group := MeshBatch.group_placements(placements, recipes, _library)[0]
	var node := MeshBatch.build_group(group)
	var controller := PropLod.new()
	controller.track(node, group)
	var batch := controller.batches[0]
	_check(batch.cuts == PropLod.CUTS.grass, "grass cuts follow geometry, independent of material")
	var scale := 0.5 / tan(deg_to_rad(14.0))
	var depth := batch.largest * (scale / (batch.cuts.x * 0.94) + 0.5)
	var eye := batch.center_bounds.position + Vector3.BACK * depth
	batch.update(Plane(Vector3.FORWARD, batch.center_bounds.position), scale, false)
	for x in [0.0, 0.38, -0.38]:
		batch.update(Plane(Vector3.FORWARD, eye + Vector3.RIGHT * x * depth), scale, false)
		_check(batch.level == 0, "lateral motion preserves projected size")
	batch.update(Plane(Vector3.FORWARD, eye + Vector3.BACK * depth * 0.1), scale, false)
	_check(batch.level == 1, "moving away crosses the near cut")
	node.free()
	controller.free()


func _check_rock_groups() -> void:
	var placements: Array[Dictionary] = []
	for i in 3:
		placements.append({"asset": "stone", "seed": 0, "transform": Transform3D.IDENTITY})
	placements[0]["lod_group"] = "shelf"
	var groups := MeshBatch.group_placements(placements, _recipes, _library)
	_check(groups.size() == 2 and groups[0].mesh == groups[1].mesh
			and groups[0].transforms.size() == 1 and groups[1].transforms.size() == 2,
			"seabed shelves select independently of loose fragments")


func _check_visibility() -> void:
	var placements: Array[Dictionary] = []
	for i in 3:
		placements.append({"asset": "sedge", "seed": 0,
				"transform": Transform3D(Basis.IDENTITY, Vector3(6 - 6 * i, 0, 0)),
				"tint": Color(0.25 * i, 1, 1), "custom_data": Color(1, 0.25 * i, 0)})
	var group := MeshBatch.group_placements(placements, _recipes, _library)[0]
	var node := MeshBatch.build_group(group)
	var controller := PropLod.new()
	controller.track(node, group)
	var batch := controller.batches[0]
	var source := FileAccess.get_file_as_string("res://scripts/environment/prop_lod.gd")
	for forbidden in ["ShadowSweep", "get_frustum(", "visible_instance_count", "filter_visible", "DirectionalLight3D"]:
		_check(not source.contains(forbidden), "native visibility: " + forbidden)
	for direction in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD]:
		batch.update(Plane(direction, Vector3.ZERO), 1.0, false)
		_check(batch.multi.instance_count == 3 and batch.multi.visible_instance_count in [-1, 3],
				"all slots remain available for camera and shadows")
	_check(batch.level == 0 and batch.node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
			"near plants retain detail and cast shadows")
	var wet := Color(0, 1, 1, 0)
	batch.set_custom(1, wet)
	if DisplayServer.get_name() != "headless":
		for i in 3:
			_check(batch.multi.get_instance_transform(i) == group.transforms[i]
					and batch.multi.get_instance_color(i) == group.tints[i]
					and batch.multi.get_instance_custom_data(i) == batch.custom[i], "stable instance channels")
	controller.reset_preview(1, func(at: Vector2) -> bool: return at.x != 0)
	_check(batch.multi.instance_count == 1, "preview excludes masked placements")
	controller.reset_preview(1, func(_at: Vector2) -> bool: return false)
	_check(batch.multi.instance_count == 3 and batch.custom[1] == wet, "restore preview channels")
	node.free()
	controller.free()


func _check_draw_passes() -> void:
	var props := preload("res://scripts/environment/island_props.gd").new()
	props._lod = PropLod.new()
	var samples: Array[Dictionary] = [{"asset": "stone", "seed": 0, "transform": Transform3D.IDENTITY}]
	var group := MeshBatch.group_placements(samples, _recipes, _library)[0]
	for row in [["Reef", false, "", true, true], ["Strandline", false, "", false, false],
			["SeabedDetail", true, "shelf", true, false], ["SeabedDetail", true, "", false, false]]:
		var region := Node3D.new()
		region.name = row[0]
		group.lod_group = row[2]
		props._attach_visual(group, region, row[1], false)
		var node := region.get_child(0) as MultiMeshInstance3D
		_check((node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON) == row[3]
				and bool(node.layers & props.SHORE_MASK) == row[4], "shadow and reflection passes " + str(row))
		region.free()
	props._lod.free()


func _check_geometry(entries: Dictionary) -> void:
	var surfaces := 0
	var triangles := 0
	var totals := [0, 0, 0]
	for id: String in entries:
		for i in int(entries[id].variant_count):
			for part in _recipes.get_parts(id, i):
				# Read render vertices directly. The collision mesh welds nearby fibre tips.
				var faces := _vertices(part.mesh)
				var seen := {}
				var label := "%s[%d] %s" % [id, i, part.material_id]
				_check_levels(part, label, totals)
				_check(not faces.is_empty(), "empty mesh " + label)
				for j in range(0, faces.size(), 3):
					var a := faces[j]
					var b := faces[j + 1]
					var c := faces[j + 2]
					var normal := (b - a).cross(c - a)
					if not normal.is_finite() or normal.length_squared() == 0:
						_check(false, "invalid triangle " + label)
						break
					# Compare positions across UV seams, independent of vertex order.
					var face := [a, b, c]
					face.sort()
					if seen.has(face):
						_check(false, "duplicate triangle " + label)
						break
					seen[face] = true
				surfaces += 1
				triangles += faces.size() / 3
	print("PCG meshes at LOD0: ", surfaces, " parts, ", triangles, " triangles before instancing")
	print("PCG unique variants by LOD=", totals)


func _run() -> void:
	_check_export()
	var entries: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BeachPatch.CONFIG))
	var island: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PropRecipes.CONFIG_PATH))
	island.merge(entries)
	if not _library.load_config() or not _recipes.configure(island, _library):
		_case_done(1)
		return
	_check_geometry(island)
	_check_fire_blades(entries.sedge)
	_check_native_blades(island)
	_check_projection(island.tuft)
	_check_rock_groups()
	_check_visibility()
	_check_draw_passes()
	# Keep editable art values independent of the fixtures below.
	var stone := {"width": 1.0, "height": 0.8, "depth": 0.7, "roughness": 0.05, "value": 1.0}
	stone.type = "rock"
	entries.terrace.shape = stone.merged({"beds": 3, "rise": 0.5, "dip": 0.15})
	entries.fault.shape = stone.merged({"gap": 0.05, "lean": 0.1, "shard_height": 1.0})
	entries.boulder.shape = stone.merged({"waist": 0.1, "roundness": 0.9})
	entries.wind_palm.shape.bow = -0.3
	entries.wind_palm.shape.fronds = 15
	entries.wind_palm.shape.bark_relief = 1.0
	entries.wind_palm.shape.fibres = 1.0
	entries.wind_palm.shape.root_span = 0.5
	entries.wind_palm.shape.leaflet_span = 1.0
	entries.wind_palm.variant_count = 1
	entries.sedge.shape.arch = 0.2
	entries.sedge.shape.droop = 0.7
	entries.sedge.shape.blooms = 2
	entries.sedge.shape.bloom_size = 0.15
	for id: String in ["terrace", "fault", "boulder"]:
		entries[id].variant_count = 2
	entries.sedge.variant_count = 3
	_check(_recipes.configure(entries, _library), "fixture")
	var repeated := PropRecipes.new()
	_check(repeated.configure(entries, _library), "rebuild")
	for id: String in entries:
		for i in int(entries[id].variant_count):
			var mesh: Mesh = _recipes.get_parts(id, i)[0].mesh
			var verts := _vertices(mesh)
			_check(verts == _vertices(repeated.get_parts(id, i)[0].mesh), "stable " + id)
			_check(mesh == _recipes.get_parts(id, i + int(entries[id].variant_count))[0].mesh,
					"reuse " + id)
			if i > 0:
				_check(verts != _vertices(_recipes.get_parts(id, 0)[0].mesh), "variant " + id)
			for j in range(0, verts.size(), 3):
				var normal := (verts[j + 1] - verts[j]).cross(verts[j + 2] - verts[j])
				if not normal.is_finite() or normal.length_squared() == 0:
					_check(false, "invalid triangle " + id)
					break
	var ledge := _vertices(_recipes.get_parts("terrace", 0)[0].mesh)
	for id: String in ["terrace", "fault", "boulder"]:
		var intact := _vertices(_recipes.get_parts(id, 0)[0].mesh)
		var chipped := _edit(entries, id, "edge_chips", 1.0)
		_check(chipped != intact and chipped.size() == intact.size(), "chip existing edges " + id)
		_check(_edit(entries, id, "edge_chips", 0.0) == intact, "restore intact rock " + id)
	var joint := _edit(entries, "terrace", "joint_depth", 0.1)
	_check(joint != ledge and joint.size() == ledge.size(), "joint stays connected")
	var more := _edit(entries, "terrace", "beds", 4)
	_check(more.size() * 3 == ledge.size() * 4, "one more complete bed")
	var hybrid := entries.duplicate(true)
	hybrid.terrace.shape.gap = 0.08
	_check(_edit(hybrid, "terrace", "gap", 0.0) == ledge, "closing the fault restores every bed")
	var cleft := _edit(hybrid, "terrace", "waist", 0.0)
	_check(cleft.size() == ledge.size() * 2, "split every bed of the same rock")
	hybrid.terrace.shape.waist = 0.15
	var eroded := _edit(hybrid, "terrace", "roundness", 0.5)
	_check(eroded != cleft and eroded.size() == cleft.size(), "wear on split beds")
	hybrid.terrace.shape.roundness = 0.5
	_check(_edit(hybrid, "terrace", "moss", 0.8).size() > eroded.size(), "raised moss on worn beds")
	hybrid.terrace.shape.moss = 0.8
	_check(repeated.configure(hybrid, _library), "hybrid preset")
	_check(_vertices(repeated.get_parts("fault", 0)[0].mesh)
			== _vertices(_recipes.get_parts("fault", 0)[0].mesh), "other presets keep their seed")
	_check(_edit(entries, "terrace", "type", "ledge") == ledge, "legacy name uses same geometry")
	var split := _vertices(_recipes.get_parts("fault", 0)[0].mesh)
	var open := _edit(entries, "fault", "gap", 0.18)
	_check(open[0].x < split[0].x and open[-1].x > split[-1].x, "both sides of fault move apart")
	var worn := _vertices(_recipes.get_parts("boulder", 0)[0].mesh)
	var cut := _edit(entries, "boulder", "waist", 0.28)
	_check(cut != worn and cut.size() == worn.size(), "wear changes the shell")
	_check(_edit(entries, "boulder", "roundness", 0.1) != worn, "change shoulder profile")
	_check(_edit(entries, "wind_palm", "bow", 0.1) != _vertices(_recipes.get_parts("wind_palm", 0)[0].mesh),
			"change trunk curve")
	_check(_edit(entries, "wind_palm", "fronds", 7, 1).size()
			< _vertices(_recipes.get_parts("wind_palm", 0)[1].mesh).size(), "crown density")
	_check(_edit(entries, "sedge", "arch", 0.4) != _vertices(_recipes.get_parts("sedge", 0)[0].mesh),
			"change grass curvature")
	var trunk := _vertices(_recipes.get_parts("wind_palm", 0)[0].mesh)
	var crown := _vertices(_recipes.get_parts("wind_palm", 0)[1].mesh)
	var bare := _edit(entries, "wind_palm", "fibres", 0.0)
	var sparse := _edit(entries, "wind_palm", "fibres", 0.5)
	_check(bare.size() < sparse.size() and sparse.size() < trunk.size(), "fibre density")
	_check(_edit(entries, "wind_palm", "fibres", 0.0, 1) == crown, "fibre count preserves crown")
	var wood: Array = _recipes.get_parts("wind_palm", 0)[0].mesh.surface_get_arrays(0)
	_check(wood[Mesh.ARRAY_TANGENT] != null and wood[Mesh.ARRAY_TANGENT].size() == trunk.size() * 4,
			"bark tangent frame")
	var grain: PackedVector2Array = wood[Mesh.ARRAY_TEX_UV]
	_check(grain.size() == trunk.size(), "bark grain coordinates")
	for i in range(0, grain.size(), 3):
		if absf(grain[i].x - grain[i + 1].x) > 0.5 or absf(grain[i].x - grain[i + 2].x) > 0.5:
			_check(false, "bark triangle crosses the long way around the trunk")
			break
	_check(_edit(entries, "wind_palm", "bark_relief", 0.35) != trunk, "leaf scars")
	_check(_edit(entries, "wind_palm", "root_span", 0.66) != trunk, "root reach")
	_check(_edit(entries, "wind_palm", "leaflet_span", 1.3, 1) != crown, "leaflet spread")
	var fan := _vertices(_recipes.get_parts("sedge", 0)[0].mesh)
	_check(_edit(entries, "sedge", "droop", 0.2) != fan, "blade droop")
	_check(_edit(entries, "sedge", "bloom_size", 0.22) != fan, "daisy radius")
	_check(_edit(entries, "sedge", "blooms", 0).size() < fan.size(), "flower geometry")
	for id: String in ["wind_palm", "sedge"]:
		var foliage: Mesh = _recipes.get_parts(id, 0)[1 if id == "wind_palm" else 0].mesh
		var arrays := foliage.surface_get_arrays(0)
		_check(arrays[Mesh.ARRAY_TEX_UV] != null and arrays[Mesh.ARRAY_TEX_UV].size()
				== arrays[Mesh.ARRAY_VERTEX].size(), "leaf coordinates " + id)
	var height := func(_x: float, z: float) -> float: return 0.5 + 0.4 * z
	var placements := BeachPatch.scatter(height, Vector2.ZERO, 0.0, 2485, _recipes)
	_check(placements == BeachPatch.scatter(height, Vector2.ZERO, 0.0, 2485, _recipes), "repeat scatter")
	_check(placements != BeachPatch.scatter(height, Vector2.ZERO, 0.0, 2486, _recipes), "change world seed")
	var tufts := PackedVector3Array()
	for sample in placements:
		if sample.asset != "sedge":
			continue
		var point: Vector3 = sample.transform.origin
		_check(point.y >= -0.0081, "tufts stay above the tide after burial")
		point.y = 0.0
		for other in tufts:
			_check(point.distance_to(other) >= 0.22999, "separate clumps")
		tufts.append(point)
	var groups := MeshBatch.group_placements(placements, _recipes, _library)
	_check(groups.size() == 11, "two palm parts, six stone meshes, three tufts")
	_check_selection(groups)
	_check(MeshBatch.group_placements(placements, repeated, _library).size() == groups.size(),
			"combining layers, faults, erosion and moss preserves batch count")
	print("Beach patch: ", placements.size(), " placements in ", groups.size(), " batches")
	var incomplete := entries.duplicate()
	incomplete.erase("terrace")
	_check(repeated.configure(incomplete, _library), "generic recipes allow a subset")
	var unexpected_height := func(_x: float, _z: float) -> float:
		_check(false, "sampled terrain for an incomplete patch")
		return 0.5
	_check(BeachPatch.scatter(unexpected_height, Vector2.ZERO, 0.0, 2485, repeated).is_empty(),
			"reject incomplete patch before sampling")
	entries.terrace.shape.beds = 2.5
	_check(not repeated.configure(entries, _library), "reject fractional beds")
	print("PASS_BEACH_PROPS=", not _failed)
	_case_done(1 if _failed else 0)


func _vertices(mesh: Mesh) -> PackedVector3Array:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if arrays[Mesh.ARRAY_INDEX] == null:
		return points
	_check(arrays[Mesh.ARRAY_TEX_UV].size() == points.size(), "rock atlas coordinates")
	_check(arrays[Mesh.ARRAY_TEX_UV2] != null and arrays[Mesh.ARRAY_TEX_UV2].size() == points.size(),
			"rock edge relief weight")
	_check(arrays[Mesh.ARRAY_TANGENT].size() == points.size() * 4, "rock tangent frame")
	var triangles := PackedVector3Array()
	for index in arrays[Mesh.ARRAY_INDEX]:
		triangles.append(points[index])
	return triangles


func _edit(entries: Dictionary, id: String, key: String, value: Variant, part := 0) -> PackedVector3Array:
	var recipe: Dictionary = entries[id].duplicate(true)
	recipe.shape[key] = value
	var changed := PropRecipes.new()
	_check(changed.configure({id: recipe}, _library), "configure " + key)
	return _vertices(changed.get_parts(id, 0)[part].mesh)
