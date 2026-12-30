extends "res://tests/batch_case.gd"

const Entry := preload("res://scenes/play_test.tscn")
const Rules := preload("res://scripts/gen/poi_regions.gd")
const Plan := Rules.Valley
const Region := preload("res://scripts/pcg/valley_region.gd")
const Shore := preload("res://scripts/environment/island_props.gd")
const Cards := preload("res://scripts/render/crown_impostors.gd")

var _passed := true
var _island: Node3D
var _world: Plan
var _state: Node3D
var _issues := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_passed = false
		push_error("Valley play: " + message)


func _run() -> void:
	seed(2485)
	var record := func(message): _issues.append(message)
	root.get_node("CollisionBounds").risk_found.connect(record)
	var entry: Node
	if "--shoal" in OS.get_cmdline_user_args():
		entry = Entry.instantiate()
		var plan := Rules.new()
		_check(plan.read_file(Rules.WORLD), "load the harbour regression plan")
		plan.valley = Plan.new(76)
		entry.get_node("Islet").pcg_plan = plan
		entry.get_node("Islet").playable = true
		root.add_child(entry)
		current_scene = entry
	else:
		entry = _start_play(true)
	_island = entry.get_node("Islet")
	_world = _island.pcg_plan.valley
	if "--shoal" in OS.get_cmdline_user_args():
		_check(_world.terrain_seed == 76, "use the alternate pier survey")
	_state = _island.course.player_state
	for tick in 4:
		await physics_frame
	var region: Node3D = _island.valley_region
	_check(region.cells.size() == 64 and region.places.size() == 6, "all cells and the six sites")
	_check(_issues.is_empty(), "sparse or overlapping collision compounds: %s" % str(_issues))
	_check(region.passages.size() == 2, "mine and submerged passages")
	_check(not region.find_children("MountainOcclusion", "OccluderInstance3D", true, false).is_empty(),
			"upland terrain occluders")
	_check(not region.find_children("BuildingOcclusion", "OccluderInstance3D", true, false).is_empty(),
			"valley structural occluders")
	_check(not _island.course.colony.kingdom.find_children("BuildingOcclusion", "OccluderInstance3D", true, false).is_empty(),
			"city structural occluders")
	_cover_contacts(region)
	_meadow_floor(region)
	_tree_partitions()
	_deck_contacts(region)
	if RenderingServer.get_rendering_device():
		_city_batches()
		_structures(region)
	_check(_island.course.resources._over_water(Vector3(_world.field.lakes[0].x, 0, _world.field.lakes[0].y)),
			"resources can hydrate at the head lake")
	_ground()
	_clearance()
	for site in _world.sites:
		if site.kind == "harbour":
			var pier := Vector3(site.at.x, _world.field.water_level + 0.93, site.at.y + Plan.Field.pier_length(site.extra))
			await _cross(site.origin, pier, "pier")
	var tip := _world.routes.jetty
	_check(tip.is_finite() and region.has_node("Spring"), "lake pavilion")
	if tip.is_finite() and region.has_node("Spring"):
		await _cross(region.get_node("Spring").global_position, Vector3(tip.x, _world.field.water_level + 0.91, tip.y),
				"spring landing")
	for id: int in region.passages:
		var path: PackedVector3Array = region.passages[id]
		await _cross(path[0], path[1], "passage %d" % id, id == 12)
	for link in _world.routes.bridges:
		if not link.causeway:
			await _cross(link.start, link.end, "crossing %s" % link.start)
	await _supplies()
	if RenderingServer.get_rendering_device():
		await _water()
	root.get_node("CollisionBounds").risk_found.disconnect(record)
	if not batch_finished.is_valid():
		unload_current_scene()
		for tick in 6:
			await process_frame
	print("PASS_VALLEY_PLAY=", _passed)
	_case_done(0 if _passed else 1)


## Check settled items after travelling. A visible crate or an underwater
## passage can put a pickup behind a wall even when its origin is in range.
func _supplies() -> void:
	var bag: Node3D = _island.course.resources
	var expected := ["grain", "flour", "mill_amber", "oatcake", "mycelium", "mushroom", "oil_fruit", "clay", "fired_shell",
			"stone", "mushroom", "grain", "clay", "fired_shell", "stone"]
	if _world.mainland:
		expected.append_array(["berry", "berry", "berry", "gel", "gel"])
		var landmarks: Node3D = _island.opening.layer
		if is_instance_valid(landmarks) and "offerings" in landmarks:
			for point in landmarks.offerings:
				expected.append("mill_amber")
	var family = _island.course.colony
	var wild: Dictionary = _island.valley_region.cover.harvest
	var region: Node3D = _island.valley_region
	if _world.terrain_seed == 2485:
		_check("fungi" in wild.values(), "woodland mushrooms remain available")
	for plot: RefCounted in family.garden.crops.plots:
		var at := Vector2(plot.at.x, plot.at.z)
		if not wild.has(at):
			continue
		if plot.id == "fungi":
			_check(region.cover.under_crown(region.cells, at), "mushrooms grow under tree crowns")
			const Cover := preload("res://scripts/pcg/valley_cover.gd")
			var bounds := Plan.cell_bounds(Plan.cell_at(at))
			var masks: Array[Dictionary] = region.cover._masks(_island.pcg_plan, bounds)
			var step := float(Cover.MEADOW_TILE) / Cover.MEADOW_STEPS
			var center := bounds.position + (((at - bounds.position) / step).floor() + Vector2.ONE * 0.5) * step
			_check(Cover.forest_floor(_world, at) and Cover._excluded(at, "grass", masks)
					and Cover._meadow_sample(_world, center, masks).a == 0.0,
					"woodland mushrooms clear their planted meadow cell")
		if not plot.visual.has_node("Heads"):
			continue
		_check(plot.visual.get_child_count() == 2, "wild plants have only heads and label")
		for item in plot.items:
			var mesh: MeshInstance3D = item.get_child(1)
			var p := mesh.global_position
			var ground := _world.field.height(Vector2(p.x, p.z))
			_check(is_equal_approx(p.y + mesh.mesh.get_aabb().position.y, ground), "wild yield touches terrain")
	_check("near" in wild.values() and "chia" in wild.values(), "renewable fruit and seeds")
	for source: String in wild.values():
		var habitat: Dictionary = family.catalog.habitats[source]
		var outputs: Dictionary = family.catalog.harvests[habitat.harvest_id].outputs
		for kind: String in outputs:
			for i in int(outputs[kind]):
				expected.append(kind)
	var branches: Array[Vector2] = region.cover.firewood(_island.pcg_plan, region.cells)
	if family.first_fire:
		for offset in family.first_fire.WOOD:
			expected.append("wood")
	for at in branches:
		expected.append("wood")
	var picked := 0
	for item in bag.loose.duplicate():
		var p: Vector3 = item.global_position
		if not Plan.Field.RECT.has_point(Vector2(p.x, p.z)):
			continue
		if item.has_meta(&"outdoor_wood"):
			var at := Vector2(p.x, p.z)
			_check(item.kind == "wood" and at in branches, "planned outdoor branch at %s" % at)
			branches.erase(at)
		_check(item.kind in expected, "unexpected valley stock %s" % item.kind)
		if await _collect(bag, item):
			expected.erase(item.kind)
			picked += 1
			_check(bag.consume_items([item]), "empty bag for next pickup")
		else:
			_check(false, "could not collect %s at %s" % [item.kind, p])
	print("VALLEY picked=", picked, " missing=", expected)
	_check(branches.is_empty(), "all planned branches")
	_check(expected.is_empty(), "all site supplies")


func _collect(bag: Node3D, item: RigidBody3D) -> bool:
	if item.global_position.y < _world.field.water_level:
		# Crest supports the stone beneath the lock roof. Without its wave
		# probes the same stone rolls to the lake bed, reachable on foot.
		var path: PackedVector3Array = _island.valley_region.passages[12]
		if item.global_position.y >= minf(path[0].y, path[1].y):
			await _cross(path[0], path[1], "lock pickup", true, item)
			return item in bag.carried and item not in bag.loose
	var space := _island.get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = 0.49
	var body := PhysicsShapeQueryParameters3D.new()
	body.shape = sphere
	body.collision_mask = PhysicsLayers.WORLD
	# Stand alongside the item or on its supporting crate. Leave line of
	# sight, capacity, reach and the actual input to the game.
	for radius in [0.63, 0.30]:
		for step in 12:
			var p := item.global_position
			var at := p + Vector3.BACK.rotated(Vector3.UP, step * TAU / 12.0) * float(radius)
			body.exclude = [_state.body.body_rid()]
			var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.94,
					at + Vector3.DOWN * 1.25, PhysicsLayers.WORLD, body.exclude)
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or hit.normal.y < 0.65:
				continue
			var center: Vector3 = hit.position + Vector3.UP * 0.56
			body.transform = Transform3D(Basis.IDENTITY, center)
			if not space.intersect_shape(body).is_empty():
				continue
			_state.spawn("stone" if p.y < _world.field.water_level else "primitive", center)
			_island.camera.arrive(center, p)
			for tick in 40:
				await physics_frame
			if bag._nearby([]) != item:
				continue
			Input.action_press("cargo_collect")
			for tick in 2:
				await physics_frame
			Input.action_release("cargo_collect")
			for tick in 2:
				await physics_frame
			return item in bag.carried and item not in bag.loose
	return false


## A reflection plane on a material is ineffective if the corresponding
## geometry is missing from the mirror camera's layer.
func _shore_materials(sea: Node) -> void:
	var library: RefCounted = _island._material_library
	var foliage: ShaderMaterial = library.get_material("beach_frond")
	for pair in [[&"pine_needles", &"pine_mask"], [&"willow_sprays", &"willow_mask"], [&"oak_sprays", &"oak_mask"]]:
		var atlas := foliage.get_shader_parameter(pair[0]) as Texture2D
		var mask := foliage.get_shader_parameter(pair[1]) as Texture2D
		_check(atlas and mask and mask.get_size() == atlas.get_size(), "published coverage for %s" % pair[0])
	var reflected: Array = sea.shore_materials.duplicate()
	if foliage in reflected and foliage.has_meta(Cards.KEY):
		var bank: Cards = foliage.get_meta(Cards.KEY)
		for card: Cards.Card in bank.cards.values():
			_check(card.material.get_shader_parameter(&"directions") == card.atlas, "bound crown atlas")
			reflected.append(card.material)
	var seen := {}
	for node: GeometryInstance3D in _island.valley_region.find_children("*", "GeometryInstance3D", true, false):
		var finish := node.material_override as ShaderMaterial
		if not finish:
			continue
		_check((node.layers & 1) != 0 and (node.layers & Shore.SHORE_MASK) != 0
				and finish in reflected, "missing reflection on %s (%s, layers %d)" % [
					node.get_path(), finish.shader.resource_path if finish.shader else "no shader", node.layers])
		seen[finish] = true
	for id in ["valley_ground", "valley_cover", "valley_shrub", "beach_sedge", "valley_outpost_wood", "valley_outpost_masonry"]:
		_check(seen.has(library.get_material(id)), "missing valley finish %s" % id)
	for id in ["outpost_wood", "outpost_masonry"]:
		var normal: ShaderMaterial = library.get_material(id)
		var mirror: ShaderMaterial = library.get_material("valley_" + id)
		_check(normal.shader != mirror.shader and library.responses[id] == library.responses["valley_" + id],
				"independent clipping with the same weather response on %s" % id)
		for key in ["roughness_dry", "roughness_wet", "weather_history", "use_vertex_tint", "joinery"]:
			var value: Variant = normal.get_shader_parameter(key)
			_check(value != null and value == mirror.get_shader_parameter(key), "%s on %s" % [key, id])
	print("VALLEY reflected finishes=", seen.size())


## Check the actual GPU field after crossing into each basin. A collision ray
## alone cannot detect a stale island bed, a reversed current or dry land that
## Crest still treats as open ocean.
func _water() -> void:
	var sea := _island.get_node("Water/Sea")
	var field := _world.field
	var channel := Vector2(field.channel_x(185.0), 185.0)
	var bank: Vector2 = _world.routes.access[7]
	_island.adjust_weather({"rain": 0.0, "temperature": -3.0, "snow": 1.0})
	for at: Vector2 in [field.lakes[0], channel, field.lakes[1], bank]:
		var wet := at != bank
		var p := Vector3(at.x, field.water_level - 1.0 if wet else field.height(at) + 0.8, at.y)
		_state.spawn("water" if wet else "primitive", p)
		_island.camera.arrive(p, p + Vector3.FORWARD * 3)
		var water := {}
		var submerged := 0
		var surfaces = _island.weather.surfaces
		var tick := Engine.get_physics_frames()
		for i in 24:
			await process_frame
			water = sea.sample(_island, at, 0.15)
			var receiver = surfaces.moving[_state.body.get_instance_id()]
			if wet and sea.contacts.wet and receiver.position().y < field.water_level - 0.15:
				_check(not receiver.exposed and receiver.snow == 0.0, "snow under water at %s" % at)
				submerged += 1
		_check(water.tick >= tick and water.valid == wet, "fresh wet/dry sample at %s" % at)
		var expected := maxf(0.0, field.water_level - field.height(at))
		_check(absf(water.depth - expected) < 0.35, "Crest depth at %s" % at)
		if wet:
			_check(submerged > 0, "underwater weather contact at %s" % at)
		if at == channel:
			var bed := field.beds[field.nearest(at)]
			_check(water.velocity.y > 0.15 and water.velocity.distance_to(Vector2(bed.y, bed.z)) < 0.05,
					"current follows the river")
		print("VALLEY water=", at, " depth=", water.depth, " current=", water.velocity, " submerged=", submerged)
	_shore_materials(sea)


## Validate the placed poses too. A shared local mesh with a lost scale or
## surface tilt would otherwise leave every hillside collider misaligned.
func _cover_contacts(region: Node3D) -> void:
	var shapes := {}
	var solids := 0
	var batches := 0
	for species in ["bloom", "reed", "hedge", "thicket", "fern"]:
		var source: ArrayMesh = region.cover._recipes[species].mesh
		if species == "hedge":
			var arrays := source.surface_get_arrays(0)
			var count := source.surface_get_array_len(0)
			_check(source.get_surface_count() == 1 and arrays[Mesh.ARRAY_TEX_UV2].size() == count
					and arrays[Mesh.ARRAY_TANGENT].size() == count * 4, "hedge batches veined leaves with stems")
		var imported := ImporterMesh.from_mesh(source)
		_check(imported.get_surface_lod_count(0) == 2, species + " has two reduced buffers")
		var previous := source.surface_get_array_index_len(0)
		for level in imported.get_surface_lod_count(0):
			var count := imported.get_surface_lod_indices(0, level).size()
			_check(count > 0 and count < previous and count % 3 == 0, species + " reduces geometry")
			previous = count
	for key: Vector2i in region.cells:
		var host: Node3D = region.cells[key].get_node_or_null("Cover")
		if not host:
			continue
		# The dummy renderer returns identity for every instance. Rebuild
		# the seeded stream, and also inspect the uploaded poses on a GPU.
		var bounds := Plan.cell_bounds(key)
		var masks: Array[Dictionary] = region.cover._masks(_island.pcg_plan, bounds)
		var poses: Dictionary = region.cover.placements(_world, key, bounds.position, masks, {})
		_tree_contacts(host, poses, bounds.position)
		var batch: MultiMesh
		var species: String
		var index := 0
		for node in host.get_children():
			if node.name == "Hedge":
				_check(node.material_override != null, "hedge has a material with or without a shoreline pass")
			if node is MultiMeshInstance3D:
				batch = node.multimesh
				species = node.name.to_lower()
				index = 0
				if region.cover._recipes[species].grass:
					_check(node.visibility_range_end >= 56.0 and node.visibility_range_end_margin > 0.0,
							"ground cover has distance culling with hysteresis")
				if region.cover._recipes[species].solid:
					batches += batch.instance_count
				continue
			if not node is StaticBody3D:
				continue
			var collider := node.get_child(0) as CollisionShape3D
			var visual: Transform3D = poses[species][index]
			if RenderingServer.get_rendering_device():
				_check(batch.get_instance_transform(index).is_equal_approx(visual), "uploaded pose " + species)
			var body: Transform3D = node.transform * collider.transform
			_check(visual.is_equal_approx(body) and collider.shape == region.cover._recipes[species].solid,
					"same local pose for " + species)
			if species in region.cover.Flora.STONES and not shapes.has(species):
				var faces: PackedVector3Array = collider.shape.get_faces()
				_check(faces == batch.mesh.get_faces() and collider.shape.backface_collision, "same rock faces " + species)
				shapes[species] = true
			solids += 1
			index += 1
	_check(shapes.size() == region.cover.Flora.STONES.size() and solids == batches and solids > 0,
			"one exact collider per tree or rock")
	print("VALLEY cover_bodies=", solids, " rock_variants=", shapes.size())


func _meadow_floor(region: Node3D) -> void:
	const Cover := preload("res://scripts/pcg/valley_cover.gd")
	var plot_mask: Array[Dictionary] = [{"plot": Vector2.ZERO}]
	_check(not Cover._excluded(Vector2(0.4, 0.0), "grass", plot_mask)
			and Cover._excluded(Vector2(0.4, 0.0), "flowers", plot_mask)
			and Cover._excluded(Vector2(2.4, 0.0), Cover.TREES[0], plot_mask),
			"harvest roots shorten blades without clearing cells or changing tree and flower spacing")
	var batches := region.find_children("Meadow", "Node3D", true, false)
	var instances := 0
	for layer in batches:
		for batch: MultiMeshInstance3D in layer.get_children():
			instances += batch.multimesh.instance_count
			_check(batch.multimesh.mesh == region.cover._floor_mesh and batch.multimesh.use_custom_data,
					"shared blade mesh and terrain offsets")
			_check(batch.multimesh == region.cover._floor_instances and
					batch.multimesh.instance_count == Cover.MEADOW_TILE * Cover.MEADOW_TILE * 100,
					"all tiles reuse one hundred blades per square metre")
			_check(batch.material_override == region.cover._meadow_material and
					batch.material_override.get_shader_parameter("ground_grid") == region.cover._terrain_layers and
					batch.layers & Shore.SHORE_MASK != 0, "shared terrain texture and reflection layer")
			_check(batch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
					"full detail blades never enter the shadow pass")
			var shadow := batch.get_node_or_null("BladeShadows") as MultiMeshInstance3D
			_check(shadow != null and shadow.multimesh == region.cover._shadow_instances and
					is_equal_approx(shadow.visibility_range_end, Cover._blade_shadow_range(batch.custom_aabb)) and
					shadow.custom_aabb == batch.custom_aabb and shadow.extra_cull_margin == batch.extra_cull_margin and
					shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and
					shadow.material_override == batch.material_override and
					shadow.get_instance_shader_parameter("terrain_layer") ==
					batch.get_instance_shader_parameter("terrain_layer"),
					"shadow blades follow the same terrain and wind without a colour pass")
	_check(instances > 0, "low grass present")
	var cover = region.cover
	var meadow: ShaderMaterial = cover._meadow_material
	var crown: ShaderMaterial = cover._library.get_material("beach_frond")
	var ground: ShaderMaterial = cover._library.get_material("valley_ground")
	var dry: bool = meadow.shader != cover._library.vegetation_shader(meadow.shader, false)
	for quality in [0, 1, 2]:
		cover.set_grass_quality(quality)
		_check(meadow.render_priority < crown.render_priority and crown.render_priority < ground.render_priority,
				"draw meadow blades before crowns and terrain at every grass quality")
		if quality == 0:
			var total := 0
			for patch: MultiMesh in cover._patches:
				total += patch.instance_count
			_check(total == 6400 * Cover.PATCH_TILES * Cover.PATCH_TILES, "low meadow budget")
		else:
			_check(cover._floor_instances.visible_instance_count == [0, 19200, 25600][quality], "meadow density")
		for layer in batches:
			for batch: MultiMeshInstance3D in layer.get_children():
				var index: int = batch.get_instance_shader_parameter("terrain_layer")
				var expected = cover._patches[Cover._patch_index(index)] if quality == 0 else cover._floor_instances
				_check(batch.multimesh == expected, "meadow switches to the correct tile")
		for material: ShaderMaterial in [meadow, ground]:
			var source: Shader = cover._patch_shaders[material] if quality == 0 else cover._base_shaders[material]
			_check(material.get_shader_parameter("root_shadow") == cover._contacts[quality]
					and material.shader == cover._library.vegetation_shader(source, dry and material == meadow),
					"grass and ground share the contact period")
		_check(cover._shadow_instances.visible_instance_count == (12800 if quality == 2 else 0), "grass shadows")
	var world := Plan.new(71)
	world.field = Plan.Field.new()
	var field := world.field
	field.heights.resize(Plan.Field.SIDE * Plan.Field.SIDE)
	field.heights.fill(2.0)
	field.track.resize(field.heights.size())
	var corner := Plan.cell_bounds(Vector2i(2, 3)).position
	var masks: Array[Dictionary] = []
	var full := Cover._meadow_tile(world, corner, Vector2.ZERO, masks)
	_check(not full.is_empty() and full.grid.get_size() == Vector2i.ONE * Cover.MEADOW_STEPS,
			"continuous dry meadow")
	var lot := Rect2(corner, Vector2(Cover.MEADOW_TILE * 0.5, Cover.MEADOW_TILE))
	masks.append({"lot": lot})
	var kept := Cover._meadow_tile(world, corner, Vector2.ZERO, masks)
	_check(full.bounds.is_equal_approx(AABB(Vector3(0, 1.7, 0), Vector3(16, 2.1, 16))),
			"dense meadow keeps the whole tile")
	_check(kept.bounds.is_equal_approx(AABB(Vector3(8, 1.7, 0), Vector3(8, 2.1, 16))),
			"bounds skip the lot and include the full first and last live cells")
	var strip := Cover._meadow_tile(world, corner, Vector2.ZERO,
			[{"lot": Rect2(corner + Vector2(0, 0.8), Vector2(16, 15.2))}])
	_check(strip.bounds.is_equal_approx(AABB(Vector3(0, 1.7, 0), Vector3(16, 2.1, 0.8))),
			"single grass row keeps its depth on the Z axis")
	var reach := Cover._blade_shadow_range(strip.bounds)
	_check(reach < Cover._blade_shadow_range(full.bounds) and reach > 11.0 + Vector3(8, 1.46, 0.4).length(),
			"narrow banks skip distant shadow batches but retain the steepest corner root")
	_check(Cover._blade_shadow_range(AABB(Vector3.ZERO, Vector3(16, 24, 16))) == 25.0,
			"steep tiles retain the original shadow range cap")
	for row in Cover.MEADOW_STEPS:
		for col in Cover.MEADOW_STEPS:
			var sample: Color = full.grid.get_pixel(col, row)
			_check(sample.is_equal_approx(Color(1.982, 0, 0, 1)), "level ground and buried root")
			var expected := Color(0, 0, 0, 0) if col * 2 < Cover.MEADOW_STEPS else sample
			_check(kept.grid.get_pixel(col, row) == expected, "lot preserves neighboring grass")
	field.track.fill(1.0)
	_check(Cover._meadow_tile(world, corner, Vector2.ZERO, []).is_empty(), "paths stay clear")
	field.track.fill(0.0)
	field.heights.fill(0.0)
	_check(Cover._meadow_tile(world, corner, Vector2.ZERO, []).is_empty(), "water stays clear")


func _tree_contacts(host: Node3D, poses: Dictionary, corner: Vector2) -> void:
	var recipes = _island._material_library.get_meta(&"mainland_trees")
	var footprints: Array = host.get_meta("crowns")
	var expected := {}
	var contacts := {}
	var samples: Array[Dictionary] = []
	for id in preload("res://scripts/pcg/valley_cover.gd").TREES:
		for pose: Transform3D in poses[id]:
			var at := corner + Vector2(pose.origin.x, pose.origin.z)
			samples.append({"asset": id, "seed": hash(at), "transform": pose})
			for part: Dictionary in recipes.get_parts(id, hash(at)):
				if not expected.has(part.mesh):
					expected[part.mesh] = []
				expected[part.mesh].append(pose)
				if part.lod_role == "trunk":
					contacts[pose.origin] = [pose, part.levels.back()]
				else:
					var source: AABB = part.mesh.get_meta(&"placement_bounds")
					var box := pose * source
					var footprint := Rect2(corner + Vector2(box.position.x, box.position.z),
							Vector2(box.size.x, box.size.z))
					_check(footprint in footprints, "fungi use the relocated source footprint")
	var trees := host.get_node_or_null("Trees")
	if trees:
		_forest_detail(trees, samples)
		for node in trees.get_children():
			if node is MultiMeshInstance3D:
				var batch: MultiMesh = node.multimesh
				var group: Array = expected.get(batch.mesh, [])
				_check(group.size() == batch.instance_count, "shared recipe batch")
				if RenderingServer.get_rendering_device():
					for i in group.size():
						_check(batch.get_instance_transform(i).is_equal_approx(group[i]), "tree pose")
				expected.erase(batch.mesh)
			elif node is StaticBody3D:
				var origin: Vector3 = node.position
				_check(contacts.has(origin), "one body per trunk")
				if not contacts.has(origin):
					continue
				var pose: Transform3D = contacts[origin][0]
				var proxy: ArrayMesh = contacts[origin][1]
				if proxy.has_meta(&"trunk_capsule"):
					_check(node.get_child_count() == 1, "single mature oak contact")
					for collider: CollisionShape3D in node.get_children():
						var center: Vector3 = proxy.get_meta(&"trunk_center")
						_check(pose.translated_local(center).is_equal_approx(node.transform * collider.transform),
								"mature oak capsule pose")
						_check(collider.shape == proxy.get_meta(&"trunk_capsule"), "shared oak capsule")
					contacts.erase(origin)
					continue
				var count := 0
				for collider: CollisionShape3D in node.get_children():
					_check(pose.is_equal_approx(node.transform * collider.transform), "wood pose")
					_check(collider.shape in proxy.get_meta(&"wood_contacts"), "shared wood proxy")
					count += collider.shape.get_faces().size()
				_check(count == proxy.get_faces().size(), "all wood triangles retained")
				contacts.erase(origin)
	_check(expected.is_empty() and contacts.is_empty(), "all tree parts and trunk contacts present")


func _forest_detail(trees: Node3D, samples: Array[Dictionary]) -> void:
	var forest := trees.get_node_or_null("../ForestHLOD")
	var gpu := RenderingServer.get_rendering_device() != null
	if not gpu:
		forest = preload("res://scripts/pcg/forest_hlod.gd").new()
		forest.setup(trees, samples, _island._material_library)
	if not forest:
		_check(false, "playable forest has a detail controller")
		return
	var bodies := trees.find_children("*", "StaticBody3D", false, false)
	var view := Transform3D.IDENTITY
	forest.select_detail(view, 0.01, true)
	_check(forest.visible and not trees.visible, "far proxy replaces local batches")
	var count := 0
	var distant_indices := 0
	var poses := {}
	for sample in samples:
		poses[sample.transform.origin] = sample.transform
	var copies := {}
	for node: MultiMeshInstance3D in forest.get_children():
		if not node.visible:
			continue
		var batch := node.multimesh
		_check(node.layers == trees.get_child(0).layers, "same reflection layers")
		if batch.mesh is QuadMesh:
			var arrays := batch.mesh.surface_get_arrays(0)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			_check(indices.size() == 6, "two triangles per distant crown")
			distant_indices += indices.size() * batch.visible_instance_count
		else:
			var indices: int = batch.mesh.surface_get_array_index_len(0)
			distant_indices += (indices if indices > 0 else batch.mesh.surface_get_array_len(0)) * batch.visible_instance_count
		count += batch.visible_instance_count
		if gpu:
			for i in batch.visible_instance_count:
				var pose := batch.get_instance_transform(i)
				_check(poses.has(pose.origin) and pose.is_equal_approx(poses[pose.origin]), "far tree pose")
				copies[pose.origin] = copies.get(pose.origin, 0) + 1
	_check(count == samples.size() * 2, "one distant trunk and crown per tree")
	_forest_bounds(forest)
	var local_indices := 0
	var checked := {}
	for tree in forest._parts.size():
		var choices: Array = forest._parts[tree]
		for mesh: ArrayMesh in choices[2]:
			local_indices += maxi(mesh.surface_get_array_index_len(0), mesh.surface_get_array_len(0))
		_check(choices[3][0] == choices[4][0] and choices[2][0] != choices[3][0],
				"LOD2 keeps its own trunk, distant crowns share the far trunk")
		var medium: ArrayMesh = choices[3][1]
		var small: ArrayMesh = choices[4][1]
		if checked.has(medium):
			continue
		checked[medium] = true
		var data := medium.surface_get_arrays(0)
		var tags: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
		var cutouts := 0
		var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		for index in indices:
			if tags[index].x > 1.5:
				cutouts += 1
		_check(small.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] == null, "small crown stays solid")
		# A sparse willow can fill four of the five broadleaf clusters, like a 40-face pine.
		var species: String = samples[tree].asset
		if species in ["oak", "willow"]:
			var faces := small.surface_get_array_index_len(0) / 3
			_check(faces == 50 or (species == "willow" and faces == 40), "broadleaf crown budget")
			_check(cutouts > 0 and cutouts <= 40 * 3 and cutouts % 6 == 0, "complete broadleaf silhouette cards")
		else:
			_check(cutouts == 0 and indices.size() > 112 * 3, "pine retains solid needle fans")
		_check(small.surface_get_array_index_len(0) < medium.surface_get_array_index_len(0)
				and medium.surface_get_array_index_len(0) <= 600, "two crown budgets")
	_check(distant_indices > 0 and distant_indices < local_indices, "proxy reduces submitted geometry beyond LOD2")
	if gpu:
		for origin: Vector3 in poses:
			_check(copies.get(origin) == 2, "each distant pose retained")
	for i in forest.CUTS.size():
		var limit: float = forest.CUTS[i]
		_check(forest.level_for(limit, i) == i and forest.level_for(limit, i + 1) == i + 1, "pixel hysteresis")
		_check(forest.level_for(limit * 0.89, i) == i + 1 and forest.level_for(limit * 1.11, i + 1) == i, "pixel cuts")
	if samples.size() >= 2:
		var delta: Vector3 = forest._centers[1] - forest._centers[0]
		if delta.length() > 0.1:
			var axis := delta.normalized()
			var up := Vector3.UP if absf(axis.y) < 0.98 else Vector3.RIGHT
			var mixed := Transform3D(Basis.looking_at(axis, up), forest._centers[0])
			forest.select_detail(mixed.affine_inverse(), 8.0 * delta.length() / forest._heights[1])
			_check(forest._levels[0] < forest._levels[1], "independent projected size in one grove")
			for i in samples.size():
				for part in 2:
					var slot: int = forest._slots[part][i]
					var key: Array = forest._key(i, forest._levels[i], part)
					_check(forest._owners[key][slot] == i, "packed tree slot")
					if gpu:
						var multi: MultiMesh = forest._batches[key].multimesh
						_check(multi.get_instance_transform(slot).is_equal_approx(samples[i].transform),
								"packed tree transform")
			_forest_bounds(forest)
	forest.select_detail(view, 10000.0, true)
	_check(trees.visible == forest._near_zones.is_empty() and trees.visible != forest.visible,
			"keep refined full-detail batches active")
	_forest_bounds(forest)
	_check(bodies == trees.find_children("*", "StaticBody3D", false, false), "same trunk bodies")
	if not gpu:
		forest.free()


func _tree_partitions() -> void:
	const Forest := preload("res://scripts/pcg/forest_hlod.gd")
	var samples: Array[Dictionary] = []
	for i in 48:
		var point := Vector3(i % 20, 0, i / 20)
		if i >= 20:
			point.x += 32
		if i >= 39:
			point.z += 32
		samples.append({"asset": "oak", "seed": 1, "transform": Transform3D(Basis.IDENTITY, point)})
	var forest := Forest.new()
	var host := Node3D.new()
	var library = _island._material_library
	_check(Forest.Batch.attach_trees(host, samples, library, false), "forest test meshes")
	var trees := host.get_node("Trees") as Node3D
	forest.setup(trees, samples, library)
	_check(forest._key(0, 0, 0) != forest._key(16, 0, 0), "20 trees split at 16m")
	_check(forest._key(20, 1, 0) == forest._key(36, 1, 0), "19 trees keep the quadrant")
	_check(forest._key(0, 2, 0) == forest._key(16, 2, 0), "LOD2 keeps 32m")
	_check(forest._key(0, 3, 0) == forest._key(20, 3, 0), "distant trunks share the parent")
	_check(forest._levels.count(-1) == samples.size(), "new forest starts unselected")
	var view := Transform3D(Basis.IDENTITY, Vector3(0, 0, -5))
	forest.select_detail(view, 100.0, false, 0.5)
	for i in samples.size():
		var point := view * forest._centers[i]
		var pixels := forest._heights[i] * 100.0 / maxf(maxf(point.length() * 0.5, -point.z), 0.01)
		var expected := 0
		while expected < Forest.CUTS.size() and pixels < Forest.CUTS[expected] * (1.0 - Forest.MARGIN):
			expected += 1
		_check(forest._levels[i] == expected, "initial forest level at tree %d" % i)
	forest.free()
	forest = Forest.new()
	samples.resize(47)
	forest.setup(trees, samples, library)
	_check(forest._key(0, 0, 0) == forest._key(20, 0, 0), "47 trees keep the parent")
	forest.free()
	forest = Forest.new()
	samples.resize(3)
	samples[0].transform.origin.x = -0.1
	samples[1].transform.origin.x = 0.0
	samples[2].transform.origin.x = 15.9
	forest.setup(trees, samples, library, true)
	for level in 5:
		_check(forest._key(0, level, 1) != forest._key(1, level, 1)
				and forest._key(1, level, 1) == forest._key(2, level, 1), "town cells across zero")
	for scale in [0.1, 10000.0, 0.1]:
		forest.select_detail(Transform3D.IDENTITY, scale, true)
		_check(not trees.visible and forest.visible, "town retains partition at every detail")
		_forest_bounds(forest)
	forest.free()
	host.free()


func _city_batches() -> void:
	var city: Node3D = _island.course.colony.kingdom
	var bound := 0
	for host in [city._ground, city._ground.get_node_or_null("Courtyard")]:
		if not host:
			continue
		var motion = city._motion if host == city._ground else city._courtyard_motion
		var used := {}
		for joint in motion.joints:
			for piece in joint.pieces:
				var node := host.get_node(piece.group) as MultiMeshInstance3D
				var slot := [piece.mesh, piece.index]
				_check(not used.has(slot) and node.multimesh == piece.mesh, "unique district joint")
				used[slot] = true
				if "__" in piece.group:
					bound += 1
					var actual: Transform3D = piece.mesh.get_instance_transform(piece.index)
					_check(actual.is_equal_approx(joint.pose * piece.local), "district joint pose")
	_check(bound > 0, "animated pieces in district batches")
	print("VALLEY district joints=", bound)


func _forest_bounds(forest: Node3D) -> void:
	_check(forest.get_child_count() <= forest._batches.size() + 2, "at most one spare per tree part")
	for key in forest._batches:
		var node: MultiMeshInstance3D = forest._batches[key]
		var owners: Array = forest._owners[key]
		_check(node.visible and not owners.is_empty(), "empty batch retired")
		var expected: Mesh = key[0]
		if node.multimesh.mesh is QuadMesh:
			var card: Cards.Card = forest._cards.cards.get(expected) if forest._cards else null
			_check(card and node.material_override == card.material and card.mesh.custom_aabb == expected.get_aabb(),
					"registered distant crown with source bounds")
			if card:
				expected = card.mesh
		_check(node.multimesh.mesh == expected and node.multimesh.visible_instance_count == owners.size(),
				"reused tree batch matches mesh and active count")
		if owners.is_empty():
			continue
		var mesh: AABB = key[0].get_aabb()
		var bounds: AABB = forest._poses[owners[0]] * mesh
		for tree: int in owners:
			var pose: Transform3D = forest._poses[tree]
			if forest._poses.size() >= forest.DENSE and forest._levels[tree] < 3:
				var zone := int(pose.origin.x >= 32.0) + 2 * int(pose.origin.z >= 32.0)
				if forest._levels[tree] < 2 and forest._capacity[zone] >= 20:
					zone = 4 + floori(pose.origin.x / 16) + 4 * floori(pose.origin.z / 16)
				_check(zone == key[1], "tree retained in its adaptive cell")
			bounds = bounds.merge(pose * mesh)
		_check(node.multimesh.custom_aabb.is_equal_approx(bounds), "only active poses bound the batch")


## Match all stationary load-bearing pieces to the physical triangles in
## local coordinates. Grouping by cell must retain winding and duplicates.
func _structures(region: Node3D) -> void:
	var pieces := 0
	var faces := 0
	var bodies := 0
	for host in region.get_children():
		if host.name.begins_with("Cell_"):
			continue
		var moving := {}
		if region._motion.has(host):
			for joint in region._motion[host].joints:
				for piece in joint.pieces:
					if not moving.has(piece.mesh):
						moving[piece.mesh] = {}
					moving[piece.mesh][piece.index] = true
		var expected := {}
		# Buildings live below a nested mesh layer. Rebuild their solid-only
		# recipe, including furniture, independently of the live physics bodies.
		if host.has_meta("site"):
			var site: Dictionary = host.get_meta("site")
			var kit: Region.Kit
			if site.kind in ["mill", "timber", "pottery"]:
				kit = Region.Village.new()
				kit.village(site, true)
			else:
				kit = Region.Landmark.new()
				kit.landmark(site, _world.field, true)
			for chunk in kit.buildings.solid_chunks():
				_triangles(expected, chunk)
		var actual := {}
		for node in host.get_children():
			if node is StaticBody3D:
				var collider := node.get_child(0) as CollisionShape3D
				var solid := collider.shape as ConcavePolygonShape3D
				if not solid:
					continue
				_check(solid.backface_collision, "back faces on %s" % host.name)
				var triangles := solid.get_faces()
				_triangles(actual, node.transform * (collider.transform * triangles))
				faces += triangles.size() / 3
				bodies += 1
			elif node is MultiMeshInstance3D and node.get_meta("surface") != "lamp" \
					and not node.name.ends_with("_step") and node.name != "outpost_masonry_ironwork":
				var batch: MultiMesh = node.multimesh
				var animated: Dictionary = moving.get(batch, {})
				var shape := batch.mesh.get_faces()
				for i in batch.instance_count:
					if animated.has(i):
						continue
					var pose := batch.get_instance_transform(i)
					var size := pose.basis.get_scale().abs()
					if size.length() >= 1.0 and size[size.min_axis_index()] >= 0.08:
						_triangles(expected, pose * shape)
						pieces += 1
		_check(actual == expected, "intact walls and roofs at %s (%d vs %d)" % [host.name, actual.size(), expected.size()])
	print("VALLEY pieces=", pieces, " triangles=", faces, " bodies=", bodies)
	_check(pieces > 0 and bodies > 0 and faces > 0, "structural collision")


func _triangles(counts: Dictionary, faces: PackedVector3Array) -> void:
	for i in range(0, faces.size(), 3):
		var face := faces.slice(i, i + 3)
		counts[face] = counts.get(face, 0) + 1


## The top and the underside must follow the same pitched plank, including
## the gangways. A single double-sided plane lets swimmers enter the wood.
func _deck_contacts(region: Node3D) -> void:
	var space := root.world_3d.direct_space_state
	var sections := 0
	for body in get_nodes_in_group("grip_ramps"):
		if not region.is_ancestor_of(body):
			continue
		var shape := body.get_child(0) as CollisionShape3D
		var block := shape.shape as BoxShape3D
		if not block or not is_equal_approx(block.size.y, 0.18):
			_check(false, "missing deck faces on %s" % body.get_path())
			continue
		var normal := shape.global_basis.y
		for side: int in [-1, 1]:
			var face := shape.global_position + normal * side * 0.09
			var step := normal * side * 0.04
			var probe := PhysicsRayQueryParameters3D.create(face + step, face - step, PhysicsLayers.WORLD)
			var hit := space.intersect_ray(probe)
			# At the quay the first plank is bedded into the bank, and a
			# loading crane rests on the last one. Isolate the deck itself.
			var ignored: Array[RID] = []
			while not hit.is_empty() and hit.collider != body and not ignored.has(hit.rid):
				ignored.append(hit.rid)
				probe.exclude = ignored
				hit = space.intersect_ray(probe)
			_check(not hit.is_empty() and hit.collider == body and face.distance_to(hit.position) < 0.001,
					"deck %s contact at %s" % [side, face])
		sections += 1
	print("VALLEY deck_sections=", sections)
	_check(sections > 50, "bridge, quay and spring planking")


func _ground() -> void:
	var ground := preload("res://scripts/pcg/valley_ground.gd").new()
	for indices: PackedInt32Array in ground._lods.values():
		var used := {}
		var area := 0
		for i in range(0, indices.size(), 3):
			var points: Array[Vector2i] = []
			for j in 3:
				var k := indices[i + j]
				used[k] = true
				points.append(Vector2i(k % ground.ROW, k / ground.ROW))
			var u := points[1] - points[0]
			var v := points[2] - points[0]
			_check(u.x * v.y > u.y * v.x, "terrain winding")
			area += u.x * v.y - u.y * v.x
		_check(area == 2 * ground.STEPS * ground.STEPS and indices.size() < ground._indices.size(), "terrain coverage")
		for i in ground.ROW:
			_check(used.has(i) and used.has(ground.STEPS * ground.ROW + i)
					and used.has(i * ground.ROW) and used.has(i * ground.ROW + ground.STEPS), "terrain seam")
	var space := root.world_3d.direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 2485
	var tested := 0
	var worst := 0.0
	var holes := 0
	for i in 5000:
		var p := Vector2(rng.randf_range(-447, -81), rng.randf_range(35, 415))
		if i % 4 == 0:
			p.x = snappedf(p.x, 32)
		elif i % 4 == 1:
			p.y = snappedf(p.y, 32)
		var h := _world.field.height(p)
		if h <= _world.field.water_level + Plan.Field.DEEP + 0.01:
			continue
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				Vector3(p.x, 52, p.y), Vector3(p.x, _world.field.water_level + Plan.Field.DEEP - 1, p.y), PhysicsLayers.WORLD))
		if hit.is_empty():
			holes += 1
			continue
		if hit.collider.name == "Terrain":
			tested += 1
			worst = maxf(worst, absf(h - hit.position.y))
	print("VALLEY rays=", tested, " height_error_m=", worst, " holes=", holes)
	_check(tested > 2700 and worst < 0.001 and holes == 0, "physical ground follows both triangles and all seams")


func _clearance() -> void:
	var space := root.world_3d.direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = 0.41
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape = ball
	probe.collision_mask = PhysicsLayers.WORLD
	var obstacles := {}
	var samples := 0
	for path in _world.routes.roads:
		for i in range(1, path.size()):
			if path[i].distance_to(path[i - 1]) > Plan.Routes.LENGTH:
				continue
			for j in 4:
				var p := path[i - 1].lerp(path[i], j * 0.25)
				var y := _world.field.height(p)
				probe.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, y + 0.58, p.y))
				for hit in space.intersect_shape(probe):
					if hit.collider.name != "Terrain":
						obstacles[hit.collider.get_path()] = p
				samples += 1
	print("VALLEY road_samples=", samples, " obstacles=", obstacles.size())
	_check(samples > 1000 and obstacles.is_empty(), "road obstructions %s" % str(obstacles))


func _cross(a: Vector3, b: Vector3, label: String, swim := false, pickup: RigidBody3D = null) -> void:
	# Exercise the real body, movement basis and camera. Bypass only the
	# inventory tutorial so the dive can run in a fresh test scene.
	_state.water_learned = true
	var start := a + Vector3.UP * (0.14 if swim else 0.82)
	_state.spawn("water" if swim else "primitive", start)
	_island.camera.arrive(start, b)
	var direction := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	if swim:
		Input.action_press("crawl")
	for tick in 30:
		await physics_frame
	Input.action_press("move_forward")
	var pos := start
	var stalled := 0
	var prev := 0.0
	var lowest := INF
	for i in ceili(a.distance_to(b) * 57) + 120:
		await physics_frame
		pos = _state.body.body_center()
		lowest = minf(lowest, pos.y)
		if pickup and (pos - a).dot(direction) >= 1.2:
			# Release dive inside the passage and rise toward the roof.
			Input.action_release("crawl")
			if _island.course.resources._nearby([]) == pickup:
				Input.action_press("cargo_collect")
			else:
				Input.action_release("cargo_collect")
		if i % 100 == 0:
			var progress := (pos - a).dot(direction)
			stalled = stalled + 1 if progress - prev < 0.1 else 0
			prev = progress
		if (pos - b).dot(direction) > 0.17 or pos.y < -4.0 or stalled >= 3:
			break
	Input.action_release("move_forward")
	Input.action_release("crawl")
	if pickup:
		Input.action_release("cargo_collect")
	print("TRAVEL ", label, " end=", pos, " lowest=", lowest)
	_check((pos - b).dot(direction) > 0.0 and pos.distance_to(b) < 2.0, "reach " + label)
	_check((lowest < -1.0 and _state.form_id == "water") if swim else lowest > 0.0, "stay on route " + label)
	for tick in 6:
		await physics_frame
