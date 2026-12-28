extends SceneTree
## Reuse a scratch folder across cold and warm processes. Never open player slots.
const Entry := preload("res://scenes/play_test.tscn")
const Slot := preload("res://scripts/slime_forms/survival_slot.gd")
const SWIM := Vector3(-3.2, -0.42, 2.8)
const Graphics := preload("res://scripts/render/game_graphics.gd")
var _test_profile := ""
var _graphics: Graphics
var _history_ready := false
var _first_draw := 0
var _start_draw := 0
var _frames := 0
var _pending_logs := PackedStringArray()
var _late_guards := 0
var _overhead := 0
var _previous_draw := 0
var _intervals := PackedInt64Array()
var _choice := 0
var _pipelines := PackedInt64Array()
var _gaps := PackedInt64Array()
var _stage := 0
var _loading_draws := 0
var _window_draws := 0
var _player_stage := -1
var _player_draw_start := 0
var _player_draw_ms := 0
var _player_surfaces := 0
var _swim_tick := -1
var _first_lift := 0.0
var _first_height := -INF
var _first_wet := false
var _world_draw_start := 0
var _world_draw_ms := 0
var _warm_view_valid := true
var _world_draws := 0
var _queue_frames := 0
var _queue_start := 0
var _queue_ms := 0
var _paused_after_draw := false
var _view_ready := false
var _navigation_ready := false
var _loading_menu: Control
var _entry_frame := -1
var _entry_steps := 0


func _count_entry_steps() -> void:
	if paused:
		return
	if _entry_frame < 0:
		_entry_frame = Engine.get_process_frames()
	if _entry_frame == Engine.get_process_frames():
		_entry_steps += 1
	else:
		physics_frame.disconnect(_count_entry_steps)


func _track_additions(node: Node) -> void:
	if not _test_profile.is_empty() and node is Graphics:
		_graphics = node
		_graphics.profile_path = _test_profile
	if node is Label3D and node.billboard != BaseMaterial3D.BILLBOARD_DISABLED:
		_overhead += 1
	if not paused and node.name == &"Watch" and node.get_parent().name == &"DailyLife":
		_late_guards += 1


func _swim_start(island: Node) -> void:
	if paused or _first_height != -INF:
		return
	var sea := island.get_node("Water/Sea")
	if _swim_tick < 0:
		_swim_tick = Engine.get_physics_frames()
		_first_wet = sea.contacts.wet
	elif Engine.get_physics_frames() == _swim_tick + 1:
		_first_lift = sea.contacts.target.water_force.y
		_first_height = sea.contacts.target.body_center().y
		physics_frame.disconnect(_swim_start.bind(island))


func _phase_started(index: int, label: StringName) -> void:
	_stage = index
	if label == &"player":
		_player_stage = index
	process_frame.connect(_phase_ended.bind(Time.get_ticks_usec()), CONNECT_ONE_SHOT)


func _phase_ended(start: int) -> void:
	_gaps.append(Time.get_ticks_usec() - start)
	_stage = 0


func _counts() -> PackedInt64Array:
	return PackedInt64Array([
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION)])


## The loading draw runs before the first live soft-body step. A visible
## MeshInstance alone is insufficient if every shader vertex is still zero.
func _check_spawn_skin(island: Node) -> bool:
	var body: Node3D = island.course.player_state.body
	var skin := body.get_node_or_null("GelSkin") as MeshInstance3D
	if not skin or not skin.is_visible_in_tree() or not skin.mesh:
		return false
	var center: Vector3 = island.world_load.landing
	var material := skin.material_override as ShaderMaterial
	var positions: Image = skin._positions
	var cage: SoftBody3D = body._slime
	var count: int = cage.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
	if not skin.custom_aabb.has_point(center) or positions.get_width() != count \
			or material.get_shader_parameter("cage_positions") != skin._stream:
		push_error("Skin binding mismatch at %s bounds=%s width=%d points=%d texture=%s" % [
				center, skin.custom_aabb, positions.get_width(), count,
				material.get_shader_parameter("cage_positions") == skin._stream])
		return false
	for i in count:
		var pixel := positions.get_pixel(i, 0)
		var point := Vector3(pixel.r, pixel.g, pixel.b)
		var expected := cage.get_point_transform(i)
		if not point.is_equal_approx(expected) or not skin.custom_aabb.has_point(point):
			push_error("Skin point %d at %s, landing=%s cage=%s" % [i, point, center, expected])
			return false
	return true


func _check_presentation(island: Node, dry: bool) -> bool:
	if not _check_spawn_skin(island):
		push_error("Expected the player skin at the landing before the first unpaused step")
		return false
	const Forest := preload("res://scripts/pcg/forest_hlod.gd")
	const Props := preload("res://scripts/environment/prop_lod.gd")
	var sea := island.get_node("Water/Sea")
	if not sea._bound or not sea._camera or not sea._tiles or sea._elapsed != 0.0:
		return false
	var sim: RefCounted = sea.crest_preview._sim
	if sim._beach and not sim.shallow.is_river() and (sim._reef_dirty \
			or sim.beach_center != sea.crest_preview.beach_center):
		push_error("Expected the initial reef patch before play")
		return false
	var camera := root.get_camera_3d()
	if camera != island.course.camera or not island.course.camera._follow_center.is_equal_approx(island.world_load.landing):
		return false
	var bag: Node = island.course.resources
	var lights: RefCounted = bag._pickup_light
	if lights._clock != 0.0:
		return false
	for item in bag._light_candidates(island.world_load.landing):
		var visual := item.get_child(1) as MeshInstance3D
		if not item.visible or not visual.visible:
			continue
		if not lights._lit.has(visual) or (visual.material_override == null) == (visual.material_overlay == null):
			push_error("Expected one pickup highlight path prepared at the landing")
			return false
	var eye := camera.get_camera_transform()
	var contacts := island.get_node("SurfaceContacts")
	var expected_corner: Vector2 = Vector2(eye.origin.x, eye.origin.z).snappedf(contacts.PITCH) \
			- Vector2.ONE * contacts.WIDTH * 0.5
	if not contacts.corner.is_equal_approx(expected_corner):
		push_error("Expected the grass contact atlas at the landing")
		return false
	if not dry and not sea.crest_preview.waterline._pipeline.is_valid():
		push_error("Expected the waterline pipeline before the first playable draw")
		return false
	var wildlife: Node = island.valley_region.wildlife
	var at := Vector2(island.world_load.landing.x, island.world_load.landing.z)
	for group in wildlife.ranges.values():
		if group.host.visible != (at.distance_squared_to(group.at) <= wildlife.ACTIVE_M * wildlife.ACTIVE_M):
			push_error("Wildlife visibility did not match the landing before play")
			return false
	if dry and (sea.crest_preview.simulation_frames != 0 \
			or not sea.crest_preview.view_center.is_equal_approx(Vector2(eye.origin.x, eye.origin.z))):
		return false
	var forests := 0
	var props := 0
	for node in get_nodes_in_group(&"entry_lod"):
		if not island.is_ancestor_of(node) or not node.is_processing():
			continue
		if node is Forest:
			if node._last_scale <= 0 or not node._last_view.is_equal_approx(eye.affine_inverse() * node.global_transform):
				return false
			forests += 1
		elif node is Props:
			if node._last_view.is_empty() or not node._last_view[0].is_equal_approx(eye):
				return false
			props += 1
	return forests > 0 and props > 0


func _check_navigation(island: Node, fresh: bool) -> bool:
	if not island.world_load._navigation.is_empty():
		return false
	var sites := 0
	var routes := 0
	var hits := 0
	var queries := 0
	for life in island.find_children("DailyLife", "", true, false):
		if not life.housing_ready or life.workers.any(func(worker): return not worker.night) \
				or (life.guard and not life.guard.night):
			return false
		var housing: RefCounted = life._housing
		var nav: RefCounted = housing.navigation
		if nav.routes.is_empty():
			continue
		sites += 1
		routes += nav.routes.size()
		hits += int(nav.hit)
		queries += housing.queries
		if nav.polygons.is_empty() or nav.vertices.is_empty() or housing._map.is_valid():
			return false
	_pending_logs.append(str("LOAD navigation sites=", sites, " routes=", routes, " hits=", hits, " queries=", queries))
	return sites >= 8 and routes >= 30 and hits == (0 if fresh else sites) \
			and (queries >= routes if fresh else queries == 0)


func _check_paused_after_draw() -> void:
	if _graphics and _graphics._history:
		_history_ready = paused and _graphics._history.get_reset_count() > 0
	var island := current_scene.get_node("Islet")
	_navigation_ready = _check_navigation(island, island.world_load.creating)
	_view_ready = _check_presentation(island, island.water_load.support_frame < 0)
	_paused_after_draw = paused and is_instance_valid(_loading_menu) and _loading_menu.is_visible_in_tree() \
			and _loading_menu.page == _loading_menu.Page.LOADING


func _before_draw() -> void:
	if paused and _choice:
		_loading_draws += 1
		var mode := RenderingServer.viewport_get_update_mode(root.get_viewport_rid())
		if mode != RenderingServer.VIEWPORT_UPDATE_DISABLED:
			if root.disable_3d:
				_window_draws += 1
			else:
				_world_draws += 1
				var island := current_scene.get_node("Islet")
				# Only the new-game fixture starts inside the laboratory.
				var expected_camera: Camera3D = island.course.camera if island.world_load.creating else null
				_warm_view_valid = _warm_view_valid and island._weather_rig._sheltered_camera == expected_camera \
						and is_instance_valid(_loading_menu) and _loading_menu.is_visible_in_tree() \
						and _loading_menu.page == _loading_menu.Page.LOADING
				_world_draw_start = Time.get_ticks_msec()
		elif _world_draws > 0 and not root.disable_3d:
			_queue_frames += 1
			_queue_start = Time.get_ticks_msec()
	if paused and _stage == _player_stage:
		_player_draw_start = Time.get_ticks_msec()
		_player_surfaces = _counts()[1]
	if not paused and not root.disable_3d and _frames < 5:
		_start_draw = Time.get_ticks_msec()
		_pipelines = _counts()


func _after_draw() -> void:
	if _queue_start:
		_queue_ms += Time.get_ticks_msec() - _queue_start
		_queue_start = 0
	if _world_draw_start:
		_world_draw_ms += Time.get_ticks_msec() - _world_draw_start
		_world_draw_start = 0
		if _world_draws == 1:
			process_frame.connect(_check_paused_after_draw, CONNECT_ONE_SHOT)
	if _player_draw_start:
		_player_draw_ms = Time.get_ticks_msec() - _player_draw_start
		_player_surfaces = _counts()[1] - _player_surfaces
		_player_draw_start = 0
	if not _start_draw:
		return
	var end := Time.get_ticks_msec()
	if not _frames:
		_first_draw = end
		if current_scene and _choice and current_scene.get_node("Islet/Water/Sea")._elapsed != 0.0:
			push_error("Water consumed the paused loading delta before the first playable draw")
			quit(1)
			return
	else:
		_intervals.append(end - _previous_draw)
	_previous_draw = end
	var changes := _counts()
	for i in changes.size():
		changes[i] -= _pipelines[i]
	_pending_logs.append(str("LOAD frame=", _frames, " pre_ms=", _start_draw - _choice, " draw_ms=", end - _start_draw,
			" cpu_ms=", RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()),
			" gpu_ms=", RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()),
			" pipelines=", changes))
	_frames += 1
	_start_draw = 0


func _initialize() -> void:
	_run.call_deferred()


## A paused warm-up draw can still leave asynchronous work behind. Keep
## this separate from the five entry assertions and the standard load test.
func _watch_quality() -> void:
	var viewport := root.get_viewport_rid()
	var previous := Time.get_ticks_usec()
	var baseline := _counts()
	var scale := root.scaling_3d_scale
	for window in 6:
		var elapsed: Array[float] = []
		var cost: Array[float] = []
		for sample in 30:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			elapsed.append((now - previous) / 1000.0)
			previous = now
			cost.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		elapsed.sort()
		cost.sort()
		var counts := _counts()
		var change := counts.duplicate()
		for i in counts.size():
			change[i] -= baseline[i]
		baseline = counts
		_pending_logs.append(str("LOAD settle=", (window + 1) * 30, " frame_p50=", elapsed[14],
				" frame_p95=", elapsed[28], " max=", elapsed[29], " gpu_p50=", cost[14],
				" gpu_p95=", cost[28], " scale=", root.scaling_3d_scale, " pipelines=", change))
		if cost[14] <= 0.0 or not is_equal_approx(root.scaling_3d_scale, scale) or paused:
			push_error("Invalid or changing quality during post-load observation")
			quit(1)
			return


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var watch := args.has("--watch-quality")
	if watch:
		args.remove_at(args.find("--watch-quality"))
	if DisplayServer.get_name() != "headless" and args.size() == 1 and args[0] == "direct":
		seed(2485)
		var direct := Entry.instantiate()
		direct.get_node("Islet").weather_seed_override = 5821
		_measure()
		_choice = Time.get_ticks_msec()
		var initial := _counts()
		root.add_child(direct)
		current_scene = direct
		var built := Time.get_ticks_msec()
		var built_counts := _counts()
		_pending_logs.append(str("LOAD direct start_ms=", _choice, " build_ms=", built - _choice,
				" pipelines_before=", initial, " pipelines_built=", built_counts))
		for frame in 6:
			await RenderingServer.frame_post_draw
		_pending_logs.append(str("LOAD direct first_ms=", _first_draw, " post_build_ms=", _first_draw - built))
		_flush_logs()
		unload_current_scene()
		for frame in 6:
			await process_frame
		print("PASS_world_load=direct" if _frames == 5 else "FAIL_world_load=direct")
		quit(0 if _frames == 5 else 1)
		return
	var reference := args.size() == 3 and args[2] == "--no-gel-warmup"
	var temporal := args.size() == 3 and args[2] == "--test-quality"
	if reference or temporal:
		args.resize(2)
	if args.size() != 2 or args[1] not in ["cold", "warm", "repair", "settlement"] or DisplayServer.get_name() == "headless":
		quit(1)
		return
	var directory := args[0].path_join("world_load_test")
	var fresh := args[1] == "cold"
	var remote := args[1] == "settlement"
	if fresh and DirAccess.make_dir_absolute(directory) != OK:
		quit(1)
		return
	if temporal:
		_test_profile = directory.path_join("temporal.cfg")
		if fresh:
			var cfg := ConfigFile.new()
			cfg.set_value("graphics", "QualityMode", Graphics.Quality.Mode.TEMPORAL)
			if cfg.save(_test_profile) != OK:
				quit(1)
				return
	seed(2485)
	var entry := Entry.instantiate()
	var island := entry.get_node("Islet")
	# Exercise the optional heavy visual's read, release and re-entry.
	island.pilgrim_armor = true
	island.entry_folder = directory
	island.weather_seed_override = 5821
	root.add_child(entry)
	current_scene = entry
	await RenderingServer.frame_post_draw
	var title := Time.get_ticks_msec()
	var scheduler: Node = island.world_load
	if not paused or not scheduler or island.course or island.pcg_plan or island.water_load:
		push_error("World built before slot selection")
		quit(1)
		return
	scheduler.warm_enabled = not reference
	var menu: Control = scheduler.menu
	_loading_menu = menu
	preload("res://scripts/gen/load_times.gd").enabled = true
	scheduler.phase_started.connect(_phase_started)
	node_added.connect(_track_additions)
	_measure()
	_pending_logs.append(str("LOAD title_ms=", title, " latest=", menu.latest))
	if fresh:
		menu.show_page(menu.Page.NEW)
		menu._select(0)
	elif menu.latest == 0:
		menu._load(0)
	else:
		quit(1)
		return
	_choice = scheduler.selection_ms
	var step_limit := Engine.max_physics_steps_per_frame
	var changed_limit := [false]
	var monitor := func():
		if Engine.max_physics_steps_per_frame != step_limit:
			changed_limit[0] = true
	physics_frame.connect(monitor)
	RenderingServer.frame_pre_draw.connect(monitor)
	physics_frame.connect(_count_entry_steps)
	if menu.has_node("EmberIsland") or menu.page != menu.Page.LOADING or not root.disable_3d:
		push_error("Expected a 2D loading page without the title island")
		quit(1)
		return
	if not fresh and not remote:
		physics_frame.connect(_swim_start.bind(island))
	# With no presentation during loading, idle iterations are not a clock.
	var start_tick := Engine.get_physics_frames()
	while paused and Engine.get_physics_frames() - start_tick < 600:
		await process_frame
	if temporal:
		print("LOAD temporal_before_release=", _history_ready, " scale=", root.scaling_3d_scale)
		if not _history_ready or not is_equal_approx(root.scaling_3d_scale, 0.75):
			push_error("Temporal reconstruction must be ready underneath the loading page")
			quit(1)
			return
	_pending_logs.append(str("LOAD window_draws=", _window_draws, " total_draws=", _loading_draws))
	_pending_logs.append(str("LOAD paused_world_draw_ms=", _world_draw_ms,
			" world_draws=", _world_draws, " warm_view_valid=", _warm_view_valid,
			" queue_frames=", _queue_frames, " queue_ms=", _queue_ms))
	var device := RenderingServer.get_rendering_device()
	var expected := device.get_frame_delay() - 1 if device else 0
	var expected_draws := 1
	if device:
		expected_draws = 3 if fresh else (1 if remote else 4)
	if not _warm_view_valid or _world_draws != expected_draws or _queue_frames != expected \
			or RenderingServer.viewport_get_update_mode(root.get_viewport_rid()) != RenderingServer.VIEWPORT_UPDATE_ALWAYS:
		_flush_logs()
		push_error("Expected %d covered draws with landing lighting and a completed GPU queue" % expected_draws)
		quit(1)
		return
	if not _navigation_ready:
		_flush_logs()
		push_error("Missing resident routes or incorrect navigation cache use before handoff")
		quit(1)
		return
	if not _view_ready:
		push_error("Expected initial water bindings and LOD selections before play without advancing dry water simulation")
		quit(1)
		return
	if not _paused_after_draw:
		push_error("Expected the initial 3D draw and its physics batch to finish while paused")
		quit(1)
		return
	if _window_draws != 1 or not RenderingServer.render_loop_enabled:
		push_error("Expected one loading frame and restored presentation")
		quit(1)
		return
	if paused or not island.course or not island.valley_region:
		push_error("World handoff failed")
		quit(1)
		return
	var water: Node = island.water_load
	var field: RefCounted = island.pcg_plan.valley.field
	var journal: CanvasLayer = island.course.get_node("SurvivalJournal")
	var elapsed: int = journal.handoff_ms - scheduler.selection_ms
	var tested: bool = scheduler.warm_ms == -1 and scheduler.warm_misses > 0 if reference else scheduler.warm_ms >= 0
	if _gaps.size() != scheduler.stages or _player_stage < 1 or not tested:
		push_error("Missing stage timings or player surface warmup")
		quit(1)
		return
	var total := 0
	var longest := 0
	for gap in _gaps:
		total += gap
		longest = maxi(longest, gap)
	_pending_logs.append(str("LOAD profile warm_ms=", scheduler.warm_ms, " gaps_ms=", total / 1000.0,
			" longest_stage=", _gaps.find(longest) + 1, " max_ms=", longest / 1000.0,
			" player_stage=", _player_stage, " player_ms=", _gaps[_player_stage - 1] / 1000.0,
			" player_draw_ms=", _player_draw_ms,
			" player_surfaces=", _player_surfaces))
	var regions := island.get_node("OceanRegions")
	var capital: RefCounted = island.course.colony.kingdom.static_cache
	var recipe_hit: bool = island.course.colony.kingdom.recipe_hit
	var planting_hit: bool = island.course.colony.kingdom.planting_hit
	_pending_logs.append(str("LOAD recipe_hit=", recipe_hit, " planting_hit=", planting_hit))
	var coast := island.get_node_or_null("SandPoint/IslandOcclusion") as OccluderInstance3D
	_pending_logs.append(str("LOAD island_occlusion_hit=", island.island_occlusion_hit))
	if not coast or not coast.is_visible_in_tree() or not coast.occluder is ArrayOccluder3D \
			or island.island_occlusion_hit != (not fresh) \
			or not preload("res://scripts/gen/load_times.gd").totals.has("worker.island_occlusion"):
		push_error("Expected static island occlusion from the world loading worker and cache")
		quit(1)
		return
	_pending_logs.append(str("LOAD sand_contact_hit=", island.sand_contact_hit))
	if island.sand_contact_hit != (not fresh) \
			or not preload("res://scripts/gen/load_times.gd").totals.has("worker.sand_contact") \
			or not island.get_node("SandPoint").material_override.get_shader_parameter("sand_contact") is Texture2D:
		push_error("Expected static sand contact from the world loading worker and cache")
		quit(1)
		return
	var sand := island.get_node("SandPoint/SandPoint_col") as StaticBody3D
	var parts := PhysicsServer3D.body_get_shape_count(sand.get_rid())
	_pending_logs.append(str("LOAD island_collision_hit=", island.island_collision_hit, " parts=", parts))
	if island.island_collision_hit != (not fresh) or parts < 2 \
			or not preload("res://scripts/gen/load_times.gd").totals.has("worker.island_collision"):
		push_error("Expected partitioned island collision from the world loading worker and cache")
		quit(1)
		return
	const Grid := preload("res://scripts/gen/island_collision.gd")
	var props := island.get_node("PropLod")
	var prop_cells := {}
	for batch in props.batches:
		var keys := {}
		for pose: Transform3D in batch.transforms:
			var key := Grid.cell(Vector2(pose.origin.x, pose.origin.z) - island.ORIGIN)
			keys[key] = true
			prop_cells[key] = true
		if keys.size() != 1 or batch.multi.instance_count != batch.transforms.size() \
				or batch.multi.visible_instance_count not in [-1, batch.multi.instance_count]:
			push_error("Island props must use one complete native MultiMesh per cell and draw group")
			quit(1)
			return
	_pending_logs.append(str("LOAD prop_cells=", prop_cells.size(), " batches=", props.batches.size(), " hit=", props.cache_hit))
	if props.cache_hit != (not fresh) or prop_cells.size() < 2 \
			or not preload("res://scripts/gen/load_times.gd").totals.has("worker.prop_cells"):
		push_error("Missing island prop worker, partition or cache hit")
		quit(1)
		return
	if recipe_hit != (not fresh) or planting_hit != (not fresh) or not scheduler._jobs.is_empty():
		push_error("Capital recipe or planting cache mismatch, or unfinished region job")
		quit(1)
		return
	_pending_logs.append(str("LOAD capital_draw=", capital.batch_hit, " capital_collision=", capital.collision_hit,
			" landmarks_deferred=", scheduler.deferred_landmarks, " pending=", scheduler._landmarks.size()))
	if capital.batch_hit != (not fresh) or capital.collision_hit != (not fresh) or not scheduler.deferred_landmarks:
		push_error("Capital cache or landmark scheduling mismatch")
		quit(1)
		return
	var hero := island.course.get_node("Hero1") as Node3D
	var ticket: RefCounted = hero.presentation
	var worker := island.course.get_node("DailyLife/Pilgrim0") as Area3D
	_pending_logs.append(str("LOAD origin=", scheduler.landing, " distance=", ticket.distance, " camera=", island.camera.global_position))
	_pending_logs.append(str("LOAD hero_reads=", ticket.reads, " hero_prebuilt=", ticket.reader.preassembled,
			" hero_worker_ms=", ticket.reader.elapsed_ms, " hero_main_ms=", ticket.mount_ms,
			" attach=", ticket.attach_ms, " detail=", ticket.detail_ms,
			" water_loaded=", regions.districts.size(), " water_pending=", regions._pending.size()))
	if not worker or worker.rig.character != hero or not worker.collision_layer \
			or regions._pending.is_empty() or not regions.districts.is_empty() \
			or ((fresh or remote) and (ticket.reads or ticket.visual or ResourceLoader.has_cached("res://scripts/hero1/hero1.gd"))) \
			or (not fresh and not remote and (ticket.reads != 1 or not _ready_hero(hero))):
		push_error("Unexpected pilgrim residency, missing gameplay anchor or early offshore sample")
		quit(1)
		return
	_pending_logs.append(str("LOAD ", args[1], " choice_ms=", elapsed, " stages=", scheduler.stages,
			" relief_hit=", field.cache_hit, " bed_hit=", water.cache_hit, " bed_ms=", water._job.elapsed_ms,
			" first_cell=", scheduler.first_cell, " landing=", scheduler.landing,
			" queued=", scheduler._queued.size()))
	var mill: Node3D
	for site in island.pcg_plan.valley.sites:
		if site.kind == "mill":
			mill = island.valley_region.places[site.id]
	if not mill or not mill.has_node("Threshing") or not mill.has_node("Croft") \
			or (remote and (not mill.has_node("Buildings") or scheduler._landmarks.has(mill)
			or scheduler.landing.distance_to(mill.global_position) > 3.0)):
		push_error("Mill dependencies missing or incorrect saved landing")
		quit(1)
		return
	var expected_cell := Vector2i(6, 1)
	if fresh:
		var valley = island.pcg_plan.valley
		var vessel: Vector3 = valley.mainland.cave.frame * island.Laboratory.VESSEL
		expected_cell = valley.cell_at(Vector2(vessel.x, vessel.z))
		if Vector2(scheduler.landing.x - vessel.x, scheduler.landing.z - vessel.z).length() >= 0.01:
			push_error("New game must load at the laboratory vessel")
			quit(1)
			return
	if journal.choosing or journal.slot.recovered != (args[1] == "repair") \
			or (not remote and scheduler.first_cell != expected_cell) or scheduler.stages < 10 or scheduler._queued.is_empty() \
			or field.cache_hit != (not fresh) or water.cache_hit != (args[1] in ["warm", "settlement"]):
		quit(1)
		return
	if fresh:
		var record: Dictionary = journal.slot.read()
		record.at = [SWIM.x, SWIM.y, SWIM.z]
		if not journal.slot.write(record, true):
			quit(1)
			return
	elif not remote:
		var sea := island.get_node("Water/Sea")
		var target: SoftBody3D = sea.contacts.target
		_pending_logs.append(str("LOAD support_frame=", water.support_frame, " valid=", water.support_valid,
				" depth=", water.support_depth, " check_frame=", Engine.get_physics_frames(),
				" wet=", sea.contacts.wet, " position=", target.body_center(), " lift=", target.water_force.y))
		if not scheduler.landing.is_equal_approx(SWIM) or not sea.contacts.wet or not water.support_valid:
			push_error("Saved destination or water support missing")
			quit(1)
			return
		# physics_frame precedes integration. A fast first draw can leave us
		# here before the first live tick has even started.
		if _swim_tick < 0:
			await physics_frame
		if _first_height == -INF:
			await physics_frame
		if not _first_wet or _first_lift <= 0 or _first_height < SWIM.y - 0.0001:
			push_error("No buoyancy at the first integration")
			quit(1)
			return
	for frame in 12:
		if _frames >= 5:
			break
		await RenderingServer.frame_post_draw
	if _frames < 5:
		push_error("No playable 3D frames")
		quit(1)
		return
	physics_frame.disconnect(monitor)
	RenderingServer.frame_pre_draw.disconnect(monitor)
	if watch:
		await _watch_quality()
	_flush_logs()
	print("LOAD entry_steps=", _entry_steps, " limit=", Engine.max_physics_steps_per_frame)
	print("LOAD gel_pipeline_misses=", scheduler.warm_misses, " budget_overruns=", scheduler.activity.over_budget,
			" max_wait=", scheduler.activity.max_wait, " managed_bytes=", scheduler.activity.residency.metrics(),
			" renderer_bytes=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
	if changed_limit[0] or Engine.max_physics_steps_per_frame != step_limit:
		push_error("Entry changed the gameplay physics step limit")
		quit(1)
		return
	print("LOAD playable_frame_ms=", _first_draw - _choice, " resume_to_draw_ms=", _first_draw - journal.handoff_ms)
	if not fresh and not remote:
		print("LOAD first_swim=", _swim_tick, " wet=", _first_wet, " height=", _first_height,
				" lift=", _first_lift, " renewals=", water.support_renewals)
		if not _first_wet or _first_lift <= 0 or _first_height < SWIM.y - 0.0001:
			push_error("Water support missing during the first unpaused physics step")
			quit(1)
			return
	print("LOAD playable_intervals_ms=", _intervals)
	preload("res://scripts/gen/load_times.gd").report()
	if args[1] == "repair":
		var restored: Dictionary = journal.slot.read()
		var at := mill.global_position + Vector3.UP * 0.85
		restored.at = [at.x, at.y, at.z]
		if not journal.slot.write(restored, true):
			quit(1)
			return
	if fresh:
		if not await _round_trip(island, hero, worker):
			push_error("Hero1 approach, release or return failed")
			quit(1)
			return
		regions.travel("Boat")
		var boat: Node = regions.helm
		regions.ensure_region("Boat")
		if not boat or boat != regions.helm or regions.districts.size() != 1:
			push_error("Deferred boat was not installed exactly once")
			quit(1)
			return
		for id in regions._pending.keys():
			regions.ensure_region(id)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var simulation: RefCounted = regions.sea.crest_preview._sim
		print("LOAD districts=", regions.districts.size(), " depths=", regions.beds.size())
		if regions.reserved_pixels != 0 or simulation.beds.size() != regions.beds.size() + 1:
			push_error("Missing late Crest bed")
			quit(1)
			return
	if args[1] == "warm":
		# A readable envelope can still fail the course's full validation.
		var damaged: Dictionary = journal.slot.read()
		damaged.form = "missing"
		var fixture := Slot.new(directory, func(_data): return true)
		if not fixture.write(damaged):
			quit(1)
			return
	if _late_guards or _overhead or not scheduler._setup.is_empty():
		push_error("Unexpected guard or label creation during play")
		quit(1)
		return
	var far_guard: Node3D
	var remote_batches := 0
	for life in island.find_children("DailyLife", "", true, false):
		var host := life.get_parent()
		if scheduler._actors.has(host):
			remote_batches += 1
			if not host.find_children("Residents_*", "MultiMeshInstance3D", false, false).is_empty():
				push_error("Distant worker batches created before approach")
				quit(1)
				return
		if life._post_pending:
			push_error("Unscheduled patrol")
			quit(1)
			return
		if life.guard == null:
			continue
		var guard: Dictionary = life.guard.people.front()
		if scheduler._actors.has(guard.body):
			if guard.anim or guard.body.global_position.distance_to(scheduler.landing) <= scheduler.ModelStream.SHOW:
				push_error("Guard residency mismatch")
				quit(1)
				return
			far_guard = guard.body
	if not far_guard or not remote_batches:
		push_error("No deferred patrol visual")
		quit(1)
		return
	var destination := far_guard.global_position
	for i in scheduler._actors.size() + 1:
		await process_frame
		scheduler._show_actors(destination, destination, scheduler._frame_deadline())
		if not scheduler._actors.has(far_guard):
			break
	var site := far_guard.get_parent().get_parent().get_parent()
	if site.find_children("Residents_*", "MultiMeshInstance3D", false, false).is_empty():
		push_error("Missing worker batch after approach")
		quit(1)
		return
	if not far_guard.has_node("Club/AnimationPlayer") or not far_guard.get_parent().people.front().contact:
		push_error("Approaching a guard must bind animation and contact")
		quit(1)
		return
	var before: int = scheduler.committed
	if not scheduler._landmarks.is_empty():
		var first: Node3D = scheduler._landmarks.keys()[0]
		var camera := root.get_camera_3d()
		var pose := camera.global_transform
		var here := Vector2(pose.origin.x, pose.origin.z)
		for i in scheduler._landmarks.size() + 1:
			await process_frame
			camera.global_transform = pose
			camera.look_at(first.global_position)
			scheduler._show_landmarks(here, here)
			if not scheduler._landmarks.has(first):
				break
		camera.global_transform = pose
		if scheduler._landmarks.has(first):
			push_error("Visible landmark was still pending")
			quit(1)
			return
	for place in scheduler._landmarks.keys():
		if not scheduler._landmarks.has(place):
			continue
		var children: int = place.get_child_count()
		var point := Vector2(place.global_position.x, place.global_position.z)
		for i in scheduler._landmarks.size() + 1:
			await process_frame
			scheduler._show_landmarks(point, point)
			if not scheduler._landmarks.has(place):
				break
		if scheduler._landmarks.has(place) or place.get_child_count() <= children:
			push_error("Missing landmark visuals after approach")
			quit(1)
			return
	if not mill.has_node("Buildings"):
		push_error("Deferred mill buildings failed to publish")
		quit(1)
		return
	var target: Vector2 = scheduler._queued.keys()[0]
	for i in scheduler._queued.size() + 1:
		await process_frame
		scheduler._commit_nearby(target, target)
		if not scheduler._queued.has(target):
			break
	if scheduler.committed <= before or scheduler._queued.has(target):
		push_error("Approach failed to publish queued cover")
		quit(1)
		return
	unload_current_scene()
	for frame in 6:
		await process_frame
	print("PASS_world_load=", args[1])
	quit(0)


func _ready_hero(hero: Node3D) -> bool:
	var ticket: RefCounted = hero.presentation
	return ticket.visual and ticket.visual.sword and ticket.visual.wearable and ticket.detailed \
			and hero.wind_receiver and ticket.visual.sword.get_node("Ash").emitting \
			and ticket.visual.get_node("Torso/Cape | Ashen Pilgrim").get_active_material(0).get_shader_parameter("simulate")


func _round_trip(island: Node, hero: Node3D, worker: Node) -> bool:
	var scheduler: Node = island.world_load
	var ticket: RefCounted = hero.presentation
	var receiver: RefCounted = island.weather.surfaces.moving[hero.get_instance_id()]
	var here := hero.global_position
	var medium := here + Vector3.RIGHT * 22.0
	var far := here + Vector3.RIGHT * 42.0
	scheduler.set_process(false)
	for visit in [1, 2]:
		for frame in 300:
			if scheduler.models.update(medium, medium):
				break
			await process_frame
		if not ticket.visual or ticket.detailed or hero.wind_receiver or ticket.visual.sword.get_node("Ash").emitting:
			return false
		scheduler.models.update(here, here)
		await RenderingServer.frame_post_draw
		if not _ready_hero(hero) or ticket.reads != visit or receiver.materials.is_empty() \
				or hero.get_child_count() != 1 or worker.rig.character != hero:
			return false
		print("LOAD visit=", visit, " hero_prebuilt=", ticket.reader.preassembled,
				" hero_worker_ms=", ticket.reader.elapsed_ms, " hero_main_ms=", ticket.mount_ms,
				" attach=", ticket.attach_ms, " detail=", ticket.detail_ms)
		scheduler.models.update(medium, medium)
		if ticket.detailed or hero.wind_receiver.can_process():
			return false
		var weather: Array = receiver.save()
		var old: WeakRef = weakref(ticket.visual)
		scheduler.models.update(far, far)
		if not receiver.materials.is_empty() or not receiver.meshes.is_empty() or receiver.save() != weather:
			return false
		await process_frame
		if ticket.visual or old.get_ref() or hero.wind_receiver:
			return false
		var managed: Dictionary = scheduler.activity.residency.metrics()
		print("LOAD released=", visit, " managed_bytes=", managed)
		if managed.reserved_cpu or managed.reserved_gpu:
			return false
	scheduler.set_process(true)
	return true


## Console output can block the main thread between measured frames.
func _flush_logs() -> void:
	if not _pending_logs.is_empty():
		print("\n".join(_pending_logs))
		_pending_logs.clear()


func _finalize() -> void:
	# Preserve diagnostics when an assertion ends the run before frame five.
	_flush_logs()


func _measure() -> void:
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	RenderingServer.frame_pre_draw.connect(_before_draw)
	RenderingServer.frame_post_draw.connect(_after_draw)
