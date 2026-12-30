extends "res://scripts/gen/phase_one.gd"

const Overhead := preload("res://scripts/ui/overhead_text.gd")

## The west terrace shares the island's water, weather, camera and collision world.
const Preset := preload("res://scripts/gen/preset.gd")
const Outpost := preload("res://scripts/gen/island_outpost.gd")
const Colony := preload("res://scripts/slime_forms/colony.gd")

var origin: Vector3
var anchor_crawl := false
var active := false
var colony: Node3D
var tree_impacts: Node
var catalog: Dictionary
var settlement_cover: Array[AABB] = []
var _survival_settings: Dictionary
var _drop_height: float
var _water: Dictionary
var _crossing := false
var _entry_sign: Overhead
var _mobility_signs: Array[Overhead] = []


func configure(settings: Dictionary, water: Dictionary,
		gel_shader: Shader = preload("res://assets/shaders/slime_jelly_body.gdshader")) -> void:
	origin = _vector(settings.den_origin)
	_drop_height = settings.drop_height_m
	_water = water.duplicate()
	_water["slime_shader"] = gel_shader.resource_path
	_water.merge({"width": 64.0, "entry_z": 32.0, "ramp_end_z": -32.0})


func _ready() -> void:
	config = preload(CourseData).to_row()
	_den = preload(DenData).to_row()
	phase_two = true
	with_view = false
	set_physics_process(false)
	_build_slot(config.slot, origin)
	var barrier: Dictionary = config.route.wall
	var lane := origin + Vector3(-3.3, 0.0, -2.5 - float(barrier.center[2]))
	wall = add_box("BrittleWall", lane + _vector(barrier.center), _vector(barrier.size),
			Color(config.route.colors.brittle))
	for drop: Array in barrier.drops:
		var at := lane + _vector(drop)
		drop.assign([at.x, at.y, at.z])
	_sign("Stone  /  Ram", Vector3.UP * 1.22, wall)
	_sign("Water  /  {key.crawl}", origin + Vector3(0, 2.22, 0), self)
	_entry_sign = _sign("{key.go_to_den}  /  Start forms and kiln", origin + _vector(_den.spawn) + Vector3.UP, self)
	_build_mobility_lane()


# Keep the course colliders exact while matching the island's dry stone walls.
func add_box(label: String, center: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var body := super(label, center, size, color)
	var visual := body.get_node("Surface") as MeshInstance3D
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(center)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := Vector3i(ceili(size.x / 0.72), ceili(size.y / 0.4), ceili(size.z / 0.72))
	var block := size / Vector3(count)
	for x in count.x:
		for y in count.y:
			for z in count.z:
				var at := (Vector3(x, y, z) + Vector3.ONE * 0.5) * block - size * 0.5
				preload("res://scripts/environment/islet_assets.gd").add_wall_stone(
						surface, at, 0.0, block, rng)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	if label != "BrittleWall":
		material.albedo_color = Color(0.62, 0.64, 0.66)
	visual.mesh = surface.commit()
	visual.material_override = material
	return body


# Reuse the detached fixtures so dimensions, friction and clearances track the
# physics presets. Only the selected bodies enter the island's physics world.
func _build_mobility_lane() -> void:
	var playground := Preset.build("crawl_playground")
	var fixtures := playground.get_node("Course")
	var turn := Basis(Vector3.UP, PI * 0.5)
	var tunnel := origin + Vector3(-6.25, 0, -1.5)
	for part in ["TunnelNorth", "TunnelSouth", "TunnelRoof"]:
		var body := fixtures.get_node(part) as StaticBody3D
		if part == "TunnelRoof":
			body.collision_layer = PhysicsLayers.WORLD
		_take_fixture(body)
		body.transform = Transform3D(turn, tunnel) * Transform3D(
				body.basis, body.position - Vector3(32, 0, 0))
	_sign("{key.crawl}  /  Tunnel", tunnel + Vector3.UP, self)
	var ramp := fixtures.get_node("UphillRamp") as StaticBody3D
	_take_fixture(ramp)
	ramp.transform = Transform3D(turn, origin + Vector3(-9.8, 0, 4.7)) * Transform3D(
			ramp.basis, ramp.position - Vector3(62, 0, -6))
	_sign("Ramp", origin + Vector3(-9.8, 1.4, -2.2), self)
	var step := fixtures.get_node("Step") as StaticBody3D
	_take_fixture(step)
	step.position = origin + Vector3(-9.8, step.position.y, -4.2)
	step.rotate_y(PI * 0.5)
	playground.free()

	var room := Preset.build("test_room")
	var box := room.get_node("Box") as RigidBody3D
	_take_fixture(box)
	box.position = origin + Vector3(-6.25, box.position.y, 3.0)
	var timber := StandardMaterial3D.new()
	timber.albedo_color = Color(config.route.colors.brittle)
	box.get_node("BoxMesh").material_override = timber
	_sign("Push", Vector3.UP * 0.75, box)
	room.free()


func _take_fixture(body: PhysicsBody3D) -> void:
	body.owner = null
	for child in body.get_children():
		child.owner = null
	body.reparent(self, false)


func toggle_crawl() -> void:
	anchor_crawl = not anchor_crawl
	if player_state.form_id == "water":
		var slime := player.get_node("Slime") as SoftBody3D
		slime.release_crawl_anchors()
		slime.anchor_crawl_enabled = anchor_crawl


func _sign(title: String, at: Vector3, host: Node3D) -> Overhead:
	var label := Overhead.new()
	label.text = title
	label.position = at
	label.pixel_size = 0.004
	label.visibility_range_end = 15.0
	host.add_child(label)
	_mobility_signs.append(label)
	return label


func prepare_survival(cache: Variant = null) -> bool:
	# The catalog is recursively frozen by the loader. Keep its pickup LODs
	# alive across eager builds, but derive settings and placements per course.
	const Catalog := preload("res://scripts/slime_forms/survival_catalog.gd")
	var tables := Catalog.read_tables()
	var shared := ""
	if cache != null:
		shared = JSON.stringify(preload(Catalog.SHARED).to_row())
		cache.hit = cache.get("tables") == tables and cache.get("shared") == shared
	if cache != null and cache.hit:
		catalog = cache.catalog
	else:
		var loader := Catalog.new()
		if not loader.build(tables):
			push_error(loader.error)
			return false
		catalog = loader.data
		if cache != null:
			cache.shared = shared
			cache.tables = tables.duplicate(true)
			cache.catalog = catalog
	_survival_settings = tables.settings
	_survival_settings.oil_reaction = catalog.oil_reaction
	var habitats: Dictionary = catalog.habitats
	if not habitats.has("chia") or not habitats.has("near") or not habitats.has("patches"):
		push_error("Survival needs renewable chia and sunberries on both sides of the slot.")
		return false
	var slot_end := -float(config.slot.length)
	if habitats.chia.renewal != "individual" or not catalog.harvests[habitats.chia.harvest_id].outputs.has("chia_seed") or (
			not habitats.chia.anchors.any(func(p): return p[2] >= 0 and p[0] > config.slot.approach_width)
			or not habitats.near.anchors.any(func(p): return p[2] > 0)
			or not habitats.patches.anchors.any(func(p): return p[2] < slot_end and p[0] > 0)):
		push_error("Missing dry chia or two-sided sunberry access.")
		return false
	var site := _campfire_site()
	if not site.is_finite():
		push_error("No clear campfire approach on the home terrace.")
		return false
	_survival_settings.campfire_site = site
	_survival_settings.campfire_palette = _den.kiln
	return true


# Use the flat southern apron, opposite the slot, tunnel and gathering lanes.
# Leave the den side free for interaction and the east side free for dinner.
func _campfire_site() -> Vector3:
	var den := origin + _vector(_den.spawn) * Vector3(1, 0, 1)
	var occupied := [den, den + _vector(_survival_settings.bowl_offset),
			den + _vector(_survival_settings.foraging.leaf_offset), den + Vector3(-2.7, 0, 1.24),
			origin + _vector(_den.kiln.origin)]
	for habitat: Dictionary in catalog.habitats.values():
		for anchor: Array in habitat.anchors:
			occupied.append(origin + _vector(anchor))
	for side: float in [0.0, -0.35, 0.35]:
		var site := den + Vector3(side, 0, 2.15)
		var end := site + Vector3.RIGHT * 2.45
		if site.z - origin.z < 5.9 or site.z - origin.z > 6.5 or end.x - origin.x > 3.0:
			continue
		var clear := true
		for point: Vector3 in occupied:
			var closest := Geometry3D.get_closest_point_to_segment(point, site, end)
			if closest.distance_to(point) < 1.1:
				clear = false
				break
		if clear:
			return site
	return Vector3.INF


func survival_layout() -> Dictionary:
	var ramp := get_node("UphillRamp/Surface") as MeshInstance3D
	var bounds := ramp.global_transform * ramp.get_aabb()
	var fire: Vector3 = _survival_settings.campfire_site
	return {"habitats": catalog.habitats,
			"campfire": Rect2(fire.x - 0.85, fire.z - 0.95, 4.05, 1.8),
			"ramp": Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z),
			"plan": get_parent().pcg_plan}


func start(follow: Camera3D, survival := false, spawn := Vector3.INF) -> void:
	active = true
	camera = follow
	camera.water_ramp_m = 0.0
	camera.set_physics_process(true)
	var route := {"lake": _water, "resources": []}
	if survival:
		config.forms = ["primitive"] + config.forms + ["fire"]
		route.player_body_volume_scale = _survival_settings.player_body_volume_scale
		route.soft_stiffness_change_per_volume = _survival_settings.soft_stiffness_change_per_volume
		route.volume_motion = preload("res://data/SlimeMotion.tres").volume_defaults()
		route.player_start_volume = _survival_settings.player_start_volume
		if get_parent().build_cache:
			route.form_cache = get_parent().build_cache.actors.get_or_add("forms", {})
		for sign in _mobility_signs:
			sign.queue_free()
		_mobility_signs.clear()
		route["items"] = catalog.items
		route["physics_menu"] = Preset.build("slime_physics_menu")
		for point: Array in catalog.habitats.patches.anchors:
			var start_at := origin + _vector(point) + Vector3(-0.6, 0.06, -0.85)
			route.resources.append({"kind": "stone", "origin": [start_at.x, start_at.y, start_at.z],
				"columns": 4, "rows": 1, "spacing": 0.4})
	else:
		_entry_sign.queue_free()
		route.resources = [
			{"kind": "water", "origin": [origin.x - 2.1, origin.y + 0.17, origin.z + 4],
				"columns": 3, "rows": 2, "spacing": 0.35},
			{"kind": "stone", "origin": [origin.x - 4.1, origin.y + 0.22, origin.z - 4.5],
				"columns": 4, "rows": 2, "spacing": 0.4},
		]
	_start_course(route, spawn if spawn.is_finite() else origin + _vector(_den.spawn), origin)
	var tick := Time.get_ticks_usec()
	if survival:
		resources.terrain = get_parent()
		resources.hydrate = catalog.recipes.hydrate
		player_state.enable_evolution(catalog.water_evolution, resources)
		colony = Colony.new()
		colony.name = "Colony"
		add_child(colony)
		var plants := get_parent().get_node("SurvivalLandscape")
		plants.ground = get_parent().get_node("SandPoint").material_override
		colony.heat_pass.vegetation = plants
		colony.setup(player_state, resources, origin, _vector(_den.spawn), catalog, _survival_settings)
		tick = LoadTimes.mark("player.colony", tick)
		var scheduler := get_parent().get_node_or_null("WorldLoad")
		if scheduler:
			await scheduler.phase(&"player")
		_spawn_pilgrim(scheduler)
		if scheduler:
			await scheduler.phase()
		tick = Time.get_ticks_usec()
		var combat := preload("res://scripts/slime_forms/water_combat.gd").new()
		combat.name = "WaterCombat"
		add_child(combat)
		combat.water_contact.connect(plants.wet)
		combat.whip_started.connect(_audio.impacts.begin_whip)
		combat.setup(player_state, colony, camera, Vector3(wall.global_position.x, origin.y, origin.z))
		resources.feedback.hit.connect(camera.shake.on_hit)
		tree_impacts = preload("res://scripts/slime_forms/tree_impacts.gd").new()
		tree_impacts.struck.connect(_audio.tree_hit)
		add_child(tree_impacts)
		tick = LoadTimes.mark("player.combat", tick)
		var plan = get_parent().pcg_plan
		for site in plan.buildings:
			if site.get("kind") != "kingdom":
				_start_outpost(site)
		tick = LoadTimes.mark("player.outposts", tick)
		var companion := preload("res://scripts/slime_forms/space_slime.gd").new()
		companion.name = "SpaceSlime"
		add_child(companion)
		var water_mesh := get_parent().get_node_or_null("Water") as MeshInstance3D
		companion.setup(player_state, _water.level, water_mesh.material_override if water_mesh else null)
		resources.enable_space_bag()
		tick = LoadTimes.mark("player.companion", tick)
	_add_inventory(colony.hud if survival else get_node_or_null("../PlaygroundTools"))
	LoadTimes.mark("player.inventory", tick)
	if survival:
		get_node("InventoryHUD").bind_summary(colony.bag_summary)
	set_physics_process(true)


func enable_journal(folder: String, scheduler: CanvasLayer = null) -> CanvasLayer:
	var journal := preload("res://scripts/slime_forms/survival_journal.gd").new()
	journal.name = "SurvivalJournal"
	add_child(journal)
	journal.setup(folder, scheduler)
	return journal


func kiln_settings() -> Dictionary:
	return _den.kiln


func _start_outpost(site: Dictionary) -> void:
	var village := Outpost.new()
	village.name = "Outpost"
	add_child(village, true)
	village.setup(player_state, colony.settings.outpost, resources, site)
	village.bind_weather(get_parent()._material_library)
	settlement_cover.append_array(village.weather_cover)
	if not has_node("Resonance"):
		var progress := preload("res://scripts/slime_forms/resonance.gd").new()
		progress.name = "Resonance"
		add_child(progress)
		progress.setup(colony, village, origin)


func _spawn_pilgrim(scheduler: Node = null) -> void:
	# Keep the approach to the kiln and its output on the den side clear.
	const Pilgrim := preload("res://scripts/gen/pilgrim_load.gd")
	var pilgrim: Node3D
	if not get_parent().pilgrim_armor:
		pilgrim = Pilgrim.Resident.new()
	elif scheduler:
		pilgrim = Pilgrim.Anchor.new()
		pilgrim.presentation = scheduler.register_visual(pilgrim, Pilgrim.new())
	else:
		if get_parent().build_cache:
			var cache: Dictionary = get_parent().build_cache.actors
			var loader := Pilgrim.new()
			if not cache.has("pilgrim"):
				var data := loader.decode()
				if data.has("fit"):
					cache.pilgrim = data
				pilgrim = loader.build(data)
			else:
				pilgrim = loader.build(cache.pilgrim)
		else:
			pilgrim = load("res://scripts/hero1/hero1.gd").new()
		pilgrim.simulate_cape = true
	pilgrim.name = "Hero1"
	var outward := (Vector3.RIGHT + Vector3.BACK).normalized()
	pilgrim.position = $Kiln.position + outward * float(_den.kiln.reach_m)
	pilgrim.position.y = get_parent().height_at(pilgrim.position.x, pilgrim.position.z)
	pilgrim.rotation.y = -PI / 4.0
	pilgrim.scale = Vector3.ONE * 1.30 # 1.16 m source rig to island resident height.
	add_child(pilgrim)
	# The western strip alongside the campfire is outside the den and kiln lanes.
	var lodging := preload("res://scripts/pcg/valley_kit.gd").new()
	lodging.playable = true
	var site: Vector3 = _survival_settings.campfire_site + Vector3.LEFT * 4.0 + Vector3.BACK * 0.9
	site.y = get_parent().height_at(site.x, site.z) + 0.06
	lodging.frame = Transform3D(Basis(Vector3.UP, PI), site)
	var berth := lodging.sleeping_room(false)
	lodging.pool = lodging.buildings.library()
	lodging.samples.append(lodging.pool.place("bed", 0, berth.origin, berth.basis))
	var house := Node3D.new()
	house.name = "PilgrimHouse"
	add_child(house)
	lodging.resident_pad = Rect2(Vector2(site.x, site.z), Vector2.ZERO).expand(
			Vector2(pilgrim.position.x, pilgrim.position.z)).grow(3.0)
	lodging.resident_base = pilgrim.position.y
	lodging.finish(house, get_parent()._material_library)
	set_meta(&"resident_floor", house.get_meta(&"resident_floor"))
	house.remove_meta(&"resident_floor")
	settlement_cover.append_array(lodging.weather_cover)
	set_meta(&"indoor_bunks", {berth: 0.0})
	set_meta(&"resident_beds", [berth])
	var pilgrim_job := preload("res://scripts/gen/kingdom_motion.gd").Worker.new()
	pilgrim_job.role = &"PILGRIM"
	pilgrim_job.frame = pilgrim.transform
	pilgrim_job.character = pilgrim
	if pilgrim is Pilgrim.Resident:
		pilgrim.dress(pilgrim_job, get_parent()._material_library)
	preload("res://scripts/ai/settlement_life.gd").install(self, resources, [pilgrim_job])


func drop_trial() -> void:
	player_state.spawn(player_state.form_id, player_state.checkpoint + Vector3.UP * _drop_height)


func _on_form_changed(id: String, body: Node3D) -> void:
	super(id, body)
	if id == "fire":
		var flames := body.get_node("Flames")
		flames.ground = get_parent().get_node_or_null("SandPoint")
		var ocean := get_parent().get_node_or_null("Water") as MeshInstance3D
		var sea := ocean.get_node_or_null("Sea") if ocean else null
		if sea and "contacts" in sea:
			flames.ocean = ocean.material_override
			flames.contacts = sea.contacts
			flames.contacts.track_player(body.get_node("Slime"), _water.level)
	var field := get_parent().get_node_or_null("Ripples")
	if id in ["water", "primitive"]:
		var slime := body.get_node("Slime") as SoftBody3D
		slime.anchor_crawl_enabled = id == "water" and anchor_crawl
		if field != null:
			field.track_player(slime, _water.level)


func _on_extension(center: Vector3) -> bool:
	var plan: RefCounted = get_parent().pcg_plan
	if not plan or not plan.valley or not plan.valley.mainland:
		return false
	var land: RefCounted = plan.valley.mainland.hinterland
	return land != null and land.BOUNDS.has_point(Vector2(center.x, center.z))


func _physics_process(_delta: float) -> void:
	var center: Vector3 = player.body_center()
	if colony != null:
		if colony.kingdom_bounds.has_point(Vector2(center.x, center.z)):
			resources.visited["kingdom"] = true
			if center.y < -1.0:
				resources.visited["depths"] = true
	var limit := 1024.0 if get_parent().has_node("OceanRegions") or get_parent().pcg_plan else 30.0
	if center.y < -5.0 or ((absf(center.x) > limit or absf(center.z) > limit) and not _on_extension(center)):
		resources.respawn(true)
		return
	var local := center - origin
	var water := player_state.form_id == "water"
	if water and absf(local.x) < float(config.slot.width) * 0.5 and local.y < 1.0:
		if absf(local.z + float(config.slot.length) * 0.5) < 0.3:
			_crossing = true
		if _crossing and local.z < -float(config.slot.length):
			_exited_slot = true
	else:
		_crossing = false
	var depth := float(_water.level) - center.y
	if depth > 0.05 and depth <= float(config.route.lake.surface_objective_depth_m) and water:
		_visited_lake_surface = true
	if not water and depth > 0.5 and player.body_is_grounded():
		_visited_lake_bottom = true


func progress() -> String:
	var goals := PackedStringArray()
	if not _break_requested:
		goals.append(tr("Ram wall"))
	if not _exited_slot:
		goals.append(tr("Squeeze"))
	if not _visited_lake_surface:
		goals.append(tr("Float"))
	if not _visited_lake_bottom:
		goals.append(tr("Sink as stone"))
	var items: Dictionary = resources.inventory_summary().counts
	var task := "Through the gap to clay  /  {key.cargo_collect} Collect"
	var kiln := get_node("Kiln")
	if kiln._remaining > 0.0:
		task = "Firing clay"
	elif is_instance_valid(kiln._finished):
		task = "{key.cargo_collect}  Collect the fired shell"
	elif items.has("clay"):
		task = "Return to the kiln  /  {key.cargo_collect} Fire clay"
	elif items.has("fired_shell"):
		task = "Fired shell collected"
	var form := tr(player_state.profiles[player_state.form_id].display_name)
	if anchor_crawl and player_state.form_id == "water":
		form += tr(" (crawl)")
	return "%s   |   %s\n%s" % [form, tr(task),
			tr("Form trials complete") if goals.is_empty() else tr("Trials   ") + "   /   ".join(goals)]
