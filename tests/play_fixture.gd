extends RefCounted

## One cache per headless gameplay batch, only for the default play entry.
## Keep the packed scene and sampled data alive, never the instantiated nodes.
const PLAY := preload("res://scenes/play_test.tscn")
const Region := preload("res://scripts/pcg/valley_region.gd")
const Island := preload("res://scripts/gen/islet.gd")
const Capital := preload("res://scripts/gen/capital_recipe.gd")
const Batch := preload("res://scripts/environment/mesh_batch.gd")
const Outpost := preload("res://scripts/gen/island_outpost.gd")
const Landmarks := preload("res://scripts/pcg/ember/ember_landmarks.gd")

var cache: Island.BuildCache
var villages := preload("res://tests/village_recipes.gd").new()
var inputs: Array
var terrain := {}
var vegetation := {}
var beach := {}
var hinterland := {}
var contacts := CityContacts.new()
var builds := 0
var ready_usec := 0
var ready_frame := 0
var survey := Survey.new()
var rings := preload("res://scripts/pcg/ember/capital_rings.gd").Template.new()
var _sites := {}
var _camps: Array[Outpost.Camp] = []
var _churches: Landmarks.Churches
var _capital: Capital
var _site_id := -1
var _cold_cover: Cover


# Only for a pristine, prepared default world. Copy value channels before any
# settlement can modify them. Never retain the live plan or its height callable.
class Survey:
	const Valley := preload("res://scripts/pcg/valley_plan.gd")
	const CHANNELS := [
		["results", "buildings", "exclusions", "samples"],
		["sites", "revision", "_inputs"],
		["heights", "beds", "track", "wear", "paving", "_graded"],
		["roads", "bridges", "access", "landing", "spring", "jetty", "posts",
				"reservations", "meadow_masks", "_used"],
		["accepted", "island_bay", "profile", "churches", "lots", "canopy_clearance",
				"rejected", "_view_from_lip", "_roofline"],
		["center", "_sea", "_samples"],
	]
	var key: Array
	var values: Array
	var hit := false

	func generate(plan: RefCounted, sample: Callable, level: float, shape: Array) -> bool:
		var world: Valley = plan.valley
		var inputs := [plan.draft(), plan.capital_island, level, shape, world.mainland.provider,
				world.field.natural, world.field.vegetation]
		hit = false
		if world.routes or not world.mainland.uses_hinterland() or world.field.water_level != level:
			return plan.generate(sample, level)
		if inputs != key:
			if not plan.generate(sample, level):
				return false
			key = inputs.duplicate(true)
			values = []
			var sources := _parts(plan)
			for i in CHANNELS.size():
				for name in CHANNELS[i]:
					values.append(sources[i].get(name))
			values = values.duplicate(true)
			return true
		world.routes = Valley.Routes.new()
		world.routes._land = world.field
		world.mainland.hinterland = Valley.Mainland.Hinterland.new()
		var targets := _parts(plan)
		var copy := values.duplicate(true)
		var index := 0
		for i in CHANNELS.size():
			for name in CHANNELS[i]:
				targets[i].set(name, copy[index])
				index += 1
		for lot in world.mainland.lots:
			if lot.kind == "cave":
				world.mainland.cave = lot
		world.mainland.hinterland.generate_highlands(world.field, world.terrain_seed)
		hit = true
		return true

	func _parts(plan: RefCounted) -> Array:
		var world: Valley = plan.valley
		return [plan, world, world.field, world.routes, world.mainland, world.mainland.hinterland]


class Cover extends "res://scripts/pcg/valley_cover.gd":
	var samples: Dictionary
	var preparing := true
	var reused := 0
	var batches := 0
	var _instances := {}

	# Keep the preparation library separate from the live scene library.
	func prepare_cells(plan: RefCounted, library: RefCounted) -> void:
		_library = library
		_candidates = forage(plan)
		_refresh_rocks(plan, {})
		for z in Plan.COUNT:
			for x in Plan.COUNT:
				var key := Vector2i(x, z)
				var bounds := Plan.cell_bounds(key)
				if bounds.intersects(Field.RECT):
					placements(plan.valley, key, bounds.position, _masks(plan, bounds), {})
		_library = null

	func _refresh_rocks(plan: RefCounted, dirty: Dictionary) -> void:
		if not preparing:
			super(plan, dirty)
			return
		# Clearance crosses cell boundaries. Rebuild the whole field if any
		# mask changes, including cached verge placements in neighboring cells.
		var masks := []
		for z in Plan.COUNT:
			for x in Plan.COUNT:
				var bounds := Plan.cell_bounds(Vector2i(x, z))
				if bounds.intersects(Field.RECT):
					masks.append(_masks(plan, bounds))
		if samples.get("masks") != masks:
			samples.clear()
			super(plan, dirty)
			samples.masks = masks.duplicate(true)
			samples.rocks = _rock_sources.duplicate(true)
			samples.pixels = _clearance.pixels.duplicate()
			samples.reefs = reef_tiles.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)
		else:
			_rock_sources = samples.rocks.duplicate(true)
			_clearance = Clearance.new()
			_clearance.pixels = samples.pixels.duplicate()
			reef_tiles = samples.reefs.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)

	func _build_contacts(quarter: int) -> void:
		if preparing and samples.has("contacts"):
			_contacts.assign(samples.contacts)
		else:
			super(quarter)
			if preparing:
				samples.contacts = _contacts.duplicate()

	func _instances_for(id: String, poses: Array[Transform3D], data: PackedColorArray) -> MultiMeshInstance3D:
		if not preparing:
			return super(id, poses, data)
		if not _instances.has(id):
			_instances[id] = pack_instances(poses, data)
		else:
			batches += 1
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.use_custom_data = not data.is_empty()
		instances.mesh = _recipes[id].mesh
		instances.instance_count = poses.size()
		instances.buffer = _instances[id]
		var mesh := MultiMeshInstance3D.new()
		mesh.multimesh = instances
		return mesh

	# Headless rendering cannot read back MultiMesh buffers. Pack the same
	# three transform rows and optional RGBA channel directly from the recipe.
	static func pack_instances(poses: Array[Transform3D], data: PackedColorArray) -> PackedFloat32Array:
		var packed := PackedFloat32Array()
		for i in poses.size():
			var pose := poses[i]
			var b := pose.basis
			packed.append_array(PackedFloat32Array([
					b.x.x, b.y.x, b.z.x, pose.origin.x, b.x.y, b.y.y, b.z.y, pose.origin.y,
					b.x.z, b.y.z, b.z.z, pose.origin.z]))
			if not data.is_empty():
				var c := data[i]
				packed.append_array(PackedFloat32Array([c.r, c.g, c.b, c.a]))
		return packed

	func placements(world: Plan, key: Vector2i, corner: Vector2, masks: Array[Dictionary],
			kinds: Dictionary, layers := ["canopy", "understory", "verge"], rocks_only := false) -> Dictionary:
		# Only reuse the initial complete cell pass.
		if not preparing or rocks_only or layers != ["canopy", "understory", "verge"]:
			return super(world, key, corner, masks, kinds, layers, rocks_only)
		if not samples.has(key) or samples[key].masks != masks:
			var groups := super(world, key, corner, masks, kinds, layers, rocks_only)
			samples[key] = {"masks": masks.duplicate(true), "groups": groups, "kinds": kinds.duplicate(),
					"tiles": _meadow_tiles(world, corner, masks), "instances": {}}
		else:
			reused += 1
		var cell: Dictionary = samples[key]
		_instances = cell.instances
		kinds.assign(cell.kinds)
		_prepared_meadow[key] = cell.tiles
		return cell.groups.duplicate(true)


class CityContacts:
	var shapes: Array[ConcavePolygonShape3D] = []
	var cursor := 0

	func mount(body: StaticBody3D, pose: Transform3D, chunks: Array[PackedVector3Array]) -> void:
		var owner_id := body.create_shape_owner(body)
		for chunk in chunks:
			var faces := pose * chunk
			if cursor == shapes.size():
				shapes.append(null)
			var shape := shapes[cursor]
			# Check the live resource as well as the new geometry. A previous
			# case may have edited a shape or changed the order of the chunks.
			if not shape or not shape.backface_collision or shape.get_faces() != faces:
				shape = ConcavePolygonShape3D.new()
				shape.backface_collision = true
				shape.set_faces(faces)
				shapes[cursor] = shape
			body.shape_owner_add_shape(owner_id, shape)
			cursor += 1


func _survey(plan: RefCounted, sample: Callable, level: float, shape: Array, island: Island) -> bool:
	if not survey.generate(plan, sample, level, shape):
		return false
	# RendererDummy allocates mesh RIDs without locking. Capital signs, tree
	# recipes and settlement props can all create meshes during preparation.
	island.course.child_entered_tree.connect(_prepare_outpost)
	for site in plan.buildings:
		if site.kind == "kingdom" and site.full_size:
			var generator := Capital.Commoners.new()
			if generator.furniture_pool():
				_site_id = site.region_id
				_capital = Capital.new()
				_capital.prepare(generator, cache.folder, site.seed, site.get("courtyard", false),
						island._bridge_drop(site))
			break
	if builds == 0:
		var library := Batch.MaterialLibrary.new()
		library.set_meta(&"forest_cache", cache.forest)
		if library.load_config(Batch.MaterialLibrary.CONFIG_PATH, ["beach_bark", "beach_frond"]) \
				and Batch.tree_recipes(library):
			_cold_cover = Cover.new()
			_cold_cover.samples = {}
			_cold_cover._recipes = Cover.Flora.recipes()
			_cold_cover.prepare_cells(plan, library)
	elif survey.hit:
		var pool := Capital.Commoners.new().furniture_pool()
		if pool:
			_prepare_sites(plan.valley, pool, plan.buildings)
	return true


func _prepare_sites(world: RefCounted, pool: RefCounted, buildings: Array) -> void:
	# Match the course's spawn order.
	for site in buildings:
		if site.kind != "kingdom":
			_camps.append(Outpost.Camp.new(site.kind == "city", site.get("seed", 0), pool))
	if world.mainland and world.mainland.provider == Landmarks:
		_churches = Landmarks.Churches.new(world.mainland.profile, world.mainland.churches, pool)
	for site in world.sites:
		if site.kind in ["mill", "timber", "pottery"]:
			_sites[site.id] = villages.build(site, pool)
		else:
			var landmark := Region.Landmark.new()
			landmark.buildings.pool = pool
			landmark.landmark(site, world.field, true)
			_sites[site.id] = landmark


func _take_capital(site: Dictionary) -> Capital:
	if site.region_id != _site_id:
		return null
	var result := _capital
	_capital = null
	return result


func finish_scene(end: int) -> void:
	if ready_usec:
		print("PLAY_TIME ticks=", Engine.get_physics_frames() - ready_frame,
				" active_us=", end - ready_usec, " free_us=", Time.get_ticks_usec() - end)
		ready_usec = 0


func record_setup(start: int, reused: int) -> void:
	builds += 1
	print("PLAY_SETUP ", builds, " ms=", Time.get_ticks_msec() - start, " reused_cells=", reused)
	ready_usec = Time.get_ticks_usec()
	ready_frame = Engine.get_physics_frames()


func instantiate(tree: SceneTree, full_detail := false, plan: RefCounted = null) -> Node:
	# A save/restore or a second hunt may replace the world within a single case.
	finish_scene(Time.get_ticks_usec())
	var entry := PLAY.instantiate()
	var island: Island = entry.get_node("Islet")
	var previous_hits := villages.hits
	var previous_houses := villages.houses
	var start := Time.get_ticks_msec()
	# Collision node and live LOD checks require the normal play entry.
	if plan:
		island.pcg_plan = plan
		island.playable = true
	if full_detail or plan:
		tree.root.add_child(entry)
		record_setup(start, 0)
		return entry
	if tree.has_meta(&"play_cache_folder"):
		if not cache:
			cache = Island.BuildCache.new(tree.get_meta(&"play_cache_folder"))
		cache.survey = _survey.bind(island)
		cache.take_capital = _take_capital
		island.build_cache = cache
		island.set_meta(&"resident_cache_folder", cache.folder)
		island._material_library.set_meta(&"island_prop_cache", beach)
		island._material_library.set_meta(&"hinterland_cache", hinterland)
		island._material_library.set_meta(&"ring_cache", rings)
		island._material_library.set_meta(&"compact_contacts", true)
		contacts.cursor = 0
		island._material_library.set_meta(&"city_contacts", contacts.mount)
	island.child_entered_tree.connect(_prepare)
	tree.root.add_child(entry)
	island.child_entered_tree.disconnect(_prepare)
	if island.course and island.course.child_entered_tree.is_connected(_prepare_outpost):
		island.course.child_entered_tree.disconnect(_prepare_outpost)
	_sites = {}
	_camps.clear()
	_churches = null
	_capital = null
	var cold_cells := _cold_cover != null
	_cold_cover = null
	# Later edits or respawns must not read or replace the next scene's template.
	island.build_cache = null
	if cache:
		cache.survey = Callable()
		cache.take_capital = Callable()
		island.remove_meta(&"resident_cache_folder")
		island._material_library.remove_meta(&"island_prop_cache")
		island._material_library.remove_meta(&"hinterland_cache")
		island._material_library.remove_meta(&"ring_cache")
		island._material_library.remove_meta(&"compact_contacts")
		island._material_library.remove_meta(&"city_contacts")
		contacts.shapes.resize(contacts.cursor)
	var region: Region = island.valley_region
	var reused := 0
	if region and region.cover is Cover:
		reused = 0 if cold_cells else region.cover.reused
		region.cover.preparing = false
		region.cover._instances = {}
		region.cover.samples = {}
	if DisplayServer.get_name() == "headless":
		# This mode sleeps the chain and particles and disables the debug sword
		# preview. The dedicated sunset test uses its own full-detail scene.
		if island.pilgrim_armor:
			island.course.get_node("Hero1").set_model_detail(false)
		# These idle callbacks only swap meshes based on projected size.
		# Leave plant transforms, crop growth and animal poses running.
		island.get_node("PropLod").set_process(false)
		island.course.colony.garden._view.set_process(false)
	record_setup(start, reused)
	if cache:
		var city: Node = island.course.colony.kingdom
		entry.tree_exiting.connect(_report_housing.bind(entry), CONNECT_ONE_SHOT)
		print("PLAY_CACHE relief=", island.pcg_plan.valley.field.cache_hit, " bed=", cache.bed_hit,
				" island=", island.island_collision_hit, " city=", city.recipe_hit,
				" planting=", city.planting_hit, " solids=", city.static_cache.collision_hit,
				" batches=", city.static_cache.batch_hit, " villages=", villages.hits - previous_hits,
				" houses=", villages.houses - previous_houses, " instances=", region.cover.batches,
				" rings=", rings.hit, " survey=", survey.hit, " forest=", builds > 1 and cache.forest.get("hit", false),
				" actors=", cache.actors.get("hit", false), " beach=", beach.get("hit", false),
				" hinterland=", hinterland.get("hit", false))
	return entry


func _report_housing(entry: Node) -> void:
	var hits := 0
	for site in entry.find_children("DailyLife", "", true, false):
		if site.housing_ready and site._housing.navigation.hit:
			hits += 1
	print("PLAY_CACHE housing=", hits)


func _prepare_outpost(node: Node) -> void:
	if node is Outpost:
		node.mount_contacts = contacts.mount
		if _camps:
			node.prepared_camp = _camps.pop_front()


func _prepare(node: Node) -> void:
	if node is Landmarks:
		node.prepared = _churches
		_churches = null
	if not node is Region:
		return
	var plan: RefCounted = node.get_parent().pcg_plan
	var world: RefCounted = plan.valley
	if _sites:
		node.prepared_sites = _sites
		_sites = {}
	elif cache:
		for site in world.sites:
			if site.kind in ["mill", "timber", "pottery"]:
				node.prepared_sites[site.id] = villages.build(site)
	var field: RefCounted = world.field
	# Compare actual generated channels, including grades and road edits.
	var key := [plan.world_seed, world.settings(), field.water_level, field.heights, field.beds,
			field.track, field.paving, field.wear, field.vegetation, world.routes.reservations,
			world.routes.bridges, world.mainland.canopy_clearance if world.mainland else []]
	for site in world.sites:
		key.append([site.kind, site.at, site.bounds, site.get("pier")])
	if inputs != key:
		inputs = key.duplicate(true)
		node._ground.prepare(field)
		terrain = node._ground._prepared.duplicate()
		vegetation = {}
	else:
		node._ground._prepared = terrain.duplicate()
	if _cold_cover:
		vegetation = _cold_cover.samples
		node.cover = _cold_cover
		return
	var cover := Cover.new()
	cover.samples = vegetation
	node.cover = cover
