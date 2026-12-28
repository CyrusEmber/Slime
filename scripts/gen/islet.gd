extends "res://scripts/environment/islet_graybox.gd"

const Preset := preload("res://scripts/gen/preset.gd")
const SlimeWaterShader := preload("res://assets/shaders/slime_jelly_water.gdshader")
const GEL_PRIORITY := Material.RENDER_PRIORITY_MIN + 1
const GelSkin := preload("res://scripts/slime_forms/gel_skin.gd")
const FollowCamera = preload("res://scripts/camera/camera_follow.gd")
const RenderRig := preload("res://scripts/render/islet_sunset.gd")
const IslandWeather := preload("res://scripts/environment/island_weather.gd")
const SlimeCargo := preload("res://scripts/slime/slime_cargo.gd")
const ValleyRegion := preload("res://scripts/pcg/valley_region.gd")
const Mainland := preload("res://scripts/pcg/mainland/plan.gd")
const Laboratory := preload("res://scripts/pcg/mainland/nest.gd")

var camera_settings: Dictionary
var camera: Camera3D
var player: SoftBody3D
var cargo: Node3D
var course: Node3D
var restart_pending := false
var _render_settings: Dictionary
var weather_seed_override: Variant
var _environment_settings: Dictionary
var _weather_rig: Node3D
var weather: IslandWeather
var _poi_editor: Control
var _editor_view := {}
var _slime_ssr_enabled := false
var playable := false
# Keep the full assembly available for focused model and streaming checks.
var pilgrim_armor := false
var entry_folder := ""
var world_load: CanvasLayer
var activity := preload("res://scripts/activity/runtime.gd").new()
var pcg_plan: IslandProps.PoiRegions
var valley_region: ValleyRegion
var trial_region := -1
var _chapel_return := {}
var opening := preload("res://scripts/pcg/mainland/opening.gd").new()
@export var weather_preset := ""

func is_pcg_entry() -> bool:
	return scene_file_path == "res://scenes/pcg_test.tscn"


func _ready() -> void:
	activity.attach(self)
	# Scripted checks and trials use direct construction unless a fixture
	# explicitly supplies its own isolated slot directory.
	if playable and trial_region == -1 and DisplayServer.get_name() != "headless":
		if entry_folder.is_empty() and not get_tree().get_script() and OS.get_environment("SLIME_AUTOMATION") != "1":
			entry_folder = "user://"
		if not entry_folder.is_empty():
			world_load = preload("res://scripts/gen/world_load.gd").new()
			world_load.name = "WorldLoad"
			world_load.activity = activity
			add_child(world_load)
			world_load.open(entry_folder)
			await world_load.chosen
			_slime_ssr_enabled = preload("res://scripts/render/game_graphics.gd").saved_slime_ssr()
			world_load.warm_player(_gel_shader())
			await world_load.phase()
	_load_settings()
	var environment := _environment_settings
	if not pcg_plan:
		playable = playable or get_tree().current_scene == self
		pcg_plan = IslandProps.PoiRegions.new()
		if not pcg_plan.read_file(IslandProps.PoiRegions.WORLD):
			push_error("Cannot load the kingdom world")
			get_tree().quit(1)
			return
		if playable:
			var draft := pcg_plan.draft()
			draft.valley.mode = "mainland"
			if not pcg_plan.parse(draft):
				push_error("Cannot load the laboratory mainland")
				get_tree().quit(1)
				return
	if pcg_plan.valley:
		var mainland := pcg_plan.valley.mainland
		if mainland and is_pcg_entry():
			pcg_plan.capital_island = true
		if mainland and not mainland.resolve_provider(pcg_plan.valley.terrain_seed):
			push_error(mainland.error)
			get_tree().quit(1)
			return
		if world_load:
			world_load.prepare(pcg_plan.valley, environment.water.level)
		else:
			pcg_plan.valley.prepare(environment.water.level, build_cache.folder if build_cache else "")
	var layout := {}
	if playable:
		if DisplayServer.get_name() != "headless":
			preload("res://data/GameAudio.tres").load_mix()
		_create_course(environment)
		if not course.prepare_survival(build_cache.actors if build_cache else null):
			return
		layout = course.survival_layout()
		if world_load:
			world_load.prepare_pickups(course.catalog)
	if world_load:
		await world_load.join_terrain()
		await world_load.phase()
	var regions: Node3D
	if playable and RenderingServer.get_rendering_device():
		regions = preload("res://scripts/gen/ocean_regions.gd").new()
		regions.name = "OceanRegions"
		add_child(regions)
		regions.build_river(environment.water.level)
		water_load = preload("res://scripts/gen/water_load.gd").new()
		water_load.name = "WaterLoad"
		add_child(water_load)
		if world_load:
			water_load.cache_folder = world_load.cache_folder
			layout.scheduler = world_load
	if not await build_environment(environment, layout):
		if pcg_plan.valley and pcg_plan.valley.mainland and not pcg_plan.valley.mainland.error.is_empty():
			push_error(pcg_plan.valley.mainland.error)
		get_tree().quit(1)
		return
	_start_rig(environment)
	if world_load:
		await world_load.phase()
	if playable:
		camera = FollowCamera.new()
		if RenderingServer.get_rendering_device():
			# Crest Main and Wakes sample the meniscus at this near plane.
			camera.near = 0.3
		camera.configure_play()
		add_child(camera)
		camera.make_current()
		var spawn := Vector3.INF
		for site in pcg_plan.buildings:
			if site.get("full_size", false):
				var point := Vector2(0, 14.5)
				if pcg_plan.valley:
					# Face the gate from the sign at the fork in the road.
					point.y = IslandProps.Kingdom.Surface.WAYPOST.y
				spawn = site.center + Vector3(point.x, IslandProps.Kingdom.Surface.LIFT + 0.85, point.y)
				break
		var focus := Vector3.INF
		if pcg_plan.valley and pcg_plan.valley.routes.access.has(trial_region):
			var at: Vector2 = pcg_plan.valley.routes.access[trial_region]
			spawn = Vector3(at.x, height_at(at.x, at.y) + 0.85, at.y)
			if is_chapel_trial():
				for lot in pcg_plan.valley.mainland.lots:
					if lot.id == trial_region:
						focus = lot.frame.origin
						break
			for site in pcg_plan.valley.sites:
				if site.id == trial_region:
					focus = site.origin
					if site.kind != "ruins":
						focus += Vector3(0, 0, 8) if site.kind == "harbour" else Vector3(-7, 0, -5)
					break
		elif pcg_plan.valley and pcg_plan.valley.mainland:
			var nest: Transform3D = pcg_plan.valley.mainland.cave.frame
			spawn = nest * Laboratory.VESSEL
			spawn.y = height_at(spawn.x, spawn.z) + 0.85
			focus = nest * Vector3(0, 0, -15)
		if world_load:
			world_load.origin(spawn)
			await world_load.publish_pickups()
		await course.start(camera, true, spawn)
		if world_load:
			# Overlap nearby reads with the capital. The journal rechecks the actual slot.
			world_load.models.update(world_load.landing, world_load.landing, null, world_load._frame_deadline())
		if is_chapel_trial():
			course.player_state.water_learned = true
		if focus.is_finite():
			camera.arrive(spawn, focus)
			if trial_region == -1 and pcg_plan.valley.mainland:
				camera.face_exit()
				camera.frame_opening(spawn)
				var room: Transform3D = pcg_plan.valley.mainland.cave.frame
				room.origin.y = pcg_plan.valley.field.water_level + 0.26 + Laboratory.FLOOR
				course.colony.setup_first_fire(room, camera)
				course.player_state.spawned.connect(_face_exit.bind(spawn, focus))
		course.player_state.form_changed.connect(_bind_slime_ssr)
		_bind_slime_ssr(course.player_state.form_id, course.player_state.body)
		course.get_node("CourseAudio").start_music()
		if trial_region == -1 and pcg_plan.valley and pcg_plan.valley.mainland:
			opening.arm(course.get_node("CourseAudio/Music"))
			course.resources.injured.connect(camera.take_over_vista)
		_spawn_driftwood(environment)
	else:
		camera = Camera3D.new()
		add_child(camera)
		camera.make_current()
		aim_camera(camera_settings["shots"][0])
		var layer := CanvasLayer.new()
		layer.name = "RegionEditor"
		add_child(layer)
		_poi_editor = preload("res://scripts/debug/poi_editor.gd").new()
		layer.add_child(_poi_editor)
		_poi_editor.setup(self)
	_track_weather(environment)
	if playable:
		if world_load:
			await world_load.phase()
		for site in pcg_plan.buildings:
			if site.kind == "kingdom":
				var city := IslandProps.Kingdom.new()
				city.name = "Kingdom%d" % site.region_id
				if world_load and site.full_size:
					city.prepared = await world_load.take_capital(site)
				elif build_cache and site.full_size:
					const Capital := preload("res://scripts/gen/capital_recipe.gd")
					var recipe: Capital
					if build_cache.take_capital.is_valid():
						recipe = build_cache.take_capital.call(site)
					if not recipe:
						recipe = Capital.new()
						recipe.prepare(Capital.Commoners.new(), build_cache.folder, site.seed,
								site.get("courtyard", false), _bridge_drop(site))
					city.prepared = recipe
					city.static_cache = preload("res://scripts/gen/kingdom_cache.gd").new(build_cache.folder, site.seed)
					recipe.kit.static_cache = city.static_cache
				add_child(city)
				city.build_site(site, _material_library, weather.state, true)
				if site.full_size:
					course.colony.kingdom = city
					city.open_depths(course.resources, course.kiln_settings())
					course.colony.kingdom_bounds = site.bounds
				course.settlement_cover.append_array(city.weather_cover)
		if world_load:
			await world_load.phase()
		await sync_valley()
	weather.setup(self, _weather_rig, _render_settings)
	if playable and trial_region == -1 and pcg_plan.valley and pcg_plan.valley.mainland:
		# The initial crawl takes about 20 seconds at 1 game minute per second.
		weather.set_day_minute(17 * 60 + 40)
		if pcg_plan.valley.mainland.hinterland:
			var dragon := preload("res://scripts/environment/mainland_dragon.gd").new()
			add_child(dragon)
			dragon.setup(pcg_plan.valley, course)
	if playable:
		var ripples = _weather_rig.setup_wet_player(self)
		if RenderingServer.get_rendering_device():
			var contacts := preload("res://scripts/environment/surface_contacts.gd").new()
			contacts.name = "SurfaceContacts"
			contacts.bind(_material_library, ripples)
			add_child(contacts)
		if water_load:
			water_load.publish_if_finished()
		if world_load:
			await world_load.phase()
			course.enable_journal(entry_folder, world_load)
	else:
		_poi_editor._refresh()
		if get_tree().current_scene == self or get_tree().current_scene == get_parent():
			_poi_editor.toggle()
			if not _editor_view.is_empty():
				_poi_editor.restore_view(_editor_view)
				_editor_view = {}


## Only returning to the original vessel resets the view. Preserve the
## current clock, resonance state, alternate checkpoints and GM arrivals.
func _face_exit(at: Vector3, vessel: Vector3, focus: Vector3) -> void:
	if at.is_equal_approx(vessel):
		camera.arrive(at, focus)
		camera.face_exit()


## Preserve the eager sampler's island/valley boundary. Only cache the pristine
## bed, before the scene stamps its own reefs into the texture.
func bed_image(size: Vector2) -> Image:
	if not build_cache:
		return super(size)
	build_cache.bed_hit = false
	if not pcg_plan or not pcg_plan.valley or not pcg_plan.valley.field \
			or bed_center().y + size.y * 0.5 >= Mainland.Hinterland.START:
		return super(size)
	var field := pcg_plan.valley.field
	var key := [size, _island_scale, _stretch, _terrace, field.heights]
	if build_cache.bed_inputs == key:
		build_cache.bed_hit = true
		var side := roundi(size.x / 0.125)
		return Image.create_from_data(side, side, false, Image.FORMAT_RF, build_cache.bed_pixels)
	var job := preload("res://scripts/gen/water_load.gd").BedJob.new()
	job.stretch = _stretch
	job.terrace = _terrace
	job.island_scale = _island_scale
	job.field = field
	job.extent = size
	var image := job.sample_strips()
	build_cache.bed_inputs = key.duplicate(true)
	build_cache.bed_pixels = image.get_data()
	return image


func height_at(x: float, z: float) -> float:
	var island := super.height_at(x, z)
	if z >= Mainland.Hinterland.START and pcg_plan and pcg_plan.valley:
		var land := pcg_plan.valley.mainland
		if land and land.hinterland:
			return land.hinterland.height(Vector2(x, z))
	if x < -32 and z >= 0 and pcg_plan and pcg_plan.valley and pcg_plan.valley.field:
		var point := Vector2(x, z)
		var field := pcg_plan.valley.field
		if field.RECT.has_point(point):
			# Height outside the last ring is a sentinel, not a second floor.
			var h := field.height(point)
			return h if island <= bed_floor() else maxf(island, h)
	return island


func _physics_process(delta: float) -> void:
	if playable and is_chapel_trial() and Input.is_action_just_pressed("switch_form"):
		var player_state = course.player_state
		player_state.pending_form = "water" if player_state.form_id == "primitive" else "primitive"
	if not playable or trial_region != -1 or not opening.layer or (opening.responded and not opening.music):
		return
	var state = course.player_state
	if state.form_id not in ["primitive", "water"] or not is_instance_valid(state.body):
		return
	if opening.music:
		opening.departure(camera, state.body, delta)
	if opening.responded:
		return
	var material: ShaderMaterial = state.body.body_surface_material()
	var core: Variant = material.get_shader_parameter("cargo_sphere")
	if core is Vector4:
		opening.observe(camera, state.body, core)


func sync_landmarks(world: RefCounted) -> bool:
	if not opening.sync(self, world, _material_library, weather.state, playable):
		return false
	if is_instance_valid(_weather_rig):
		_bind_sun(world)
	return true


func _bind_sun(world: RefCounted) -> void:
	var west := Vector3.FORWARD
	if world and world.mainland and not world.mainland.cave.is_empty():
		west = -world.mainland.cave.frame.basis.z
	_weather_rig.set_ember(opening.layer, west)


func sync_valley(plan: IslandProps.PoiRegions = pcg_plan) -> void:
	if not sync_landmarks(plan.valley):
		push_error("mainland seed=%d site=landmarks: rebuild rejected" % plan.valley.terrain_seed)
		get_tree().quit(1)
		return
	if not plan.valley:
		if is_instance_valid(valley_region):
			valley_region.free()
			valley_region = null
		return
	if not is_instance_valid(valley_region):
		valley_region = ValleyRegion.new()
		valley_region.name = "Valley"
		add_child(valley_region)
	await valley_region.sync(plan, playable, world_load)


func _load_settings() -> void:
	_render_settings = JSON.parse_string(FileAccess.get_file_as_string("res://data/render.json"))
	if weather_seed_override != null:
		_render_settings.weather_seed = weather_seed_override
	_environment_settings = JSON.parse_string(
			FileAccess.get_file_as_string("res://data/environment.json"))
	camera_settings = _render_settings["camera"]
	if weather_preset.is_empty():
		weather_preset = str(_render_settings.get("weather", "sunset"))
	if IslandWeather.WeatherState.resolve(_render_settings, weather_preset).is_empty():
		push_warning("Unknown weather preset '%s'. Using sunset." % weather_preset)
		weather_preset = "sunset"
	get_node("/root/WetnessState").apply_initial(_environment_settings.get("weather"))


func _create_course(environment: Dictionary) -> void:
	course = preload("res://scripts/gen/island_course.gd").new()
	course.name = "WestTerrace"
	course.configure(environment.west, environment.water, _gel_shader())
	if pcg_plan and pcg_plan.valley:
		course._water["valley_area"] = pcg_plan.valley.BOUNDS
	add_child(course)


func _start_rig(environment: Dictionary) -> void:
	var look := RenderRig.weather_profile(_render_settings, weather_preset)
	var rain: Dictionary = environment["water"].get("rain", {})
	_weather_rig = RenderRig.new()
	_weather_rig.activity = activity
	_weather_rig.name = "WeatherRig"
	add_child(_weather_rig)
	_weather_rig.configure(look, playable, float(rain.get("streak_speed", 1.0)))


func _track_weather(environment: Dictionary) -> void:
	camera.cull_mask &= ~IslandProps.SHORE_MASK
	_weather_rig.track_camera(camera, float(environment["water"]["level"]))
	if pcg_plan:
		_bind_sun(pcg_plan.valley)
	weather = IslandWeather.new()
	weather.name = "IslandWeather"
	add_child(weather)


func set_weather(preset: String, seconds := 0.0) -> void:
	weather.change({}, seconds, preset)


func adjust_weather(fields: Dictionary, seconds := 0.0) -> bool:
	return weather.change(fields, seconds)


func strike_weather(point: Vector3) -> void:
	weather.strike(point)


static func create_player_slime() -> SoftBody3D:
	var slime := Preset.build("tunable_slime") as SoftBody3D
	slime.water_enabled = true
	slime.surface_grounding = false
	slime.linear_stiffness = 0.5
	slime.damping_coefficient = 0.05
	var material := slime.get_surface_override_material(0) as ShaderMaterial
	var base_color: Color = material.get_shader_parameter("base_color")
	material.shader = SlimeWaterShader
	material.render_priority = GEL_PRIORITY
	material.set_shader_parameter("base_color", base_color)
	return slime


func respawn_slime(at: Vector3, density: float, water_level: float) -> SoftBody3D:
	if is_instance_valid(player):
		player.free()
	var slime := create_player_slime()
	slime.get_surface_override_material(0).set_shader_parameter("slime_ssr_enabled", 1.0 if _slime_ssr_enabled else 0.0)
	slime.position = at
	slime.relative_density = density
	# Ignore the first local-to-world point transition, as on form spawn.
	slime.set_spawn_velocity(Vector3.ZERO)
	add_child(slime)
	player = slime
	if cargo != null:
		cargo.attach_player(slime, at)
	var ripples := get_node_or_null("Ripples")
	if ripples != null:
		ripples.track_player(slime, water_level)
	if camera is FollowCamera:
		camera.retarget(slime, at)
	return slime


func set_slime_ssr(enabled: bool) -> void:
	_slime_ssr_enabled = enabled
	if course and course.player_state:
		_bind_slime_ssr(course.player_state.form_id, course.player_state.body)
	if is_instance_valid(player):
		player.get_surface_override_material(0).set_shader_parameter("slime_ssr_enabled", float(enabled))


func _gel_shader() -> Shader:
	return GelSkin.REFLECTIVE if _slime_ssr_enabled else GelSkin.BODY


func _bind_slime_ssr(id: String, body: Node3D) -> void:
	var skin: MeshInstance3D
	if id in ["primitive", "water"] and is_instance_valid(body):
		var material: ShaderMaterial = body.body_surface_material()
		var selected := _gel_shader()
		if world_load:
			world_load.note_variant(selected)
		if material.shader != selected:
			# Retain live skin, cargo, impact and weather uniforms on the same material.
			material.shader = selected
		material.set_shader_parameter("slime_ssr_enabled", float(_slime_ssr_enabled))
		# The custom Forward+ renderer publishes this priority before Crest.
		material.render_priority = GEL_PRIORITY if _slime_ssr_enabled else 0
		if _slime_ssr_enabled:
			skin = body.get_node_or_null("GelSkin")
	if is_instance_valid(_weather_rig):
		_weather_rig.shadow_subject = body
		_weather_rig.track_gel(skin)


func _spawn_driftwood(environment: Dictionary) -> void:
	if not environment.has("driftwood_xz"):
		return
	var pos2: Array = environment["driftwood_xz"]
	var log := preload("res://scripts/environment/driftwood.gd").new()
	log.name = "Driftwood"
	add_child(log)
	var field := get_node_or_null("Ripples")
	var water: Dictionary = environment.get("water", {})
	var driftwood_cfg: Dictionary = environment.get("driftwood", {})
	var anchor := scale_point(Vector2(float(pos2[0]), float(pos2[1])))
	var outward := ORIGIN.direction_to(anchor)
	if outward == Vector2.ZERO:
		outward = Vector2.RIGHT
	# The configured shore anchor can be dry. Check the landward end as
	# well as the centre so the generated cylinder clears the sloping bed.
	for step in 128:
		var shore_end := anchor - outward * log.LENGTH * 0.5
		if height_at(shore_end.x, shore_end.y) < float(water["level"]) - 2.0 * log.RADIUS:
			log.setup(anchor, water, field, driftwood_cfg)
			return
		anchor += outward * log.RADIUS
	log.queue_free()
	push_error("Could not find water deep enough for the driftwood near its anchor.")

func _unhandled_input(event: InputEvent) -> void:
	if preload("res://scripts/core/player_bindings.gd").pressed(event, &"region_editor"):
		get_viewport().set_input_as_handled()
		if playable:
			open_region_editor()
		else:
			_poi_editor.start_play()
		return
	if not playable and event is InputEventKey and event.pressed and not event.echo:
		if _poi_editor.handle_key(event.keycode):
			get_viewport().set_input_as_handled()
			return
		var views := ["hero", "beach_props", "palm_detail", "shore_side"]
		var index: int = preload("res://scripts/core/player_bindings.gd").active.region_views.find(event.keycode)
		for shot: Dictionary in camera_settings.shots:
			if index >= 0 and index < views.size() and shot.name == views[index]:
				aim_camera(shot)
				get_viewport().set_input_as_handled()
				return
	if not playable and event.is_action_pressed("reset_playground"):
		get_viewport().set_input_as_handled()
		_restart()

func open_region_editor() -> void:
	switch_pcg(pcg_plan, false, -1, _editor_view)


func is_chapel_trial() -> bool:
	return trial_region == Mainland.trial_id("chapel")


func toggle_chapel_trial() -> void:
	if is_chapel_trial() and not _chapel_return.is_empty():
		switch_pcg(_chapel_return.plan, true, _chapel_return.region, _editor_view)
		return
	# Custom islands can lack a capital or a valid mainland lot. Validate before
	# switching, and use the shipped kingdom for those layouts.
	var plan := IslandProps.PoiRegions.new()
	if not _prepare_chapel(plan, pcg_plan):
		var fallback := IslandProps.PoiRegions.new()
		if not fallback.read_file(IslandProps.PoiRegions.WORLD) or not _prepare_chapel(plan, fallback):
			push_error("Invalid chapel trial plan")
			return
	switch_pcg(plan, true, Mainland.trial_id("chapel"), _editor_view)


func _prepare_chapel(plan: IslandProps.PoiRegions, source: IslandProps.PoiRegions) -> bool:
	if not source.valley:
		return false
	var draft := source.draft()
	draft.valley.mode = "mainland"
	return plan.parse(draft) and generate_plan(plan, _environment_settings.water.level)


func switch_pcg(plan: IslandProps.PoiRegions, play: bool, trial := -1, view := {}) -> void:
	if restart_pending or (trial != -1 and is_pcg_entry()):
		return
	if playable and course.has_node("SurvivalJournal"):
		var journal := course.get_node("SurvivalJournal")
		if journal.choosing:
			return
		if not journal.save():
			course.colony._notify("Autosave failed. Open the journal with {key.journal_toggle} to retry.", 6.0)
			return
	restart_pending = true
	_switch_pcg.call_deferred(plan, play, trial, view)


func _switch_pcg(plan: IslandProps.PoiRegions, play: bool, trial: int, view: Dictionary) -> void:
	var scene := get_tree().current_scene
	var next := (load(scene.scene_file_path) as PackedScene).instantiate()
	var island := next.get_node(scene.get_path_to(self))
	island.pcg_plan = plan
	island.playable = play
	island.trial_region = trial
	if island.is_chapel_trial():
		island._chapel_return = _chapel_return if is_chapel_trial() else {
				"plan": pcg_plan, "region": trial_region}
	island._editor_view = view
	get_node("/root/WetnessState").set_wetness(0.0)
	if get_tree().change_scene_to_node(next) != OK:
		next.free()
		restart_pending = false
		push_error("Could not switch PCG scene")


func _restart() -> void:
	if restart_pending or not get_tree().current_scene:
		return
	if playable:
		switch_pcg(pcg_plan, true, trial_region, _editor_view)
		return
	restart_pending = true
	weather.set_physics_process(false)
	get_node("/root/WetnessState").set_wetness(0.0)
	get_tree().reload_current_scene.call_deferred()

func aim_camera(shot: Dictionary) -> void:
	var point: Array = shot["target_xz"]
	var at := scale_point(Vector2(point[0], point[1]))
	var target := Vector3(at.x, height_at(at.x, at.y) + float(shot.get("target_height_m", 0.35)), at.y)
	var pitch := deg_to_rad(float(shot.get("pitch_deg", camera_settings["pitch_deg"])))
	camera.fov = camera_settings["fov_deg"]
	var direction := Vector3(0, sin(pitch), cos(pitch)).rotated(Vector3.UP, deg_to_rad(float(shot.get("yaw_deg", 0))))
	var distance := float(shot.get("distance_m", camera_settings["distance_m"]))
	if shot.get("name") == "islet_overview":
		distance *= _island_scale
	camera.look_at_from_position(target + direction * distance, target)
