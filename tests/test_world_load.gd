extends SceneTree
## Priority changes must never duplicate a batch or reject an old slot purely for its age.
const Scheduler := preload("res://scripts/gen/world_load.gd")
const Parts := preload("res://scripts/gen/kingdom_parts.gd")
const Capital := preload("res://scripts/gen/kingdom_cache.gd")
const Recipe := preload("res://scripts/gen/capital_recipe.gd")


func _matches_batches(host: Node3D, pool: Recipe.Furniture, samples: Array[Dictionary]) -> bool:
	var batches := host.find_children("Furniture*", "MultiMeshInstance3D", false, false)
	var groups := Recipe.Furniture.Batch.group_placements(samples, pool.recipes, pool.materials)
	if batches.size() != groups.size() or (not samples.is_empty() and groups.is_empty()):
		return false
	for i in groups.size():
		var batch: MultiMesh = batches[i].multimesh
		var group: Dictionary = groups[i]
		if batch.mesh != group.mesh or batches[i].material_override != group.material \
				or batch.instance_count != group.transforms.size():
			return false
		# Dummy mesh storage always returns identity for instance transforms.
		if DisplayServer.get_name() == "headless":
			continue
		for j in batch.instance_count:
			if not batch.get_instance_transform(j).is_equal_approx(group.transforms[j]):
				return false
	return true


## A serialized recipe can round-trip perfectly while omitting the room
## data used by attach(). Compare the actual inputs visible to residents.
func _housing(kit: Recipe.Surface) -> Dictionary:
	var host := Node3D.new()
	kit.attach(host)
	var batched := _matches_batches(host, kit.pool, kit.samples)
	var beds: Array = host.get_meta(&"resident_beds", [])
	var placed: Array[Transform3D] = []
	for item: Dictionary in kit.buildings.samples + kit.samples:
		if item.asset == "bed":
			placed.append(Transform3D(item.transform.basis, item.box.get_center()))
	if not kit.buildings.samples.is_empty():
		var layer := host.get_node_or_null("Buildings") as Node3D
		batched = batched and layer != null and kit.buildings.pool == kit.pool \
				and _matches_batches(layer, kit.pool, kit.buildings.samples)
	# Compare registered room volumes and apertures, not just recipe bytes.
	var rooms := []
	for node in [host, host.get_node_or_null("Buildings")]:
		if node:
			for room in node.get_meta(&"light_rooms", []):
				rooms.append([room.bounds, room._pose, room.passages.duplicate()])
	var layout := {
		"rooms": rooms,
		"batched": batched and beds == placed and host.get_meta(&"indoor_bunks", {}).keys().all(
				func(pose): return placed.has(pose)),
		"beds": beds,
		"bunks": host.get_meta(&"indoor_bunks", {}),
	}
	host.free()
	return layout


func _check_housing(first: Recipe, cached: Recipe, repaired: Recipe) -> bool:
	var passed := true
	for site in ["kit", "parcel"]:
		var expected := _housing(first.get(site))
		if expected.rooms.is_empty() or not expected.rooms.any(func(row): return not row[2].is_empty()):
			print("PASS_housing_", site, "_rooms_cold=false")
			passed = false
		if not expected.batched or expected.beds.is_empty() or expected.bunks.is_empty():
			print("PASS_housing_", site, "_cold=false batched=", expected.batched,
					" beds=", expected.beds.size(), " bunks=", expected.bunks.size())
			passed = false
		for version in [cached, repaired]:
			var actual := _housing(version.get(site))
			for key in expected:
				if actual[key] != expected[key]:
					print("PASS_housing_", site, "_", key, "=false hit=", version.hit,
							" expected=", expected[key] if key == "batched" else expected[key].size(),
							" actual=", actual[key] if key == "batched" else actual[key].size())
					passed = false
	return passed


func _recipe_roundtrip(scratch: String) -> bool:
	var folder := scratch.path_join("recipe-roundtrip-%d" % Time.get_ticks_usec())
	if DirAccess.make_dir_absolute(folder) != OK:
		return false
	var generator := Recipe.Commoners.new()
	if not generator.furniture_pool():
		return false
	var first := Recipe.new()
	var next := Recipe.new()
	first.prepare(generator, folder, 54321, true, 4.0)
	next.prepare(generator, folder, 54321, true, 4.0)
	print("RECIPE cold=", first.elapsed_usec, " save=", first.save_usec, " warm=", next.elapsed_usec)
	if first.hit or not next.hit or first.kit.motion == next.kit.motion:
		return false
	for pair in [[first.kit, next.kit], [first.parcel, next.parcel]]:
		var a := Recipe._snapshot(pair[0])
		var b := Recipe._snapshot(pair[1])
		for key in a:
			if a[key] != b[key]:
				print("Recipe mismatch ", key)
				return false
		if pair[0].solid_chunks() != pair[1].solid_chunks():
			return false
		for key in pair[0]._groups:
			var original: Dictionary = pair[0]._groups[key]
			var restored: Dictionary = pair[1]._groups[key]
			if original.get("joints", {}).keys() != restored.get("joints", {}).keys():
				print("Joint order mismatch ", key)
				return false
			if original.mesh.get_aabb() != restored.mesh.get_aabb():
				print("Mesh mismatch ", key)
				return false
	var baseline := Recipe._snapshot(first.kit)
	# Reject a previous format, a corrupt room size or a degenerate opening
	# before restoring either district. Do not mutate the generated houses.
	var bad := baseline.duplicate()
	bad.buildings = [baseline.buildings[0].slice(0, 4)]
	if Recipe._valid(bad):
		print("PASS_legacy_house_rejected=false")
		return false
	bad.buildings = [baseline.buildings[0].duplicate()]
	bad.buildings[0][4] = Vector3(1, NAN, 1)
	if Recipe._valid(bad):
		print("PASS_invalid_room_rejected=false")
		return false
	bad.buildings[0][4] = Vector3.ONE
	bad.buildings[0][5] = [AABB()]
	if Recipe._valid(bad):
		print("PASS_invalid_passage_rejected=false")
		return false
	first.kit.static_cache = Capital.new(folder, 54321)
	next.kit.static_cache = Capital.new(folder, 54321)
	first.kit._draw_groups()
	next.kit._draw_groups()
	if not next.kit.static_cache.batch_hit:
		print("Batch reuse failed")
		return false
	var file_name := ""
	for name in DirAccess.get_files_at(folder):
		if name.begins_with("capital-recipe-"):
			file_name = name
			break
	if file_name.is_empty():
		return false
	var file := FileAccess.open(folder.path_join(file_name), FileAccess.WRITE)
	if not file:
		return false
	file.store_string("truncated")
	file.close()
	var repaired := Recipe.new()
	repaired.prepare(generator, folder, 54321, true, 4.0)
	if repaired.hit or Recipe._snapshot(repaired.kit) != baseline:
		return false
	return _check_planting(first, next, repaired) and _check_housing(first, next, repaired)


func _check_planting(first: Recipe, cached: Recipe, repaired: Recipe) -> bool:
	var library := Recipe.Furniture.Library.new()
	if not library.load_config() or first.kit.trees.is_empty() or first.parcel.trees.is_empty():
		return false
	if Recipe.plant(first.kit, first.parcel, library, first.planting_cache) \
			or not Recipe.plant(cached.kit, cached.parcel, library, cached.planting_cache):
		print("Expected cold planting followed by cache hit")
		return false
	# A valid checksum with a missing final tree must trigger a full rebuild.
	# Applying any earlier rows first would move the planters twice.
	var sites: Array = bytes_to_var(first.planting_cache.read(-1, 65536))
	sites.back().pop_back()
	if not first.planting_cache.store(var_to_bytes(sites)) \
			or Recipe.plant(repaired.kit, repaired.parcel, library, repaired.planting_cache):
		return false
	for key in ["kit", "parcel"]:
		var original := Recipe._snapshot(first.get(key))
		for version in [cached, repaired]:
			var result := Recipe._snapshot(version.get(key))
			if original.trees != result.trees or original.groups != result.groups:
				print("Tree or planter mismatch in ", key)
				return false
	return true


func _fixtures(folder: String, shift: float) -> Dictionary:
	var kit := Parts.new()
	kit.playable = true
	kit.static_cache = Capital.new(folder, 54321)
	var joint := Parts.Motion.Joint.new()
	for i in 360:
		kit._moving = joint if i % 31 == 0 else null
		kit._box(Vector3(i * 0.2 + shift, 0, i % 6), Vector3.ONE, Color.TAN)
	var solids := kit.solid_chunks()
	var batches := kit._draw_groups()
	var draw := {}
	for key in batches:
		draw[key] = [batches[key].poses, batches[key].tints]
	var slots := []
	for piece in joint.pieces:
		slots.append([piece.group, piece.index])
	return {"solids": solids, "draw": draw, "slots": slots,
			"hit": [kit.static_cache.collision_hit, kit.static_cache.batch_hit]}


func _occlusion_roundtrip(folder: String) -> bool:
	const Proxy := preload("res://scripts/pcg/world_occlusion.gd")
	var bank := PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.BACK,
			Vector3.BACK, Vector3.RIGHT, Vector3(1, 0.65, 1)])
	var cold := Proxy.new()
	var warm := Proxy.new()
	cold.prepare_island(bank, folder)
	warm.prepare_island(bank, folder)
	if cold.hit or not warm.hit or cold.faces.size() != 4 or warm.faces != cold.faces \
			or warm.indices != cold.indices or warm.indices.size() != bank.size():
		return false
	for i in bank.size():
		if warm.faces[warm.indices[i]] != bank[i] + Vector3.DOWN * Proxy.ISLAND_INSET:
			return false
	for file in DirAccess.get_files_at(folder):
		if file.begins_with("island-occlusion-"):
			var broken := FileAccess.open(folder.path_join(file), FileAccess.WRITE)
			broken.store_8(0)
			broken.close()
	var repaired := Proxy.new()
	repaired.prepare_island(bank, folder)
	warm.prepare_island(bank, folder)
	if repaired.hit or not warm.hit or warm.faces != cold.faces or warm.indices != cold.indices:
		return false
	bank[5].y += 0.5
	warm.prepare_island(bank, folder)
	return not warm.hit and warm.faces != cold.faces


func _prop_roundtrip(folder: String) -> bool:
	const Cells := preload("res://scripts/environment/mesh_batch.gd").PropCells
	var points := PackedVector2Array([Vector2(-7, 0), Vector2(0, 0), Vector2(-8, 1), Vector2(0, 7)])
	var rows: Array[PackedVector2Array] = [points, points.slice(1, 2)]
	var first := Cells.new()
	var warm := Cells.new()
	first.prepare(rows, Vector2.ZERO, folder)
	warm.prepare(rows, Vector2.ZERO, folder)
	if first.hit or not warm.hit or first.groups != [[[0, 2], [1], [3]], [[0]]] or warm.groups != first.groups:
		return false
	var poses: Array[Transform3D] = []
	for p in points:
		poses.append(Transform3D(Basis.IDENTITY, Vector3(p.x, 0, p.y)))
	var source := {"transforms": poses, "tints": PackedColorArray([Color.RED, Color.BLUE, Color.BLACK, Color.WHITE]),
			"custom_data": PackedColorArray([Color.WHITE, Color.RED, Color.BLUE, Color.BLACK])}
	var part := Cells.subset(source, warm.groups[0][0])
	if part.transforms != [poses[0], poses[2]] or part.tints != PackedColorArray([Color.RED, Color.BLACK]) \
			or part.custom_data != PackedColorArray([Color.WHITE, Color.BLUE]):
		return false
	for file in DirAccess.get_files_at(folder):
		if file.begins_with("island-props-"):
			var broken := FileAccess.open(folder.path_join(file), FileAccess.WRITE)
			broken.store_8(0)
			broken.close()
	var repaired := Cells.new()
	repaired.prepare(rows, Vector2.ZERO, folder)
	warm.prepare(rows, Vector2.ZERO, folder)
	if repaired.hit or not warm.hit or repaired.groups != first.groups or warm.groups != first.groups:
		return false
	rows[0][0] = Vector2.ZERO
	warm.prepare(rows, Vector2.ZERO, folder)
	return not warm.hit and warm.groups[0] == [[0, 1], [2], [3]]


func _sand_roundtrip(folder: String) -> bool:
	const Contact := preload("res://scripts/gen/sand_contact.gd")
	var patches := PackedVector4Array([Vector4(1, 2, 0.9, 0.5)])
	var stones := PackedVector3Array([Vector3(1, 2, 0.3)])
	var cold := Contact.new()
	var warm := Contact.new()
	cold.prepare(patches, stones, folder)
	warm.prepare(patches, stones, folder)
	if cold.hit or not warm.hit or cold.rect != warm.rect or cold.image.get_data() != warm.image.get_data():
		return false
	# Overlapping terms multiply. Check the wall, transition bands and neutral border.
	for at in [Vector2(1, 2), Vector2(1.31, 2), Vector2(1, 2.5), Vector2(-5, 0.2), cold.rect.position]:
		var pixel := Vector2i((at - cold.rect.position) * Contact.DENSITY)
		var p := cold.rect.position + (Vector2(pixel) + Vector2.ONE * 0.5) / Contact.DENSITY
		var offset := p - Vector2(1, 2)
		var expected := 1.0 - 0.34 * (1.0 - smoothstep(0.55, 1.35, (offset / Vector2(0.9, 0.5)).length()))
		expected *= 1.0 - 0.42 * (1.0 - smoothstep(0.55, 1.6, offset.length() / 0.3))
		if p.x < -2.32:
			expected *= 1.0 - 0.4 * (1.0 - smoothstep(0.18, 0.62, absf(p.y - 0.45 - 0.3 * sin(0.9 * p.x))))
		if absf(cold.image.get_pixelv(pixel).r - expected) > 0.0006:
			return false
	for file in DirAccess.get_files_at(folder):
		if file.begins_with("island-sand-"):
			var broken := FileAccess.open(folder.path_join(file), FileAccess.WRITE)
			broken.store_8(0)
			broken.close()
	warm.prepare(patches, stones, folder)
	if warm.hit or cold.image.get_data() != warm.image.get_data():
		return false
	warm.prepare(patches, stones, folder)
	if not warm.hit:
		return false
	stones[0].x += 0.1
	warm.prepare(patches, stones, folder)
	return not warm.hit and warm.image.get_data() != cold.image.get_data()


func _island_roundtrip(folder: String) -> bool:
	const Island := preload("res://scripts/gen/island_collision.gd")
	var faces := PackedVector3Array([
		Vector3(-0.8, -1, 0), Vector3(0.8, -1, 0), Vector3(0, -1, 0.2),
		Vector3(-12, 0, 0), Vector3(-11, 0, 0), Vector3(-12, 0, 1),
		Vector3(0, -1, 0.2), Vector3(0.8, -1, 0), Vector3(0, -1, 0.5)])
	var first := Island.new()
	first.prepare(faces, Vector2.ZERO, folder)
	var warm := Island.new()
	warm.prepare(faces, Vector2.ZERO, folder)
	if first.hit or not warm.hit or first.chunks != warm.chunks or first.chunks.size() != 2 \
			or first.chunks[0] != faces.slice(0, 3) + faces.slice(6) or first.chunks[1] != faces.slice(3, 6):
		return false
	for file in DirAccess.get_files_at(folder):
		if file.begins_with("island-solids-"):
			var broken := FileAccess.open(folder.path_join(file), FileAccess.WRITE)
			broken.store_8(0)
			broken.close()
	var repaired := Island.new()
	repaired.prepare(faces, Vector2.ZERO, folder)
	warm.prepare(faces, Vector2.ZERO, folder)
	if repaired.hit or not warm.hit or repaired.chunks != first.chunks or warm.chunks != first.chunks:
		return false
	faces[0].y -= 0.125
	warm.prepare(faces, Vector2.ZERO, folder)
	return not warm.hit and warm.chunks[0][0] == faces[0]


func _eager_island_roundtrip(folder: String) -> bool:
	const Island := preload("res://scripts/gen/islet.gd")
	const Plan := preload("res://scripts/gen/poi_regions.gd")
	var cache := Island.BuildCache.new(folder)
	var env := {"grass_patches": [[1, 0, 2, 1]], "land_stones_xz": [], "water": {"level": 0.0}}
	var faces := PackedVector3Array()
	var bed := PackedByteArray()
	var original: Array[PackedVector3Array] = []
	var bodies := []
	var ok := true
	for i in 3:
		var island := Island.new()
		island.build_cache = cache
		island._stretch = Vector2(1.2, 1.0) if i == 2 else Vector2.ONE
		island._build_land(env, ShaderMaterial.new(), null, true)
		var sand := island.get_node("SandPoint") as MeshInstance3D
		var body := sand.get_node("SandPoint_col") as StaticBody3D
		var owner_id := body.get_shape_owners()[0]
		var chunks: Array[PackedVector3Array] = []
		for j in body.shape_owner_get_shape_count(owner_id):
			chunks.append(body.shape_owner_get_shape(owner_id, j).get_faces())
		var ids := [body.get_instance_id(), body.shape_owner_get_shape(owner_id, 0).get_instance_id(),
				sand.mesh.get_instance_id()]
		for id in ids:
			ok = ok and id not in bodies
		bodies.append_array(ids)
		island.pcg_plan = Plan.new()
		island.pcg_plan.valley = Plan.Valley.new(732)
		island.pcg_plan.valley.field = Plan.Valley.Field.new()
		var image := island.bed_image(Vector2(2, 2))
		ok = ok and island.island_collision_hit == (i == 1) and cache.bed_hit == (i == 1)
		if i == 0:
			faces = sand.mesh.get_faces()
			original = chunks
			bed = image.get_data()
			image.fill(Color.RED)
			sand.mesh.clear_surfaces()
		elif i == 1:
			ok = ok and sand.mesh.get_faces() == faces and original == chunks and bed == image.get_data()
			island.pcg_plan.valley.field.heights.append(1.0)
			island.bed_image(Vector2(2, 2))
			ok = ok and not cache.bed_hit
		else:
			ok = ok and sand.mesh.get_faces() != faces and original != chunks
		island.free()
	return ok


func _survey_roundtrip(folder: String) -> bool:
	const Island := preload("res://scripts/gen/islet.gd")
	const Plan := preload("res://scripts/gen/poi_regions.gd")
	var survey := preload("res://tests/play_fixture.gd").Survey.new()
	const Cover := preload("res://tests/play_fixture.gd").Cover
	var samples := {}
	var flora := Cover.Flora.recipes()
	var source := Plan.new()
	if not source.read_file(Plan.WORLD):
		return false
	var draft := source.draft()
	draft.valley.mode = "mainland"
	var ground := func(_x, _z): return 1.0
	var expected := PackedByteArray()
	for i in 3:
		var plan := Plan.new()
		if not plan.parse(draft) or not plan.valley.mainland.resolve_provider(plan.valley.terrain_seed):
			return false
		plan.valley.prepare(0.0, folder)
		if not survey.generate(plan, ground, 0.0, [i == 2]) or survey.hit != (i == 1):
			print("Unexpected survey result at pass ", i, " ", plan.valley.mainland.error)
			return false
		var world := plan.valley
		if i == 1 and not _check_prepared_sites(world):
			return false
		if i == 0:
			if not _tile_roundtrip(world.field):
				print("Valley tile height map or occlusion mismatch")
				return false
			if not _mesh_roundtrip(world.mainland.hinterland._samples):
				print("Warm scenery mesh isolation or invalidation failed")
				return false
			var island := Island.new()
			island.pcg_plan = plan
			island._island_scale = 2.0
			island._stretch = Vector2(5.4, 1.3)
			# Odd row count crosses strip boundaries and the mainland shore.
			var size := Vector2.ONE * 10.125
			var serial := island.bed_image(size)
			island.build_cache = Island.BuildCache.new(folder)
			var parallel := island.bed_image(size)
			island.free()
			if serial.get_data() != parallel.get_data():
				print("Parallel bed differs from the live island sampler")
				return false
		var cover := Cover.new()
		cover.samples = samples
		cover._recipes = flora
		if i == 2:
			cover._candidates[Vector2.ZERO] = "near"
		cover._refresh_rocks(plan, {})
		if samples.has("previous") != (i == 1) or cover._clearance.pixels != samples.pixels:
			print("Unexpected clearance reuse at pass ", i)
			return false
		samples.previous = true
		cover._clearance.pixels.fill(0)
		var actual := [world.sites, world.routes.roads, world.routes.bridges, world.mainland.lots,
				world.field.heights, world.field.beds, world.field.track, world.routes.reservations]
		if i == 0:
			expected = var_to_bytes(actual)
		elif var_to_bytes(actual) != expected or world.routes._land != world.field:
			print("Restored mainland differs at pass ", i)
			return false
		world.sites.clear()
		world.routes.roads[0][0] = Vector2.INF
		world.field.heights[0] = INF
	return true


func _check_prepared_sites(world: RefCounted) -> bool:
	const Fixture := preload("res://tests/play_fixture.gd")
	var fixture := Fixture.new()
	var pool := Recipe.Commoners.new().furniture_pool()
	if not pool:
		return false
	# The fixture warms village records on the main thread before a repeat.
	for site in world.sites:
		if site.kind in ["mill", "timber", "pottery"]:
			fixture.villages.build(site)
	var posts := [{"kind": "village", "seed": 732}, {"kind": "kingdom"}, {"kind": "city", "seed": 1957}]
	fixture._prepare_sites(world, pool, posts)
	if fixture._camps.size() != 2 or not fixture._churches:
		return false
	for i in 2:
		var camp := fixture._camps[i]
		var direct := Fixture.Outpost.Camp.new(i == 1, posts[i * 2].seed)
		if camp.plots != direct.plots or camp.buildings.samples != direct.buildings.samples \
				or camp.weather_cover != direct.weather_cover or camp.drip_edges != direct.drip_edges \
				or camp.buildings.solid_chunks() != direct.buildings.solid_chunks():
			print("Prepared outpost mismatch ", i)
			return false
	var churches := Fixture.Landmarks.Churches.new(world.mainland.profile, world.mainland.churches)
	if churches.lights != fixture._churches.lights or churches.solid_chunks() != fixture._churches.solid_chunks() \
			or Recipe._snapshot(churches) != Recipe._snapshot(fixture._churches):
		print("Prepared church mismatch")
		return false
	if fixture.villages.hits != fixture.villages.records.size():
		return false
	for site in world.sites:
		var kit = fixture._sites.get(site.id)
		if not kit or kit.buildings.pool != pool:
			return false
		if kit is Fixture.Region.Landmark:
			var direct := Fixture.Region.Landmark.new()
			direct.landmark(site, world.field, true)
			if direct.passage != kit.passage or direct._fixed != kit._fixed \
					or Recipe._snapshot(direct) != Recipe._snapshot(kit):
				print("Prepared landmark mismatch ", site.kind)
				return false
	return true


func _static_contacts(host: Node3D) -> Array:
	var rows := []
	for child in host.get_children():
		if child is StaticBody3D:
			rows.append([child.transform, child.collision_layer, child.get_meta(&"surface_material", &"")])
			for id in child.get_shape_owners():
				for i in child.shape_owner_get_shape_count(id):
					var shape: Shape3D = child.shape_owner_get_shape(id, i)
					var geometry: Variant
					if shape is ConvexPolygonShape3D:
						geometry = shape.points
					elif shape is CapsuleShape3D:
						geometry = [shape.radius, shape.height]
					else:
						geometry = shape.get_faces()
					rows.append([child.shape_owner_get_transform(id), geometry])
	return rows


func _ring_roundtrip() -> bool:
	const Rings := preload("res://scripts/pcg/ember/capital_rings.gd")
	var cache := Rings.Template.new()
	var expected := {}
	var contacts := []
	for i in 3:
		var rings := Rings.new()
		if not rings.prepare(2485 if i < 2 else 2486, cache) or cache.hit != (i == 1):
			return false
		var actual := {}
		for key in rings._groups:
			var group: Dictionary = rings._groups[key]
			actual[key] = [group.poses, group.tints, group.family, group.mesh.get_aabb()]
		if i == 0:
			expected = actual.duplicate(true)
			# Compare the regular partition with the next seed-matched batch.
			for group in rings._groups.values():
				group.erase("districts")
				group.erase("hull")
			var direct := Node3D.new()
			rings.attach_city_contacts(direct, true)
			contacts = _static_contacts(direct)
			direct.free()
			rings._groups.values()[0].poses.clear()
		elif (actual == expected) != (i == 1):
			print("Five-ring geometry mismatch at pass ", i)
			return false
		elif i == 1:
			var restored := Node3D.new()
			rings.attach_city_contacts(restored, true)
			var matches := contacts == _static_contacts(restored)
			restored.free()
			if not matches:
				print("Five-ring district collision mismatch")
				return false
	return not expected.is_empty()


func _compact_roundtrip() -> bool:
	const Cover := preload("res://tests/play_fixture.gd").Cover
	var pose := Transform3D(Basis(Vector3.UP, 0.7).scaled_local(Vector3(2, 3, 4)), Vector3(8, 9, 10))
	var poses: Array[Transform3D] = [pose]
	var data := PackedColorArray([Color(0.25, 0.5, 0.75, 1)])
	var values := Cover.pack_instances(poses, data)
	if values.size() != 16 or values.slice(12) != PackedFloat32Array([0.25, 0.5, 0.75, 1]):
		return false
	for row in 3:
		var offset := row * 4
		for column in 3:
			if not is_equal_approx(values[offset + column], pose.basis[column][row]):
				return false
		if values[offset + 3] != pose.origin[row]:
			return false
	var rings := preload("res://scripts/pcg/ember/capital_rings.gd").new()
	rings._groups = {"sample": {"mesh": BoxMesh.new(), "poses": [pose, Transform3D.IDENTITY]}}
	var regular := Node3D.new()
	var compact := Node3D.new()
	rings.attach_city_contacts(regular)
	rings.attach_city_contacts(compact, true)
	var ok := regular.get_child(0).get_child_count() == 2 and compact.get_child(0).get_child_count() == 0 \
			and _static_contacts(regular) == _static_contacts(compact)
	regular.free()
	compact.free()
	return ok and _city_contacts(pose)


func _city_contacts(pose: Transform3D) -> bool:
	const City := preload("res://scripts/gen/kingdom.gd")
	var cache := preload("res://tests/play_fixture.gd").CityContacts.new()
	var chunks: Array[PackedVector3Array] = [BoxMesh.new().get_faces(),
			PackedVector3Array([Vector3.ZERO, Vector3.UP, Vector3.RIGHT])]
	var expected := []
	var original: ConcavePolygonShape3D
	for i in 5:
		var city := City.new()
		city.add_child(city._ground)
		city._ground.transform = pose
		if i > 0:
			cache.cursor = 0
			city._mount_contacts = cache.mount
		if i == 4:
			city._ground.position += Vector3.UP
		var body := city._build_solids(city._ground, chunks)
		var actual := _static_contacts(city)
		var children := body.get_child_count()
		city.free()
		if i == 0:
			expected = actual
			continue
		if children or cache.cursor != 2 or (actual == expected) != (i != 4):
			return false
		if i == 1:
			original = cache.shapes[0]
		elif i == 2:
			if original != cache.shapes[0]:
				return false
			original.backface_collision = false
		elif i == 3 and (original == cache.shapes[0] or not cache.shapes[0].backface_collision):
			return false
	return true


func _tile_roundtrip(field: RefCounted) -> bool:
	const Ground := preload("res://scripts/pcg/valley_ground.gd")
	var ground := Ground.new()
	var offset := Vector2i.ZERO
	var data := {}
	for z in range(0, field.WIDTH, Ground.SIZE):
		for x in range(0, field.WIDTH, Ground.SIZE):
			offset = Vector2i(x, z)
			data = Ground._samples(field, offset)
			if data.get("top", -INF) > field.water_level + 2.0:
				break
		if data.get("top", -INF) > field.water_level + 2.0:
			break
	var original: HeightMapShape3D
	var proxy: RefCounted
	for i in 3:
		var host := Node3D.new()
		ground._prepared[offset] = data
		ground._tile(host, field, offset, true)
		var shape: HeightMapShape3D = host.get_child(0).get_node("Terrain").get_child(0).shape
		host.free()
		if shape.map_data != data.heights or not data.has("proxy"):
			return false
		if i == 0:
			original = shape
			proxy = data.proxy
		elif proxy != data.proxy or (original == shape) != (i == 1):
			return false
		if i == 1:
			var changed := shape.map_data
			changed[0] += 1.0
			shape.map_data = changed
	return true


func _mesh_roundtrip(samples: PackedFloat32Array) -> bool:
	const Batch := preload("res://scripts/environment/mesh_batch.gd")
	var land := preload("res://scripts/pcg/mainland/hinterland.gd").new()
	land._samples = samples.duplicate()
	var entries: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Batch.PropRecipes.CONFIG_PATH))
	var beach := {}
	var terrain := {}
	var surface: HeightMapShape3D
	var expected := []
	for i in 3:
		var library := Batch.MaterialLibrary.new()
		if not library.load_config():
			return false
		library.set_meta(&"island_prop_cache", beach)
		library.set_meta(&"hinterland_cache", terrain)
		var recipes := Batch.PropRecipes.new()
		recipes.native_grass = i != 2
		if not recipes.configure({"meadow": entries.meadow}, library) or beach.hit != (i == 1):
			return false
		if i == 2:
			land._samples[0] += 1.0
		var host := Node3D.new()
		land.attach(host, library, true)
		var mesh: ArrayMesh = host.get_node("Hinterland").mesh
		var current: HeightMapShape3D = host.get_node("Hinterland").get_child(0).get_child(0).shape
		host.free()
		if (current == surface) != (i == 1) or current.map_data[0] != land._samples[0] / land.PITCH:
			return false
		surface = current
		var part := recipes.get_parts("meadow", 0)[0]
		if terrain.hit != (i == 1) or part.mesh != part.levels[0]:
			return false
		if i == 0:
			expected = [mesh.get_faces(), part.mesh.get_faces()]
			mesh.clear_surfaces()
			part.mesh.clear_surfaces()
		elif i == 1 and expected != [mesh.get_faces(), part.mesh.get_faces()]:
			return false
	return true


func _forest_roundtrip() -> bool:
	const Batch := preload("res://scripts/environment/mesh_batch.gd")
	var cache := {}
	var faces := PackedVector3Array()
	var contacts := []
	for i in 2:
		var library := Batch.MaterialLibrary.new()
		if not library.load_config():
			return false
		library.set_meta(&"forest_cache", cache)
		var recipes := Batch.tree_recipes(library)
		if not recipes or cache.hit != (i == 1):
			return false
		var trunk := recipes.get_parts("pine", 0)[0]
		if trunk.mesh != trunk.levels[0]:
			return false
		var host := Node3D.new()
		if i == 1:
			library.set_meta(&"compact_contacts", true)
		var pose := Transform3D(Basis(Vector3.UP, 0.5).scaled_local(Vector3.ONE * 1.2), Vector3.ONE)
		var trees: Array[Dictionary] = [{"asset": "pine", "seed": 0, "transform": pose}]
		var mounted := Batch.attach_trees(host, trees, library, true)
		var current := _static_contacts(host.get_node("Trees")) if mounted else []
		host.free()
		if current.is_empty() or (i == 1 and current != contacts):
			print("Tree contact mismatch")
			return false
		contacts = current
		if i == 0:
			faces = trunk.mesh.get_faces()
			trunk.mesh.clear_surfaces()
		elif faces.is_empty() or trunk.mesh.get_faces() != faces:
			return false
		elif not _village_roundtrip(library):
			return false
	return true


func _village_roundtrip(library: RefCounted) -> bool:
	var recipes := preload("res://tests/village_recipes.gd").new()
	for kind in ["mill", "timber", "pottery"]:
		var half: Vector2 = preload("res://scripts/pcg/valley_plan.gd").HALF[kind]
		var site := {"kind": kind, "seed": 732, "bounds": Rect2(-half, half * 2.0)}
		var original := recipes.build(site)
		var first := Node3D.new()
		original.buildings.attach(first)
		var house := first.get_node("Buildings").get_child(0) as MeshInstance3D
		var faces := house.mesh.get_faces()
		var material := house.mesh.surface_get_material(0)
		house.mesh.clear_surfaces()
		first.free()
		var restored := recipes.build(site, Recipe.Commoners.new().furniture_pool())
		var second := Node3D.new()
		restored.buildings.attach(second)
		var rebuilt := second.get_node("Buildings").get_child(0) as MeshInstance3D
		var clean := rebuilt.mesh.get_faces() == faces and rebuilt.mesh.surface_get_material(0) != material
		second.free()
		if not clean:
			print("Village house mismatch ", kind)
			return false
		if Recipe._snapshot(original) != Recipe._snapshot(restored) \
				or original._fixed != restored._fixed or original._camera_pass != restored._camera_pass \
				or original.buildings.solid_chunks() != restored.buildings.solid_chunks() \
				or original.motion == restored.motion or original.pickups != restored.pickups \
				or original.work_frame != restored.work_frame or original.croft_frame != restored.croft_frame:
			print("Village mismatch ", kind)
			return false
		if kind == "mill" and (original._quarters.room.furniture != restored._quarters.room.furniture \
				or original._quarters.entry != restored._quarters.entry):
			return false
		var lanes := [Rect2(-1.5, -half.y, 3, half.y * 2), Rect2(-half.x, -1.5, half.x * 2, 3)]
		original._place_trees(library, lanes)
		restored._place_trees(library, lanes)
		if original.trees != restored.trees or Recipe._snapshot(original) != Recipe._snapshot(restored):
			print("Village planter mismatch ", kind)
			return false
		site.seed += 1
		recipes.build(site)
	return recipes.hits == 3


func _cache_roundtrip(folder: String) -> bool:
	var cold := _fixtures(folder, 0)
	var warm := _fixtures(folder, 0)
	var changed := _fixtures(folder, 1)
	return cold.hit == [false, false] and warm.hit == [true, true] and changed.hit == [false, false] \
			and cold.draw.size() > 1 and cold.draw == warm.draw and cold.slots == warm.slots \
			and cold.solids == warm.solids and cold.solids != changed.solids


func _direct_navigation() -> bool:
	for path in ["res://scripts/pcg/resident_navigation.gd", "res://scripts/ai/settlement_housing.gd"]:
		var code := FileAccess.get_file_as_string(path)
		if code.is_empty():
			return false
		for operation in ["bake_navigation_mesh", "bake_from_source_geometry_data",
				"parse_source_geometry_data", "direct_space_state", "Routine.walkable"]:
			if code.contains(operation):
				return false
	return true


func _navigation_roundtrip(folder: String) -> bool:
	const Nav := preload("res://scripts/pcg/resident_navigation.gd")
	var wall := PackedVector3Array([Vector3(0, 0, -3), Vector3(0, 2, -3), Vector3(0, 2, 3),
			Vector3(0, 0, -3), Vector3(0, 2, 3), Vector3(0, 0, 3)])
	var source := Nav.ground([wall], Rect2(-3, -3, 6, 6), 0.0)
	var starts := PackedVector3Array([Vector3(-2, 0, 0)])
	var aisles := PackedVector3Array([Vector3(-2, 0, 2)])
	var beds: Array[Transform3D] = [Transform3D(Basis.IDENTITY, aisles[0])]
	var cold := Nav.new()
	cold.prepare(folder, source, starts, aisles, beds)
	if cold.hit or cold.mesh().get_polygon_count() == 0:
		return false
	for point in cold.vertices:
		if point.x >= 0:
			return false
	var paths := [[0, PackedVector3Array([starts[0], aisles[0]])]]
	cold.store(paths)
	var warm := Nav.new()
	warm.prepare(folder, source, starts, aisles, beds)
	if not warm.hit or warm.vertices != cold.vertices or warm.polygons != cold.polygons or warm.routes != paths:
		return false
	var changed := Nav.new()
	var bunk := source.duplicate()
	bunk.penalties = PackedFloat32Array([4.0])
	changed.prepare(folder, bunk, starts, aisles, beds)
	if changed.hit:
		return false
	# Bad polygon indices with a valid checksum, then a truncated file.
	for corrupt in [false, true]:
		if corrupt:
			var file := FileAccess.open(cold._cache._path, FileAccess.WRITE)
			file.store_8(0)
			file.close()
		else:
			cold._cache.store(var_to_bytes([cold.vertices, [PackedInt32Array([0, 1, -1])], paths]))
		var repaired := Nav.new()
		repaired.prepare(folder, source, starts, aisles, beds)
		if repaired.hit or repaired.polygons != cold.polygons or not repaired.routes.is_empty():
			return false
		repaired.store(paths)
	var moved := Nav.new()
	beds[0].origin.x += 0.1
	moved.prepare(folder, source, starts, aisles, beds)
	beds[0].origin.x = aisles[0].x
	source.chunks.clear()
	var open := Nav.new()
	open.prepare(folder, source, starts, aisles, beds)
	return not moved.hit and not open.hit and open.polygons != cold.polygons


func _initialize() -> void:
	var scheduler := Scheduler.new()
	var old := {"at": [0, 1, 0], "children": []}
	var passed := _direct_navigation() and scheduler._summary(old) and not scheduler._summary({"at": [0, NAN, 0], "children": []})
	var limit := 123 + Scheduler.LOADING_BATCH_USEC
	passed = passed and not scheduler.batch_due(123, limit - 1) and scheduler.batch_due(123, limit)
	var east := Vector2(220, 0)
	var west := -east
	scheduler.origin(Vector3(-220, 0, 0))
	passed = passed and scheduler.nearer(west, east)
	scheduler.landing = Vector3(220, 0, 0)
	scheduler.origin(Vector3.ZERO)
	passed = passed and scheduler.nearer(east, west)
	scheduler.landing = Vector3.ZERO
	var delivered := []
	for center in [east, west, Vector2.ZERO, Vector2(600, 0)]:
		scheduler.queue_detail(center, delivered.append.bind(center))
	scheduler._commit_nearby(Vector2.ZERO, Vector2.ZERO)
	passed = passed and delivered == [Vector2.ZERO]
	scheduler._commit_nearby(Vector2.ZERO, Vector2(64, 0))
	passed = passed and delivered == [Vector2.ZERO, east]
	scheduler._commit_nearby(Vector2.ZERO, Vector2(-64, 0))
	scheduler._commit_nearby(Vector2(600, 0), Vector2(600, 0))
	passed = passed and delivered == [Vector2.ZERO, east, west, Vector2(600, 0)]
	passed = passed and scheduler._queued.is_empty() and scheduler.committed == 4
	scheduler.free()
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "cache":
		passed = passed and _occlusion_roundtrip(args[1].path_join("occlusion-test"))
		passed = passed and _prop_roundtrip(args[1].path_join("props-test"))
		passed = passed and _sand_roundtrip(args[1].path_join("sand-test"))
		passed = passed and _island_roundtrip(args[1].path_join("island-test"))
		passed = passed and _eager_island_roundtrip(args[1])
		passed = passed and _survey_roundtrip(args[1])
		passed = passed and _compact_roundtrip()
		passed = passed and _ring_roundtrip()
		passed = passed and _forest_roundtrip()
		passed = passed and _cache_roundtrip(args[1])
		passed = passed and _recipe_roundtrip(args[1])
		passed = passed and _navigation_roundtrip(args[1])
	print("PASS_world_load=", passed)
	quit(0 if passed else 1)
