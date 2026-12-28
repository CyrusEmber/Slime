extends CanvasLayer
## One scheduler per survival world. No gameplay state lives in the title.
signal chosen
signal phase_started(index: int, label: StringName)

const Slot := preload("res://scripts/slime_forms/survival_slot.gd")
const Plan := preload("res://scripts/pcg/valley_plan.gd")
const ModelStream := preload("res://scripts/gen/model_stream.gd")
const LoadTimes := preload("res://scripts/gen/load_times.gd")
const Capital := preload("res://scripts/gen/capital_recipe.gd")
const Cargo := preload("res://scripts/slime_forms/cargo_view.gd")
const Batch := preload("res://scripts/environment/mesh_batch.gd")
const Cards := preload("res://scripts/render/crown_impostors.gd")
const LOADING_BATCH_USEC := 50000
const PREFETCH_SECONDS := 3.0
const BATCH_USEC := 2000
# Grass visibility is 56 m plus the batch radius. Allow one cell diagonal
# and camera clearance before deferring any presentation work.
const NEAR := 128.0
const AHEAD := NEAR + Plan.CELL

var menu: Control
var folder: String
var cache_folder: String
var index := -1
var creating := false
var landing := Vector3.INF
var selection_ms := 0
var stages := 0
var committed := 0
var first_cell := Vector2i(-1, -1)
var _terrain := Thread.new()
var _jobs := {}
var _pickups := {}
var _tree_materials: Batch.MaterialLibrary
var valley_work: RefCounted
var capital: Capital
var _capital_id := -1
var _warm_thread := Thread.new()
var _warm_material: ShaderMaterial
var warm_ms := -1
var warm_enabled := true
var warm_misses := 0
var _planned_shader: Shader
var _warm_started_ms := 0
var models := ModelStream.new()
var _queued := {}
var _actors := {}
var _setup: Array[Callable] = []
var _navigation: Array[Callable] = []
var _view_queued := false
var activity: RefCounted:
	set(value):
		activity = value
		models.activity = value
var _budget_frame := -1
var _deadline := 0
var _landmarks := {}
var deferred_landmarks := 0
var _player: Node
var _last := Vector2.INF


func open(directory: String) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 110
	set_process(false)
	set_physics_process(false)
	folder = directory
	cache_folder = folder.path_join("world_cache")
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu = preload("res://scripts/slime_forms/start_menu.gd").new()
	add_child(menu)
	menu.setup(self, folder, _summary)


## Slot.read has checked the envelope and version. This authorizes display
## only. Never use this validator for saving or restoring gameplay data.
func _summary(data: Dictionary) -> bool:
	var point = data.get("at")
	if not point is Array or point.size() != 3 or not data.get("children") is Array:
		return false
	for value in point:
		if not (value is int or value is float) or not is_finite(value) or absf(value) > 100000.0:
			return false
	for key in ["played", "saved_at"]:
		var number = data.get(key, 0)
		if not (number is float or number is int) or not is_finite(number) or number < 0 or number > 1.0e15:
			return false
	var world = data.get("world", {})
	return world is Dictionary and world.get("visited", []) is Array


func enter(slot: Slot, data: Dictionary) -> bool:
	if index >= 0:
		return false
	index = menu.slots.find(slot)
	if index < 0:
		return false
	selection_ms = Time.get_ticks_msec()
	creating = data.is_empty()
	if not creating:
		landing = Vector3(data.at[0], data.at[1], data.at[2])
	menu.busy()
	chosen.emit.call_deferred()
	return true


func warm_player(shader: Shader) -> void:
	if not warm_enabled or not shader or not RenderingServer.get_rendering_device() or _warm_thread.is_started():
		return
	_planned_shader = shader
	_warm_started_ms = Time.get_ticks_msec()
	_warm_material = ShaderMaterial.new()
	_warm_material.shader = shader
	var surface := preload("res://scripts/slime_forms/gel_skin.gd").warm_surface(_warm_material)
	if _warm_thread.start(_prepare_surface.bind(surface)) != OK:
		_warm_material = null
		_planned_shader = null


## A different preset, absent renderer or failed warmup is a normal miss.
## The caller always binds the current live shader, even while a worker runs.
func note_variant(shader: Shader) -> void:
	_collect_warmup()
	if shader != _planned_shader or warm_ms < 0:
		warm_misses += 1


static func _prepare_surface(surface: Dictionary) -> int:
	# The rendering server can build mesh pipelines off the scene thread.
	# Each driver owns its own persistent cache and invalidation rules.
	var mesh := RenderingServer.mesh_create_from_surfaces([surface])
	if not mesh.is_valid():
		return 0
	RenderingServer.free_rid(mesh)
	return Time.get_ticks_msec()


func _collect_warmup(closing := false) -> void:
	if _warm_thread.is_started() and (closing or not _warm_thread.is_alive()):
		var finished_ms: int = _warm_thread.wait_to_finish()
		if finished_ms > 0:
			warm_ms = finished_ms - _warm_started_ms
		_warm_material = null


func phase(label: StringName = &"") -> Signal:
	_collect_warmup()
	stages += 1
	phase_started.emit(stages, label)
	return get_tree().process_frame


func batch_due(start_usec: int, now_usec := Time.get_ticks_usec()) -> bool:
	return now_usec - start_usec >= LOADING_BATCH_USEC


func prepare(valley: Plan, level: float) -> void:
	_tree_materials = Batch.MaterialLibrary.new()
	if _tree_materials.load_config(Batch.MaterialLibrary.CONFIG_PATH, ["beach_bark", "beach_frond"]):
		dispatch(&"trees", _prepare_trees.bind(_tree_materials, Cards.enabled()))
	# Only prepare() writes the field. Course setup can proceed independently.
	if _terrain.start(valley.prepare.bind(level, cache_folder)) != OK:
		valley.prepare(level, cache_folder)


static func _prepare_trees(library: Batch.MaterialLibrary, impostors: bool) -> void:
	var recipes := Batch.tree_recipes(library)
	if impostors:
		Cards.prepare(recipes, library.get_material("beach_frond"))


func publish_trees(library: RefCounted) -> void:
	if not _tree_materials:
		return
	await take(&"trees")
	if _tree_materials.has_meta(&"mainland_trees") and not library.has_meta(&"mainland_trees"):
		var foliage := _tree_materials.get_material("beach_frond")
		var target: ShaderMaterial = library.get_material("beach_frond")
		for key in [&"pine_needles", &"willow_sprays", &"oak_sprays", &"oak_leaf_detail", &"oak_lobes",
				&"oak_lobes_detail", &"pine_mask", &"willow_mask", &"oak_mask", &"pine_aspect"]:
			target.set_shader_parameter(key, foliage.get_shader_parameter(key))
		for key in [&"needle_atlas", &"willow_atlas"]:
			if foliage.has_meta(key):
				target.set_meta(key, foliage.get_meta(key))
		if foliage.has_meta(Cards.KEY):
			var cards: Cards = foliage.get_meta(Cards.KEY)
			cards.publish(target)
		library.set_meta(&"mainland_trees", _tree_materials.get_meta(&"mainland_trees"))
	_tree_materials = null


## Each job owns its inputs until take() transfers them back. No worker
## touches a node or a live material. Failed starts use the same recipe.
func dispatch(key: StringName, work: Callable) -> void:
	var thread := Thread.new()
	var task := _run_job.bind(work)
	_jobs[key] = thread if thread.start(task) == OK else task.call()


static func _run_job(work: Callable) -> int:
	var start := Time.get_ticks_usec()
	work.call()
	return Time.get_ticks_usec() - start


func take(key: StringName) -> void:
	if not _jobs.has(key):
		return
	var start := Time.get_ticks_usec()
	var job: Variant = _jobs[key]
	if job is Thread:
		while job.is_alive():
			await get_tree().process_frame
		job = job.wait_to_finish()
	_jobs.erase(key)
	LoadTimes.mark("wait." + str(key), start)
	if LoadTimes.enabled:
		LoadTimes.totals["worker." + str(key)] = job


func prepare_pickups(catalog: Dictionary) -> void:
	for harvest in catalog.harvests.values():
		for kind in harvest.outputs:
			var mesh: ArrayMesh = catalog.items[kind].get("pickup_mesh")
			if mesh and not mesh.has_meta(&"pickup_lods") and not _pickups.has(mesh):
				_pickups[mesh] = [ImporterMesh.from_mesh(mesh), mesh.surface_get_array_index_len(0)]
	if not _pickups.is_empty():
		dispatch(&"harvest", Cargo.prepare_lods.bind(_pickups.values()))


func publish_pickups() -> void:
	await take(&"harvest")
	for source in _pickups:
		Cargo.publish_lods(source, _pickups[source][0])
	_pickups.clear()


func prepare_capital(site: Dictionary, drop: float) -> void:
	var tick := Time.get_ticks_usec()
	var generator := Capital.Commoners.new()
	if not generator.furniture_pool():
		return
	LoadTimes.mark("city.furniture", tick)
	_capital_id = site.region_id
	capital = Capital.new()
	dispatch(&"capital", capital.prepare.bind(generator, cache_folder, site.seed, site.get("courtyard", false), drop))


func take_capital(site: Dictionary) -> Capital:
	if site.region_id != _capital_id or not capital:
		return null
	await take(&"capital")
	var ready := capital
	capital = null
	if LoadTimes.enabled:
		LoadTimes.totals["city.build"] = ready.surface_usec
		LoadTimes.totals["city.parcel"] = ready.courtyard_usec
		LoadTimes.totals["city.write"] = ready.save_usec
	return ready


func join_terrain() -> void:
	if _terrain.is_started():
		while _terrain.is_alive():
			await get_tree().process_frame
		_terrain.wait_to_finish()


func origin(spawn: Vector3) -> void:
	if not landing.is_finite():
		landing = spawn


func nearer(a: Vector2, b: Vector2) -> bool:
	var point := Vector2(landing.x, landing.z)
	return a.distance_squared_to(point) < b.distance_squared_to(point)


func near_landing(center: Vector2) -> bool:
	return center.distance_squared_to(Vector2(landing.x, landing.z)) <= NEAR * NEAR


func queue_detail(center: Vector2, commit: Callable) -> void:
	_queued[center] = commit


## One deadline per process frame. Loading can wait for another frame, gameplay
## keeps unfinished work in its original queue. A single submission is atomic.
func _frame_deadline() -> int:
	if activity:
		return activity.deadline()
	var frame := Engine.get_process_frames()
	if frame != _budget_frame:
		_budget_frame = frame
		_deadline = Time.get_ticks_usec() + BATCH_USEC
	return _deadline


func queue_setup(job: Callable) -> void:
	_setup.append(job)
	if _player and not is_physics_processing():
		set_process(true)


func queue_actor(anchor: Node3D, commit: Callable, radius := 0.0) -> void:
	_actors[anchor] = {"commit": commit, "radius": radius}
	if _player and not is_physics_processing():
		set_process(true)


func _allowed(channel: StringName, deadline: int) -> bool:
	return activity.allow(channel, false, deadline) if activity else Time.get_ticks_usec() < deadline


func _show_actors(at: Vector3, ahead: Vector3, deadline: int) -> bool:
	var camera := get_viewport().get_camera_3d() if _player and not get_tree().paused else null
	for actor in _actors.keys():
		if not is_instance_valid(actor) or not actor.is_inside_tree():
			_actors.erase(actor)
			continue
		var point: Vector3 = actor.global_position
		var radius: float = _actors[actor].radius
		if point.distance_to(at) > ModelStream.SHOW + radius and point.distance_to(ahead) > ModelStream.READ + radius \
				and (not camera or point.distance_to(camera.global_position) > ModelStream.IN_VIEW + radius):
			continue
		if not _allowed(&"actors", deadline):
			return false
		var commit: Callable = _actors[actor].commit
		_actors.erase(actor)
		if commit.is_valid():
			commit.call()
			if activity:
				activity.complete(&"actors")
	return true


func queue_landmark(host: Node3D, bounds: AABB, commit: Callable) -> void:
	deferred_landmarks += 1
	_landmarks[host] = {"bounds": bounds, "commit": commit}


func _show_landmarks(here: Vector2, ahead: Vector2, deadline := 0) -> bool:
	if not deadline:
		deadline = _frame_deadline()
	if _landmarks.is_empty():
		return true
	var camera := get_viewport().get_camera_3d()
	var planes: Array[Plane] = []
	if camera:
		planes = camera.get_frustum()
	for host in _landmarks.keys():
		if not is_instance_valid(host):
			_landmarks.erase(host)
			continue
		var item: Dictionary = _landmarks[host]
		var at := Vector2(host.global_position.x, host.global_position.z)
		var visible_now := not planes.is_empty()
		for plane: Plane in planes:
			if plane.is_point_over(item.bounds.get_support(-plane.normal)):
				visible_now = false
				break
		if visible_now or here.distance_to(at) <= NEAR or ahead.distance_to(at) <= AHEAD:
			if not _allowed(&"landmark", deadline):
				return false
			_landmarks.erase(host)
			item.commit.call()
			if activity:
				activity.complete(&"landmark")
	return true


func register_model(anchor: Node3D, path: String, radius := 0.0) -> ModelStream.Ticket:
	var reader := ModelStream.Reader.new()
	reader.path = path
	return register_visual(anchor, reader, radius)


func register_visual(anchor: Node3D, reader: ModelStream.Reader, radius := 0.0) -> ModelStream.Ticket:
	var ticket := models.register(anchor, reader, radius)
	if _player and not is_physics_processing():
		set_process(true)
	return ticket


func queue_navigation(poll: Callable) -> void:
	_navigation.append(poll)


func _run_setup(deadline: int) -> bool:
	while not _setup.is_empty():
		if not _allowed(&"setup", deadline):
			return false
		var job: Callable = _setup.pop_front()
		if job.is_valid():
			job.call()
			if activity:
				activity.complete(&"setup")
	for job in _navigation.duplicate():
		if not _allowed(&"navigation", deadline):
			break
		if not job.is_valid() or job.call():
			_navigation.erase(job)
		if activity:
			activity.complete(&"navigation")
	return _navigation.is_empty()


func entry_ready() -> bool:
	var deadline := _frame_deadline()
	if not _run_setup(deadline):
		return false
	var here := Vector2(landing.x, landing.z)
	var ready := models.update(landing, landing, null, deadline)
	if not _show_actors(landing, landing, deadline) or not _commit_nearby(here, here, deadline) or not ready:
		return false
	# All landing batches now exist. Populate their view caches before the
	# loading page reveals the world, using the same deadline as mounting.
	if _player and not _view_queued and RenderingServer.get_rendering_device():
		var island := get_parent()
		var sea := island.get_node_or_null("Water/Sea")
		if sea and not sea.crest_preview.ready:
			# Flush pending texture creation even at a dry landing. No wave
			# step or support query is needed for this rendering dependency.
			menu.advance_water()
			return false
		# FIFO order matters even if this batch spans multiple frames.
		queue_setup(island.course.camera.prepare_entry.bind(landing))
		queue_setup(island.course.resources.prepare_pickup_lights.bind(landing))
		if island.valley_region and island.valley_region.wildlife:
			queue_setup(island.valley_region.wildlife.prepare_visibility.bind(landing))
		var contacts := island.get_node_or_null("SurfaceContacts")
		if contacts:
			queue_setup(contacts.prepare_presentation)
		_view_queued = true
		for controller in get_tree().get_nodes_in_group(&"entry_lod"):
			if island.is_ancestor_of(controller) and controller.is_processing():
				queue_setup(controller.update_detail)
		if sea:
			queue_setup(sea.prepare_presentation)
	return _run_setup(deadline)


func track(player: Node, at: Vector3) -> void:
	_player = player
	landing = at
	# The authoritative backup may put us in a different district.
	var regions := get_parent().get_node_or_null("OceanRegions")
	if regions:
		regions.ensure_near(at)
	_last = Vector2(at.x, at.z)

	# Keep streaming anchored to the landing until Jolt publishes the live body.
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	if _player and not get_tree().paused:
		set_physics_process(false)
		set_process(true)


func _process(delta: float) -> void:
	_collect_warmup()
	if (not _setup.is_empty() or not _navigation.is_empty()) and not _run_setup(_frame_deadline()):
		return
	if get_tree().paused or not _player or not is_instance_valid(_player.body):
		return
	var at: Vector3 = _player.body.body_center()
	var here := Vector2(at.x, at.z)
	var velocity := (here - _last) / maxf(delta, 0.001)
	_last = here
	var predicted := models.predict(velocity, delta)
	var motion := Vector2.ZERO
	if velocity.length() * delta <= ModelStream.RELEASE and (not activity or not activity.residency.pressure):
		motion = (velocity * PREFETCH_SECONDS).limit_length(Plan.CELL)
	var deadline := _frame_deadline()
	var ahead := at + Vector3(motion.x, 0.0, motion.y)
	models.update(at, at + Vector3(predicted.x, 0.0, predicted.y), get_viewport().get_camera_3d(), deadline)
	_show_actors(at, ahead, deadline)
	_commit_nearby(here, here + motion, deadline)
	if _setup.is_empty() and _actors.is_empty() and _queued.is_empty() and _landmarks.is_empty() and models.tickets.is_empty():
		set_process(false)


func _commit_nearby(here: Vector2, ahead: Vector2, deadline := 0) -> bool:
	if not deadline:
		deadline = _frame_deadline()
	if not _show_landmarks(here, ahead, deadline):
		return false
	var candidates: Array[Vector2] = []
	for center: Vector2 in _queued:
		if center.distance_to(here) <= NEAR or center.distance_to(ahead) <= AHEAD:
			candidates.append(center)
	candidates.sort_custom(func(a: Vector2, b: Vector2):
		var urgent_a := a.distance_to(here) <= NEAR
		var urgent_b := b.distance_to(here) <= NEAR
		if urgent_a != urgent_b:
			return urgent_a
		return a.distance_squared_to(ahead) < b.distance_squared_to(ahead))
	for center in candidates:
		if not _allowed(&"detail", deadline):
			return false
		var commit: Callable = _queued[center]
		_queued.erase(center)
		if commit.is_valid():
			commit.call()
			committed += 1
			if activity:
				activity.complete(&"detail")
	return true


func _exit_tree() -> void:
	for job in _jobs.values():
		if job is Thread:
			job.wait_to_finish()
	_jobs.clear()
	_collect_warmup(true)
	_setup.clear()
	_navigation.clear()
	_actors.clear()
	_landmarks.clear()
	_queued.clear()
	models.close()
	if _terrain.is_started():
		_terrain.wait_to_finish()
