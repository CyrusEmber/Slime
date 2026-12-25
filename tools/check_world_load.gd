extends SceneTree
## Reuse a scratch folder across cold and warm processes. Never open player slots.
const Entry := preload("res://scenes/play_test.tscn")
const Slot := preload("res://scripts/slime_forms/survival_slot.gd")
const SWIM := Vector3(-3.2, -0.42, 2.8)
var _first_draw := 0
var _start_draw := 0
var _frames := 0
var _previous_draw := 0
var _intervals := PackedInt64Array()
var _choice := 0
var _pipelines := PackedInt64Array()
var _gaps := PackedInt64Array()
var _stage := 0
var _player_stage := -1
var _player_draw_start := 0
var _player_draw_ms := 0
var _player_surfaces := 0
var _swim_tick := -1
var _first_lift := 0.0
var _first_height := -INF
var _first_wet := false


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


func _before_draw() -> void:
	if paused and _stage == _player_stage:
		_player_draw_start = Time.get_ticks_msec()
		_player_surfaces = _counts()[1]
	if not paused and not root.disable_3d and _frames < 5:
		_start_draw = Time.get_ticks_msec()
		_pipelines = _counts()


func _after_draw() -> void:
	if _player_draw_start:
		_player_draw_ms = Time.get_ticks_msec() - _player_draw_start
		_player_surfaces = _counts()[1] - _player_surfaces
		_player_draw_start = 0
	if not _start_draw:
		return
	var end := Time.get_ticks_msec()
	if not _frames:
		_first_draw = end
	else:
		_intervals.append(end - _previous_draw)
	_previous_draw = end
	var changes := _counts()
	for i in changes.size():
		changes[i] -= _pipelines[i]
	print("LOAD frame=", _frames, " pre_ms=", _start_draw - _choice, " draw_ms=", end - _start_draw,
			" cpu_ms=", RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()),
			" gpu_ms=", RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()),
			" pipelines=", changes)
	_frames += 1
	_start_draw = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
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
		print("LOAD direct start_ms=", _choice, " build_ms=", built - _choice,
				" pipelines_before=", initial, " pipelines_built=", built_counts)
		for frame in 6:
			await RenderingServer.frame_post_draw
		print("LOAD direct first_ms=", _first_draw, " post_build_ms=", _first_draw - built)
		unload_current_scene()
		for frame in 6:
			await process_frame
		print("PASS_world_load=direct" if _frames == 5 else "FAIL_world_load=direct")
		quit(0 if _frames == 5 else 1)
		return
	if args.size() != 2 or args[1] not in ["cold", "warm", "repair", "settlement"] or DisplayServer.get_name() == "headless":
		quit(1)
		return
	var directory := args[0].path_join("world_load_test")
	var fresh := args[1] == "cold"
	var remote := args[1] == "settlement"
	if fresh and DirAccess.make_dir_absolute(directory) != OK:
		quit(1)
		return
	seed(2485)
	var entry := Entry.instantiate()
	var island := entry.get_node("Islet")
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
	var menu: Control = scheduler.menu
	preload("res://scripts/gen/load_times.gd").enabled = true
	scheduler.phase_started.connect(_phase_started)
	_measure()
	print("LOAD title_ms=", title, " latest=", menu.latest)
	if fresh:
		menu.show_page(menu.Page.NEW)
		menu._select(0)
	elif menu.latest == 0:
		menu._load(0)
	else:
		quit(1)
		return
	_choice = scheduler.selection_ms
	if not fresh and not remote:
		physics_frame.connect(_swim_start.bind(island))
	for i in 600:
		if not paused:
			break
		await process_frame
	if paused or not island.course or not island.valley_region:
		push_error("World handoff failed")
		quit(1)
		return
	var water: Node = island.water_load
	var field: RefCounted = island.pcg_plan.valley.field
	var journal: CanvasLayer = island.course.get_node("SurvivalJournal")
	var elapsed: int = journal.handoff_ms - scheduler.selection_ms
	if _gaps.size() != scheduler.stages or _player_stage < 1 or scheduler.warm_ms < 0:
		push_error("Missing stage timings or player surface warmup")
		quit(1)
		return
	var total := 0
	var longest := 0
	for gap in _gaps:
		total += gap
		longest = maxi(longest, gap)
	print("LOAD profile warm_ms=", scheduler.warm_ms, " gaps_ms=", total / 1000.0,
			" longest_stage=", _gaps.find(longest) + 1, " max_ms=", longest / 1000.0,
			" player_stage=", _player_stage, " player_ms=", _gaps[_player_stage - 1] / 1000.0,
			" player_draw_ms=", _player_draw_ms,
			" player_surfaces=", _player_surfaces)
	var regions := island.get_node("OceanRegions")
	var capital: RefCounted = island.course.colony.kingdom.static_cache
	var recipe_hit: bool = island.course.colony.kingdom.recipe_hit
	print("LOAD recipe_hit=", recipe_hit)
	if recipe_hit != (not fresh) or not scheduler._jobs.is_empty():
		push_error("Missing capital recipe reuse or unfinished region job")
		quit(1)
		return
	print("LOAD capital_draw=", capital.batch_hit, " capital_collision=", capital.collision_hit,
			" landmarks_deferred=", scheduler.deferred_landmarks, " pending=", scheduler._landmarks.size())
	if capital.batch_hit != (not fresh) or capital.collision_hit != (not fresh) or not scheduler.deferred_landmarks:
		push_error("Capital cache or landmark scheduling mismatch")
		quit(1)
		return
	var hero := island.course.get_node("Hero1") as Node3D
	var ticket: RefCounted = hero.presentation
	var worker := island.course.get_node("DailyLife/Pilgrim0") as Area3D
	print("LOAD origin=", scheduler.landing, " distance=", ticket.distance, " camera=", island.camera.global_position)
	print("LOAD hero_reads=", ticket.reads, " hero_prebuilt=", ticket.reader.preassembled,
			" hero_worker_ms=", ticket.reader.elapsed_ms, " hero_main_ms=", ticket.mount_ms,
			" attach=", ticket.attach_ms, " detail=", ticket.detail_ms,
			" water_loaded=", regions.districts.size(), " water_pending=", regions._pending.size())
	if not worker or worker.rig.character != hero or not worker.collision_layer \
			or regions._pending.is_empty() or not regions.districts.is_empty() \
			or ((fresh or remote) and (ticket.reads or ticket.visual or ResourceLoader.has_cached("res://scripts/hero1.gd"))) \
			or (not fresh and not remote and (ticket.reads != 1 or not _ready_hero(hero))):
		push_error("Unexpected pilgrim residency, missing gameplay anchor or early offshore sample")
		quit(1)
		return
	print("LOAD ", args[1], " choice_ms=", elapsed, " stages=", scheduler.stages,
			" relief_hit=", field.cache_hit, " bed_hit=", water.cache_hit, " bed_ms=", water._job.elapsed_ms,
			" first_cell=", scheduler.first_cell, " landing=", scheduler.landing,
			" queued=", scheduler._queued.size())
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
	if journal.choosing or journal.slot.recovered != (args[1] == "repair") \
			or (not remote and scheduler.first_cell != Vector2i(6, 1)) or scheduler.stages < 10 or scheduler._queued.is_empty() \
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
		print("LOAD support_frame=", water.support_frame, " valid=", water.support_valid,
				" depth=", water.support_depth, " check_frame=", Engine.get_physics_frames(),
				" wet=", sea.contacts.wet, " position=", target.body_center(), " lift=", target.water_force.y)
		if not scheduler.landing.is_equal_approx(SWIM) or not sea.contacts.wet or not water.support_valid:
			push_error("Saved destination or water support missing")
			quit(1)
			return
		await physics_frame
		if sea.contacts.target.water_force.y <= 0 or sea.contacts.target.body_center().y < SWIM.y - 0.0001:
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
	print("LOAD playable_frame_ms=", _first_draw - _choice)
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
	var before: int = scheduler.committed
	if not scheduler._landmarks.is_empty():
		var first: Node3D = scheduler._landmarks.keys()[0]
		var camera := root.get_camera_3d()
		var pose := camera.global_transform
		camera.look_at(first.global_position)
		var here := Vector2(pose.origin.x, pose.origin.z)
		scheduler._show_landmarks(here, here)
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
		scheduler._show_landmarks(point, point)
		if scheduler._landmarks.has(place) or place.get_child_count() <= children:
			push_error("Missing landmark visuals after approach")
			quit(1)
			return
	if not mill.has_node("Buildings"):
		push_error("Deferred mill buildings failed to publish")
		quit(1)
		return
	var target: Vector2 = scheduler._queued.keys()[0]
	scheduler._commit_nearby(target, target)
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
	scheduler.set_process(true)
	return true


func _measure() -> void:
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	RenderingServer.frame_pre_draw.connect(_before_draw)
	RenderingServer.frame_post_draw.connect(_after_draw)
