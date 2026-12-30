extends Node3D
const LoadTimes := preload("res://scripts/gen/load_times.gd")

const Plan := preload("res://scripts/pcg/valley_plan.gd")
const Ground := preload("res://scripts/pcg/valley_ground.gd")
const Crossing := preload("res://scripts/pcg/valley_crossing.gd")
const Waypost := preload("res://scripts/pcg/valley_waypost.gd")
const Kit := preload("res://scripts/pcg/valley_kit.gd")
const Village := preload("res://scripts/pcg/valley_village.gd")
const Mill := preload("res://scripts/pcg/valley_mill.gd")
const ValleyKey := preload("res://scripts/pcg/valley_key.gd")
const Craft := preload("res://scripts/pcg/valley_craft.gd")
const Landmark := preload("res://scripts/pcg/valley_landmark.gd")
const Cover := preload("res://scripts/pcg/valley_cover.gd")
const Biomes := preload("res://scripts/pcg/valley_biomes.gd")
const Wildlife := preload("res://scripts/pcg/valley_wildlife.gd")
const Life := preload("res://scripts/ai/settlement_life.gd")

var world: Plan
var cells := {}
var places := {}
var weather_cover: Array[AABB] = []
var water_piles := PackedVector2Array()
var _route_piles := PackedVector2Array()
var passages := {}
var cover := Cover.new()
var wildlife: Wildlife
var biomes: Biomes
var _ground := Ground.new()
var _revision := -1
var production: RefCounted
var _motion := {}
var _lamps: Array[OmniLight3D] = []
var _bridge_cover: Array[AABB] = []
var _route_nodes: Array[Node3D] = []
var _dusk := -1.0
var _play_view: Viewport
var _previous_occlusion := false
## Optional one-shot recipes for eager construction, consumed just like worker results.
var prepared_sites := {}


func _apply_grass_quality(quality: int) -> void:
	cover.set_grass_quality(quality)


func _enter_tree() -> void:
	if production:
		production.attach_orders()


func _exit_tree() -> void:
	if production:
		production.release_orders()
	_sync_occlusion(false)


func _sync_occlusion(playable: bool) -> void:
	if playable and not _play_view:
		_play_view = get_viewport()
		_previous_occlusion = _play_view.use_occlusion_culling
		_play_view.use_occlusion_culling = "--no-world-occlusion" not in OS.get_cmdline_user_args()
	elif not playable and _play_view:
		_play_view.use_occlusion_culling = _previous_occlusion
		_play_view = null


func sync(plan: RefCounted, playable: bool, scheduler: Node = null) -> void:
	var island := get_parent()
	var prepared := prepared_sites
	prepared_sites = {}
	var surfaces: RefCounted
	if scheduler and scheduler.valley_work:
		await scheduler.take(&"valley")
		var work: RefCounted = scheduler.valley_work
		scheduler.valley_work = null
		_ground = work.ground
		cover = work.cover
		prepared = work.sites
		surfaces = work.stone
		if LoadTimes.enabled:
			LoadTimes.totals.merge(work.times)
	_sync_occlusion(playable)
	var dirty := {}
	if world != plan.valley:
		for child in get_children():
			child.free()
		cells.clear()
		places.clear()
		passages.clear()
		_motion.clear()
		_lamps.clear()
		_route_nodes.clear()
		world = plan.valley
		set_physics_process(false)
		if production:
			production.release_orders()
		production = preload("res://scripts/activity/production.gd").new(self, island.course.resources) if playable else null
		wildlife = Wildlife.new()
		wildlife.name = "Wildlife"
		add_child(wildlife)
		_revision = -1
		for z in Plan.COUNT:
			for x in Plan.COUNT:
				var key := Vector2i(x, z)
				var at := Plan.cell_bounds(key).position
				var cell := Node3D.new()
				cell.name = "Cell_%d_%d" % [x, z]
				cell.position = Vector3(at.x, 0, at.y)
				add_child(cell)
				cells[key] = cell
	var rebuild := _revision != world.revision
	if rebuild:
		_revision = world.revision
		var start := Time.get_ticks_usec()
		dirty = await _ground.build(world.field, cells, playable,
				island._material_library.get_material("valley_ground"), scheduler)
		LoadTimes.mark("valley.ground_with_yields", start)
		if not playable and island.has_node("Water/Sea"):
			island.get_node("Water/Sea").sync_valley_bed(world.field.beds)
		for host in _route_nodes:
			_discard(host)
		_route_nodes.clear()
		_bridge_cover.clear()
		_route_piles.clear()
		for index in world.routes.bridges.size():
			var link: Dictionary = world.routes.bridges[index]
			var bridge := Crossing.new()
			bridge.span(link, island.height_at, world.stream("bridge/%d" % index).randi(), playable)
			_roadside(bridge, "Bridge_%d" % index, link.start)
		if world.routes.jetty.is_finite():
			var at := world.routes.spring
			var origin := Vector3(at.x, world.field.height(at), at.y)
			var pier := Waypost.new()
			pier.spring(origin, world.routes.jetty, world.field, playable, world.stream("spring").randi())
			_roadside(pier, "Spring", origin)
		for index in world.routes.posts.size():
			var post := world.routes.posts[index]
			var signpost := Waypost.new()
			var detail := world.stream("sign/%s" % post.at).randi()
			signpost.milepost(post, playable, detail)
			_roadside(signpost, "Waypost_%d" % index, Vector3(post.at.x, world.field.height(post.at), post.at.y))
		if world.mainland:
			var nest := preload("res://scripts/pcg/mainland/nest.gd").new()
			nest.surface_maps = surfaces
			var site := world.mainland.cave
			nest.carve(site, world.field, playable)
			_roadside(nest, "BirthCave", site.frame.origin)
			if playable:
				for item in nest.pickups:
					# Root the fruit and gel until harvest. Loose spheres roll down
					# the bank before a returning player can collect them.
					var pickup = island.course.resources.add_item(item.kind, site.frame.origin + item.at)
					pickup.freeze = true
				var landmarks: Node3D = island.opening.layer
				if is_instance_valid(landmarks) and "offerings" in landmarks:
					for point in landmarks.offerings:
						var amber = island.course.resources.add_item("mill_amber", point)
						amber.freeze = true
						amber.position.y += amber.radius
	weather_cover.assign(_bridge_cover)
	water_piles = _route_piles.duplicate()
	# Play registers these roofs on the course. F7 instead watches the
	# region's remote cover list, which is rebuilt on each preview edit.
	if not playable and world.mainland and "opening" in island:
		var layer: Node3D = island.opening.layer
		if is_instance_valid(layer) and "weather_cover" in layer:
			weather_cover.append_array(layer.weather_cover)
	var cover_start := Time.get_ticks_usec()
	await cover.sync(plan, cells, island._material_library, playable, dirty, scheduler)
	var rig := island.get_node_or_null("WeatherRig")
	if rig and rig.has_signal(&"grass_quality_changed"):
		if not rig.is_connected(&"grass_quality_changed", _apply_grass_quality):
			rig.connect(&"grass_quality_changed", _apply_grass_quality)
		_apply_grass_quality(rig.grass_quality)
	if island.has_node("Water/Sea"):
		island.get_node("Water/Sea").sync_reefs(true, cover.reef_tiles)
	LoadTimes.mark("valley.cover_with_yields", cover_start)
	wildlife.sync(island, plan, cells, cover.harvest, playable)
	if world.mainland and (rebuild or not is_instance_valid(biomes)):
		if is_instance_valid(biomes):
			biomes.free()
		biomes = Biomes.new()
		biomes.name = "Biomes"
		add_child(biomes)
		biomes.populate(plan, self, playable)
	if playable and rebuild:
		var colony = island.course.colony
		for at: Vector2 in cover.harvest:
			var source: Dictionary = colony.catalog.habitats[cover.harvest[at]]
			var point := Vector3(at.x, world.field.height(at), at.y)
			colony.garden.crops.plant_plot(source, point, true, {}, world.field.height)
		if world.mainland:
			for at: Vector2 in cover.firewood(plan, cells):
				var point := Vector3(at.x, world.field.height(at), at.y)
				var branch: RigidBody3D = island.course.resources.add_item("wood", point)
				branch.position.y += branch.radius + 0.025
				branch.freeze = true
				island.course.resources.set_branch(branch, true)
	var live := {}
	for site in world.sites:
		live[site.id] = site
	for id: int in places.keys():
		var place: Node3D = places[id]
		if live.get(id) != place.get_meta("site"):
			_discard(place)
			places.erase(id)
			passages.erase(id)
	_lamps = _lamps.filter(is_instance_valid)
	for site in world.sites:
		if not places.has(site.id):
			if scheduler:
				await scheduler.phase()
			var tick := Time.get_ticks_usec()
			var kit: Kit
			if prepared.has(site.id):
				kit = prepared[site.id]
				prepared.erase(site.id)
			elif site.kind in ["mill", "timber", "pottery"]:
				kit = Village.new()
				kit.village(site, playable)
			else:
				kit = Landmark.new()
				kit.landmark(site, world.field, playable)
			if kit is Landmark and kit.passage.size() > 0:
				passages[site.id] = Transform3D(Basis.IDENTITY, site.origin) * kit.passage
			if scheduler:
				kit.defer_static = true
			tick = LoadTimes.mark("site.recipe." + site.kind, tick)
			var half: Vector2 = Plan.HALF[site.kind]
			kit.resident_pad = Rect2(-half, half * 2.0)
			var host := _attach(kit, "%s_%d" % [site.kind.capitalize(), site.id], site.origin)
			if kit.defer_static:
				kit.schedule_static(host, island._material_library, scheduler)
			host.set_meta("site", site.duplicate())
			host.set_meta("cover", kit.weather_cover)
			host.set_meta("water_piles", kit.water_piles)
			places[site.id] = host
			tick = LoadTimes.mark("site.attach." + site.kind, tick)
			if site.kind == "mill":
				var mill := Mill.new()
				mill.name = "Threshing"
				host.add_child(mill)
				mill.setup(island._material_library, island.course.resources if playable else null)
				if production:
					mill.bind_production(production, site.id)
				if playable:
					var croft := preload("res://scripts/pcg/mill_croft.gd").new()
					croft.name = "Croft"
					croft.transform = (kit as Village).croft_frame
					host.add_child(croft)
					croft.setup(island)
					(kit as Village).house_workers(host, mill, croft)
			elif kit.work_frame != Transform3D.IDENTITY:
				var craft := Craft.new()
				craft.name = "Workshop"
				craft.transform = kit.work_frame
				host.add_child(craft)
				craft.setup(site.kind, island._material_library, island.course.resources if playable else null)
				if production and site.kind in ["pottery", "timber"]:
					craft.bind_production(production, site.id)
			if playable:
				for item in kit.pickups:
					island.course.resources.add_item(item.kind, host.to_global(item.at))
			LoadTimes.mark("site.logic." + site.kind, tick)
		var place: Node3D = places[site.id]
		water_piles.append_array(place.get_meta("water_piles"))
		for box: AABB in place.get_meta("cover"):
			weather_cover.append(place.global_transform * box)
	if playable and not has_node("InteractionKey"):
		var cue := ValleyKey.new()
		cue.name = "InteractionKey"
		cue.bag = island.course.resources
		add_child(cue)


func _roadside(kit: Kit, label: String, at: Vector3) -> void:
	_route_piles.append_array(kit.water_piles)
	var host := _attach(kit, label, at)
	_route_nodes.append(host)
	for box in kit.weather_cover:
		_bridge_cover.append(host.global_transform * box)


func _discard(host: Node3D) -> void:
	_motion.erase(host)
	host.free()


func _attach(kit: Kit, label: String, at: Vector3) -> Node3D:
	var host := Node3D.new()
	host.name = label
	host.position = at
	add_child(host)
	kit.actor_scheduler = get_parent().get_node_or_null("WorldLoad")
	kit.finish(host, get_parent()._material_library)
	if kit.playable:
		Life.install(host, get_parent().course.resources, kit.motion.workers)
	if not kit.motion.joints.is_empty():
		_motion[host] = kit.motion
	for point in kit.lanterns:
		_light(host, point, false)
	for point in kit.hearths:
		_light(host, point, true)
	return host


func _light(host: Node3D, point: Vector3, hearth: bool) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = point
	lamp.light_color = Kit.EMBER
	lamp.omni_range = 3.8 if hearth else 2.4
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 14
	lamp.distance_fade_length = 8
	lamp.light_specular = 0.42
	lamp.light_volumetric_fog_energy = 0.18
	lamp.light_energy = 1.65
	host.add_child(lamp)
	if not hearth:
		_lamps.append(lamp)
		_dusk = -1


# Active only while a distant production order is owned by the world.
func _physics_process(delta: float) -> void:
	if production:
		production.step(delta)


func _process(delta: float) -> void:
	var env := get_world_3d().environment
	var dusk: float = env.sky.get_meta("island_dusk", 0.0) if env and env.sky else 0.0
	if not is_equal_approx(_dusk, dusk):
		_dusk = dusk
		for lamp in _lamps:
			lamp.light_energy = 0.68 * dusk
			lamp.visible = dusk > 0
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	for place: Node3D in _motion:
		if camera.global_position.distance_squared_to(place.global_position) < 145 * 145:
			_motion[place].advance(delta, get_parent().weather.state.air.wind_speed)
