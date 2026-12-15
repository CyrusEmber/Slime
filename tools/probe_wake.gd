extends SceneTree

## Records visible ripple behaviour using the runtime field and emitters.
const ISLET := preload("res://scenes/pcg_test.tscn")
const DRIFTWOOD := preload("res://scripts/environment/driftwood.gd")
const SpinFan := preload("res://scripts/environment/water_spin.gd")
const FRAME := Vector2i(1280, 720)
const STEP := 1.0 / 60.0
const WAKE_START := Vector2(2.10, -2.32)
const WAKE_VELOCITY := Vector2(0.6, 0.0)
const SHORE_POINT := Vector2(2.35, -1.25)
const ENTRY_POINT := Vector2(3.25, -2.25)
const REVIEW_POINT := Vector2(3.70, -2.70)
const OPEN_WATER := Vector2(5.70, -7.50)
const ENTRY_REVIEW_TICKS := [1, 3, 6, 10, 16, 24, 33, 36, 48, 60]
const CONTACT_REVIEW_TICKS := [0, 3, 6, 10, 16, 24, 36]
const REPLAY_END_TICK := 36

var _view: SubViewport
var _scene: Node3D
var _field: Node
var _surface: ShaderMaterial
var _directory: String
var _failed := false
var _replay := false
var _metrics := {}


func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	if (
			args.is_empty() or args.size() > 2 or not args[0].is_valid_filename()
			or args[0] in [".", ".."]
			or (args.size() == 2 and args[1] not in ["impact", "impact-replay", "contact", "directional", "steering", "waterline", "swell", "cruise", "coast", "dense", "release", "horizon", "sunset", "spin", "roll", "hull", "shelf", "river"])
	):
		push_error("Supply a fresh label and optionally impact, impact-replay, contact, directional, steering, waterline, swell, cruise, coast, dense, release, horizon, sunset, spin, roll, hull, shelf or river.")
		quit(1)
		return
	_replay = args.size() == 2 and args[1] == "impact-replay"
	_directory = ProjectSettings.globalize_path("res://screenshots/islet/" + args[0])
	if DirAccess.dir_exists_absolute(_directory) or DirAccess.make_dir_recursive_absolute(_directory) != OK:
		push_error("Could not create a fresh capture directory.")
		quit(1)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_view = SubViewport.new()
	_view.size = FRAME
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	_scene = ISLET.instantiate()
	_scene.set("force_ripples", true)
	_view.add_child(_scene)
	_field = _scene.get_node("Ripples")
	_field.set_process(false)
	if OS.get_environment("SLIME_PLAY_WATER_REVIEW") == "1":
		_field.spray_enabled = false
		_metrics.gameplay_spray = false
	var water: MeshInstance3D = _scene.get_node("Water")
	water.get_child(0).set("animate", false)
	_surface = water.material_override
	var sea = water.get_node("Sea")
	if sea.profile != null:
		for frame in 12:
			await RenderingServer.frame_post_draw
			if _surface.get_shader_parameter("ocean_waves") == true:
				break
		if _surface.get_shader_parameter("ocean_waves") != true:
			push_error("FFT did not publish its water textures")
			quit(1)
			return
		_metrics["sea_profile"] = sea.profile.active
	_metrics["ocean_waves"] = _surface.get_shader_parameter("ocean_waves") == true
	_metrics["water_shader"] = _surface.shader.resource_path
	var environment: Dictionary = JSON.parse_string(
			FileAccess.get_file_as_string("res://data/environment.json"))
	var settings: Dictionary = environment["water"]
	var shots: Array = _scene.camera_settings["shots"]
	var seabed: Dictionary = shots.filter(func(shot): return shot["name"] == "seabed_detail")[0]
	var level := float(settings["level"])
	if args.size() == 2:
		_field.set_physics_process(false)
		var site := OPEN_WATER if args[1] in ["dense", "release", "spin", "roll", "hull"] else REVIEW_POINT
		_field.follow(site)
		var focus := Vector3(site.x + 0.18, level + 0.02, site.y)
		var offset := Vector3(0.35, 2.2, 3.6)
		if args[1] == "waterline":
			focus.y = level + 0.07
			offset = Vector3(0.40, 1.06, 3.72)
		if args[1] in ["dense", "release"]:
			focus = Vector3(site.x - 0.2, level + 0.05, site.y)
			offset = Vector3(-1.2, 1.85, 3.25)
		if args[1] == "cruise":
			focus.x += 1.12
			offset *= 1.35
		if args[1] == "coast":
			focus.x += 0.85
			offset = Vector3(0.6, 6.1, 6.5)
		_scene.camera.look_at_from_position(focus + offset, focus)
		if args[1] == "horizon":
			var eye := Vector3(REVIEW_POINT.x + 0.58, level + 0.82, REVIEW_POINT.y + 3.72)
			_scene.camera.look_at_from_position(eye, eye + Vector3(-0.10, -0.10, -1.0))
		elif args[1] == "sunset":
			var sun: Vector3 = _scene.find_children("*", "DirectionalLight3D", true, false)[0].global_basis.z
			var heading := Vector3(sun.x, 0.0, sun.z).normalized()
			var eye := heading * 7.0 + Vector3.UP * (level + 0.65)
			var aim := heading.rotated(Vector3.UP, -0.08) + Vector3.DOWN * 0.14
			_scene.camera.look_at_from_position(eye, eye + aim)
			var direction: Vector3 = -_scene.camera.global_basis.z
			_metrics["camera_direction"] = [direction.x, direction.y, direction.z]
		_scene.camera.fov = 25.0 if args[1] in ["waterline", "horizon", "sunset"] else 34.0
		_metrics["frame_px"] = [FRAME.x, FRAME.y]
		var camera_position: Vector3 = _scene.camera.global_position
		_metrics["camera_position_m"] = [camera_position.x, camera_position.y, camera_position.z]
		_metrics["camera_fov_deg"] = _scene.camera.fov
		var plane := water.mesh as PlaneMesh
		if OS.get_environment("SLIME_FINE_GRID") == "1":
			plane.subdivide_width = 639
			plane.subdivide_depth = 639
		_metrics["water_grid_spacing_m"] = plane.size.x / (plane.subdivide_width + 1)
		if _replay:
			var aim: Vector3 = _scene.camera.global_basis.z
			_metrics["capture_mode"] = "impact-replay"
			_metrics["camera_direction"] = [-aim.x, -aim.y, -aim.z]
			_metrics["water_phase"] = _surface.get_shader_parameter("water_phase")
		if args[1] == "swell":
			await _swell_review(settings, seabed, shots)
		elif args[1] in ["horizon", "sunset"]:
			if args[1] == "sunset":
				for i in 6:
					await RenderingServer.frame_post_draw
				_metrics["phase_start"] = 1.75
				_metrics["phase_step"] = 3 * STEP
				if not _surface.get_shader_parameter("planar_enabled"):
					push_error("Sunset capture requires the planar reflection.")
					_failed = true
			for tick in range(0, 121, 3):
				await _capture_phase(1.75 + tick * STEP)
				var frame := _view.get_texture().get_image()
				var path := _directory.path_join("%s_%03d.jpg" % [args[1], tick])
				if args[1] == "sunset" and tick == 0:
					if frame.save_png(_directory.path_join("sunset.png")) != OK:
						_failed = true
				if frame.save_jpg(path, 0.97) != OK:
					_failed = true
		elif args[1] == "river":
			await _river_review(sea)
		elif args[1] == "shelf":
			await _shelf_review(sea)
		elif args[1] == "hull":
			await _hull_review(settings, sea)
		elif args[1] == "release":
			var form := preload("res://scripts/slime_forms/water.gd").new()
			var profile := preload("res://scripts/slime_forms/profile.gd").load_form("water")
			settings["slime_shader"] = "res://assets/shaders/slime_jelly_water.gdshader"
			form.setup(profile, Vector3(OPEN_WATER.x - 2.0, level - 0.4, OPEN_WATER.y),
					Vector3.ZERO, 1.0, settings)
			_scene.add_child(form)
			_field.track_player(form.get_node("Slime"), level)
			await _steering_review("release", level)
			form.free()
		elif args[1] in ["cruise", "dense"]:
			await _steering_review(args[1], level)
		elif args[1] == "spin":
			for action: String in ["glide", "swim_spin", "swim_roll", "spin"]:
				await _steering_review(action, level)
		elif args[1] == "roll":
			for action: String in ["swim_forward", "swim_roll", "swim_side", "rock"]:
				await _steering_review(action, level)
		elif args[1] == "coast":
			await _steering_review("stop", level, true)
		elif args[1] == "waterline":
			await _steering_review("stop", level)
		elif args[1] == "steering":
			for action: String in ["stop", "turn", "arc", "tap", "reverse"]:
				await _steering_review(action, level)
		elif args[1] == "directional":
			await _entry_review("oblique", level, 2.4)
			await _contact_review("side_jump", level, true, 1.8)
			await _push_review(level)
		elif args[1] == "contact":
			await _contact_review("entry", level, false)
			await _contact_review("exit", level, true)
		else:
			await _entry_review("vertical", level, 0.0)
			await _entry_review("oblique", level, 2.4)
	else:
		_scene.aim_camera(seabed)
		await _wake(settings, environment["driftwood"])
		await _entry(level)
		await _rain()
		await _shoreline(level)
	var output := FileAccess.open(_directory.path_join("metrics.json"), FileAccess.WRITE)
	if output == null:
		quit(1)
		return
	output.store_string(JSON.stringify(_metrics, "  "))
	quit(1 if _failed else 0)


func _river_review(sea: Node) -> void:
	sea.profile.select("River", 0.0, true)
	_metrics.sea_profile = "River"
	_field.set_rain(0.0)
	var at: Vector2 = _scene.HEADLANDS[0]
	_field.follow(at)
	var aim := Vector3(at.x, 0, at.y)
	_scene.camera.look_at_from_position(aim + Vector3(0.0, 6.0, 1.5), aim)
	for tick in 180:
		await physics_frame
		_field.step(STEP)
	await RenderingServer.frame_post_draw
	var state: Image = _field._flow.texture.get_image()
	var bed: Image = _surface.get_shader_parameter("bed_height").get_image()
	var dry := 0
	var blocked := 0.0
	var lateral := 0.0
	var forward := 0.0
	var cell: float = _field._flow._cell
	var extent: float = _surface.get_shader_parameter("water_extent")
	for j in range(96, 160):
		for i in range(96, 160):
			var pos: Vector2 = _field._flow.tile_origin + (Vector2(i, j) + Vector2.ONE * 0.5) * cell
			var uv := (pos / extent + Vector2.ONE * 0.5) * bed.get_width() - Vector2.ONE * 0.5
			var x := floori(uv.x)
			var y := floori(uv.y)
			var top := lerpf(bed.get_pixel(x, y).r, bed.get_pixel(x+1, y).r, uv.x-x)
			var bottom := lerpf(bed.get_pixel(x, y+1).r, bed.get_pixel(x+1, y+1).r, uv.x-x)
			var depth: float = _field._flow._level - lerpf(top, bottom, uv.y-y)
			var q := state.get_pixel(i, j)
			if depth < 0:
				dry += 1
				blocked = maxf(blocked, absf(q.g) + absf(q.b) + absf(q.a))
			elif depth > 0.08:
				var water := maxf(0.025, minf(depth, _field._flow._depth) + q.r)
				lateral = maxf(lateral, absf(q.b) / water)
				forward = maxf(forward, q.g / water)
	_metrics.river = [dry, blocked, lateral, forward]
	if dry == 0 or blocked > 0.00001 or lateral < 0.01 or forward <= 0.0:
		push_error("Missing current diversion around the dry headland")
		_failed = true
	for mode in [0, 3, 6]:
		_surface.set_shader_parameter("sea_debug", mode)
		_surface.set_shader_parameter("sea_stream", Vector3(0, 0, _field._flow._depth))
		await RenderingServer.frame_post_draw
		if _view.get_texture().get_image().save_png(_directory.path_join("river_%d.png" % mode)) != OK:
			_failed = true


func _shelf_review(sea: Node) -> void:
	_field.set_rain(0.0)
	sea.animate = true
	var at := Vector2(4.5, 2.8)
	var aim := Vector3(at.x, 0.0, at.y)
	_scene.camera.look_at_from_position(aim + Vector3(1.1, 1.65, 3.4), aim)
	var samples := []
	for tick in 420:
		await physics_frame
		_field.follow(at + Vector2(0.25 * sin(tick * STEP) if tick > 180 else 0.0, 0))
		if tick == 240:
			sea.profile.change("wind", 0.1)
		_field.step(STEP)
		if tick % 10 != 0:
			continue
		await RenderingServer.frame_post_draw
		var state: Image = _field._flow.texture.get_image()
		var peak := 0.0
		var volume := 0.0
		var cell: float = _field._flow._cell
		for i in state.get_width():
			var x: float = _field._flow.tile_origin.x + (i + 0.5) * cell
			var y: float = _scene.height_at(x, at.y + 0.5 * cell)
			var excess := state.get_pixel(i, state.get_height() >> 1).r
			if not is_finite(excess):
				_failed = true
			if y > 0.0 and excess > 0.001:
				peak = maxf(peak, y)
				volume += cell * excess
		samples.append([tick, peak, volume])
		if tick % 60 == 0 and _view.get_texture().get_image().save_png(
				_directory.path_join("shelf_%d.png" % tick)) != OK:
			_failed = true
	_metrics.shelf = samples
	_metrics.shore_trial = _field._flow.incident.is_valid()


func _hull_mirror(level: float) -> ShaderMaterial:
	var mirror := ShaderMaterial.new()
	mirror.shader = preload("res://assets/shaders/environment/shore_rock.gdshader")
	mirror.set_shader_parameter("water_clip_y", level)
	return mirror


func _hull_review(settings: Dictionary, sea: Node) -> void:
	var hull := RigidBody3D.new()
	hull.position = Vector3(OPEN_WATER.x - 1.2, settings.level + 0.22, OPEN_WATER.y)
	hull.rotation.z = 0.18
	hull.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	hull.center_of_mass = Vector3(0.09, -0.045, 0)
	hull.linear_velocity = Vector3(1.8, -0.6, 0)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.26, 0.26, 0.58)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	hull.add_child(collider)
	var model := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = shape.size
	model.mesh = box
	_scene._add_mirror_rock(model, _hull_mirror(settings.level))
	hull.add_child(model)
	_scene.add_child(hull)
	var support := preload("res://scripts/environment/rigid_water_body.gd").new()
	support.configure(hull, collider, settings, 0.55, 4.0, _field)
	sea.animate = true
	var swimmer: SoftBody3D
	var track := []
	var passive := OS.get_environment("SLIME_PASSIVE_HULL") == "1"
	_metrics.passive_hull = passive
	if OS.get_environment("SLIME_CROSS_WAKE") == "1":
		_field.spray_enabled = false
		swimmer = _scene.respawn_slime(Vector3(5.0, settings.level - 0.1, OPEN_WATER.y + 3.9), 0.62, settings.level)
	var samples := []
	var contacts := 0
	var ages := []
	for tick in 300:
		await physics_frame
		if swimmer:
			var v: Vector3 = swimmer.body_center()
			if tick < 160:
				swimmer.apply_central_impulse(Vector3.FORWARD * swimmer.total_mass * STEP * 4.4)
			_field._physics_process(STEP)
			if tick % 10 == 0:
				var lift: float = swimmer._comparison._water_lift if swimmer._comparison else 0.0
				track.append([tick, v.x, v.y, v.z, lift, v.distance_to(hull.global_position)])
		support.step(STEP)
		var pos := hull.global_position
		var at := Vector2(pos.x, pos.z)
		_scene.camera.look_at_from_position(Vector3(pos.x + 0.4, 1.5, pos.z + 3.1), Vector3(pos.x, 0, pos.z))
		if swimmer:
			_scene.camera.look_at_from_position(Vector3(6.5, 5.6, -2.5), Vector3(6.5, 0, -7.5))
		if tick == 100:
			hull.apply_impulse(Vector3.DOWN * 0.35, Vector3(-0.5, 0, 0))
		_field.follow(at)
		if not _field._flow.hulls.is_empty():
			contacts += 1
		if passive:
			_field._flow.hulls.clear()
		_field.step(STEP)
		var sample: Dictionary = sea.sample(hull, at, 0.43)
		if sample.valid:
			ages.append(Engine.get_physics_frames() - sample.tick)
		if tick % 10 == 0:
			samples.append([tick, pos.x, pos.y, hull.rotation.z, sample.height, sample.velocity.length()])
		if tick in [30, 105, 299]:
			await RenderingServer.frame_post_draw
			if _view.get_texture().get_image().save_png(_directory.path_join("hull_%d.png" % tick)) != OK:
				_failed = true
	ages.sort()
	_metrics.hull = samples
	if swimmer:
		_metrics.swimmer = track
		if swimmer.body_center().z >= OPEN_WATER.y:
			push_error("Swimmer did not reach the hull track")
			_failed = true
	_metrics.contact_ticks = contacts
	_metrics.query_age_ticks = ages
	if ages.is_empty() or not contacts or not hull.global_transform.is_finite() or hull.global_basis.y.y < 0.0 or not support.submerged_fraction() > 0.0:
		push_error("Missing hull contact, water samples or floating support")
		_failed = true
	hull.free()


func _wake(settings: Dictionary, log_config: Dictionary) -> void:
	var log_body := DRIFTWOOD.new()
	log_body.freeze = true
	log_body.set_physics_process(false)
	_scene.add_child(log_body)
	log_body.setup(WAKE_START, settings, _field, log_config)
	log_body.rotation.y = 0.0
	for frame in 180:
		var at := WAKE_START + WAKE_VELOCITY * (frame * STEP)
		log_body.global_position = Vector3(at.x, float(settings["level"]) - 0.035, at.y)
		log_body.linear_velocity = Vector3(WAKE_VELOCITY.x, 0.0, WAKE_VELOCITY.y)
		log_body.emit_wake(STEP, true)
		_field.follow(at)
		_field.step(STEP)
	_metrics["wake_samples"] = _field._waves.size()
	_failed = _failed or _field._waves.is_empty()
	await _save("seabed_wake")
	_surface.set_shader_parameter("ripple_enabled", false)
	await _save("seabed_control")
	log_body.free()
	_field.step(2.0)


func _entry(level: float) -> void:
	var at := Vector3(ENTRY_POINT.x, level + 1.0, ENTRY_POINT.y)
	var slime: SoftBody3D = _scene.respawn_slime(at, 0.0, level)
	_field.set_physics_process(false)
	for tick in 90:
		await physics_frame
		if not _field._waves.is_empty():
			break
	if _field._waves.is_empty():
		_failed = true
		push_error("Slime did not produce an entry ring in the probe.")
		slime.free()
		return
	_metrics["entry_amplitude_mm"] = _field._waves[0].amplitude * 1000.0
	_metrics["entry_source_radius_m"] = _field._waves[0].radius
	slime.set_physics_process(false)
	slime.disable_mode = SoftBody3D.DISABLE_MODE_REMOVE
	slime.process_mode = Node.PROCESS_MODE_DISABLED
	_field.follow(ENTRY_POINT)
	_field.step(0.10)
	_metrics["entry_drops_100ms"] = _field._spray.active_count()
	_metrics["entry_crowns_100ms"] = _field._spray._crowns.size()
	await _save("entry_100ms")
	_field.step(0.17)
	_metrics["entry_drops_267ms"] = _field._spray.active_count()
	await _save("entry_267ms")
	_field.step(0.14)
	_metrics["entry_drops_400ms"] = _field._spray.active_count()
	await _save("entry")
	_field.follow(ENTRY_POINT + Vector2(2.0, -1.0))
	_field.step(0.0)
	await _save("entry_recentered")
	_surface.set_shader_parameter("ripple_enabled", false)
	await _save("entry_control")
	_field.step(0.20)
	_metrics["entry_drops_600ms"] = _field._spray.active_count()
	_metrics["entry_crowns_600ms"] = _field._spray._crowns.size()
	_failed = _failed or _field._spray.active_count() != 0 or not _field._spray._crowns.is_empty()
	_failed = _failed or _field._waves.is_empty()
	await _save("entry_600ms")
	slime.free()
	_field.step(2.0)


func _entry_review(label: String, level: float, launch_speed: float) -> void:
	var at := Vector3(REVIEW_POINT.x - launch_speed * 0.40, level + 1.0, REVIEW_POINT.y)
	var slime: SoftBody3D = _scene.respawn_slime(at, 0.0, level)
	for tick in 5:
		await physics_frame
	slime.apply_central_impulse(Vector3.RIGHT * launch_speed * slime.total_mass)
	var previous: Vector3 = slime.body_center()
	var impact_velocity := Vector3.ZERO
	for tick in 90:
		await physics_frame
		var center: Vector3 = slime.body_center()
		impact_velocity = (center - previous) / STEP
		previous = center
		if not _field._waves.is_empty():
			break
	if _field._waves.is_empty() or (launch_speed > 0.0 and impact_velocity.x < 1.0):
		_failed = true
		push_error("Did not observe the requested impact for %s: %s" % [label, impact_velocity])
		slime.free()
		return

	var wave = _field._waves[0]
	var data := {
		"launch_x_mps": launch_speed,
		"impact_xz_m": [wave.center.x, wave.center.y],
		"impact_velocity_mps": [impact_velocity.x, impact_velocity.y, impact_velocity.z],
		"source_radius_m": wave.radius,
		"source_amplitude_mm": wave.amplitude * 1000.0,
	}
	_metrics[label] = data
	print("IMPACT ", label, " velocity=", impact_velocity)
	var ticks := ENTRY_REVIEW_TICKS
	if _replay:
		ticks = range(1, REPLAY_END_TICK + 1)
		for tick: int in ENTRY_REVIEW_TICKS:
			if tick > REPLAY_END_TICK:
				ticks.append(tick)
	data["frames"] = await _record_splash(label, slime, wave.center, level, ticks)
	slime.free()
	_field.step(2.0)


func _contact_review(label: String, level: float, leaving: bool, sideways := 0.0) -> void:
	var at := Vector3(REVIEW_POINT.x, level + (0.0 if leaving else 1.0), REVIEW_POINT.y)
	var slime: SoftBody3D = _scene.respawn_slime(at, 0.0, level)
	if leaving:
		for tick in 300:
			await physics_frame
			_field.step(STEP)
		slime.apply_central_impulse(Vector3(sideways, 4.2, 0.0) * slime.total_mass)

	var anchor := Vector2.ZERO
	var crossed := false
	# Match the motion, including releases in builds without a splash emitter.
	var waterline := level - (0.025 if leaving else 0.065)
	for tick in 90:
		await physics_frame
		_field.step(STEP)
		var bottom := Vector3.INF
		for i: int in slime.point_count():
			var vertex := slime.get_point_transform(i)
			if vertex.y < bottom.y:
				bottom = vertex
		if (leaving and bottom.y >= waterline) or (not leaving and bottom.y <= waterline):
			anchor = Vector2(bottom.x, bottom.z)
			crossed = true
			break
	if not crossed:
		push_error("Did not observe the waterline crossing for " + label)
		_failed = true
		slime.free()
		return

	_metrics[label] = await _record_splash(label, slime, anchor, level, CONTACT_REVIEW_TICKS)
	slime.free()
	_field.step(2.0)


func _push_review(level: float) -> void:
	var at := Vector3(REVIEW_POINT.x - 0.65, level, REVIEW_POINT.y)
	var slime: SoftBody3D = _scene.respawn_slime(at, 0.0, level)
	for tick in 120:
		await physics_frame
		_field.step(STEP)
	_field.set_physics_process(true)
	slime.apply_central_impulse(Vector3.RIGHT * 2.5 * slime.total_mass)
	_metrics["push"] = await _record_splash("push", slime, REVIEW_POINT, level, [1, 6, 10, 16, 24, 36], true)
	_field.set_physics_process(false)
	slime.free()
	_field.step(2.0)


func _capture_phase(phase: float) -> void:
	_surface.set_shader_parameter("water_phase", phase)
	# Static shots allow one frame per cascade plus the initial phase change.
	for frame in (4 if _metrics.ocean_waves else 1):
		await RenderingServer.frame_post_draw


func _ocean_offset(patch: Vector2) -> Vector3:
	# Offline only. Sample the actual generator output at the review point.
	var maps: Texture2DArrayRD = _surface.get_shader_parameter("displacements")
	var scales: PackedVector4Array = _surface.get_shader_parameter("map_scales")
	var offset := Vector3.ZERO
	for i in scales.size():
		var scale := scales[i]
		if scale.z == 0.0:
			continue
		var layer := maps.get_layer_data(i)
		var size := layer.get_size()
		var p := patch * Vector2(scale.x, scale.y) * Vector2(size) - Vector2.ONE * 0.5
		var f := p - p.floor()
		for y in 2:
			for x in 2:
				var pixel := Vector2i(posmod(floori(p.x) + x, size.x), posmod(floori(p.y) + y, size.y))
				var v := layer.get_pixelv(pixel)
				var weight := (f.x if x else 1.0 - f.x) * (f.y if y else 1.0 - f.y)
				offset += Vector3(v.r, v.g, v.b) * weight * scale.z
	return offset


func _swell_review(settings: Dictionary, seabed: Dictionary, shots: Array) -> void:
	_field.set_rain(0.0)
	var shelf := []
	for i in 128:
		shelf.append(_scene.height_at(9.0 - (i + 0.5) / 16.0, 2.8) - float(settings.level))
	_metrics.shelf_m = shelf
	for label: String in ["rock", "beach"]:
		if label == "rock":
			var focus := Vector3(-4.72, 0.08, -4.55)
			_scene.camera.look_at_from_position(focus + Vector3(0.7, 1.65, 3.8), focus)
			_scene.camera.fov = 34.0
		else:
			_scene.aim_camera(shots.filter(func(shot): return shot.name == "beach")[0])
		var frames := []
		var patch := Vector2(seabed.target_xz[0], seabed.target_xz[1])
		var depth := float(settings.level) - float(_scene.height_at(patch.x, patch.y))
		for tick in range(0, 241, 3):
			var phase := 1.75 + tick * STEP
			await _capture_phase(phase)
			var image := _view.get_texture().get_image()
			if image.save_jpg(_directory.path_join("%s_%03d.jpg" % [label, tick]), 0.96) != OK:
				_failed = true
			var offset := _ocean_offset(patch) if _metrics.ocean_waves else WaterWaves.offset(settings, patch, phase)
			offset *= smoothstep(0.05, 0.45, depth)
			frames.append({"tick": tick, "phase": phase, "model_y_m": offset.y})
		_metrics[label] = frames


func _drive_spin(slime: SoftBody3D, center: Vector3, axis: Vector3, target: float) -> float:
	# Equal point masses. Apply a torque about the centroid without adding
	# linear impulse. The production water code only sees the resulting skin.
	var now: PackedVector3Array = slime.body_surface_points()
	var prior: PackedVector3Array = slime.body_surface_points(true)
	var moment := 0.0
	var inertia := 0.0
	for i in now.size():
		var tangent := axis.cross(now[i] - center)
		moment += tangent.dot(now[i] - prior[i])
		inertia += tangent.length_squared()
	var rate := moment / (STEP * maxf(0.001, inertia))
	var impulse := clampf(target - rate, -0.48, 0.48) * slime.total_mass / now.size()
	for i in now.size():
		slime.apply_impulse(i, axis.cross(now[i] - center) * impulse)
	return rate


func _steering_review(action: String, level: float, coast := false) -> void:
	var rolling := action in ["swim_forward", "swim_roll", "swim_side", "rock"]
	var spin_case := rolling or action in ["glide", "swim_spin", "spin"]
	var stationary := action in ["spin", "rock"]
	var axis := Vector3.UP
	match action:
		"swim_forward": axis = Vector3.FORWARD
		"swim_roll": axis = Vector3.BACK
		"swim_side", "rock": axis = Vector3.RIGHT
	if OS.get_environment("SLIME_NIGHT_REVIEW") == "1":
		_field.spray_enabled = false
		for light: Light3D in _scene.find_children("*", "Light3D", true, false):
			light.light_energy *= 0.075
		var world: Environment = _scene.camera.get_world_3d().environment
		world.background_energy_multiplier = 0.08
		world.ambient_light_energy = 0.08
		if OS.get_environment("SLIME_NO_GLOW") == "1":
			_scene.get_node("Water/Sea").profile.change("glow", 0.0)
		_metrics.glow_disabled = true
	if OS.get_environment("SLIME_BARE_WAKE") == "1":
		_field.spray_enabled = false
		_surface.set_shader_parameter("foam_strength", 0.0)
		_surface.set_shader_parameter("reflection_strength", 0.0)
		_metrics.bare_wake = true
	var radial := OS.get_environment("SLIME_RADIAL") == "1"
	_metrics.radial = radial
	var release := action == "release"
	var dense := action == "dense" or release
	# The shore track can give the straight control a real roll from bed friction.
	var site := OPEN_WATER if spin_case or dense else REVIEW_POINT
	var start := Vector3(site.x if stationary else site.x - 1.10, level, site.y)
	if dense:
		start = Vector3(site.x - 2.0, level - 0.4, site.y)
	var slime: SoftBody3D = _field.target if release else _scene.respawn_slime(start, 0.90 if dense else 0.0, level)
	for tick in (300 if dense else 120):
		await physics_frame
		_field.step(STEP)
	var frames := []
	var previous: Vector3 = slime.body_center()
	var anchor := Vector2(previous.x, previous.z)
	var path_patch := anchor + Vector2(0.30, 0.0)
	var start_tick := Engine.get_physics_frames()
	var saw_crest := false
	var saw_return_flow := false
	var duration_ticks := 360 if coast else 120
	if dense:
		duration_ticks = 180
	if action == "rock":
		# Include the last high drop after the second half-turn.
		duration_ticks = 150
	for tick in range(1, duration_ticks + 1):
		var center: Vector3 = slime.body_center()
		var velocity := (center - previous) / STEP
		velocity.y = 0.0
		previous = center
		var desired := Vector3.RIGHT * 2.2
		if tick <= (63 if dense else 31):
			anchor = Vector2(center.x, center.z)
		if tick > 30:
			match action:
				"stop": desired = Vector3.ZERO
				"turn": desired = Vector3.FORWARD * 2.2
				"arc": desired = desired.rotated(Vector3.UP, minf(PI * 0.68, (tick - 30) * STEP * 2.2))
				"tap": desired *= -1.0 if tick < 34 else 1.0
				"reverse": desired *= -1.0
		if tick > 62 and action != "cruise":
			desired = Vector3.ZERO
		var rate := 0.0
		if spin_case:
			desired = Vector3.RIGHT * 2.0 if not stationary and tick <= 75 else Vector3.ZERO
			var target := 0.0
			if stationary and tick <= 82:
				target = 4.6 if tick <= 40 else -4.6
			elif not stationary and action != "glide" and tick > 12 and tick <= 62:
				target = 4.6
			rate = _drive_spin(slime, center, axis, target)
		if release:
			if tick == 1:
				Input.action_press("move_right")
			elif tick == 63:
				Input.action_release("move_right")
		else:
			slime.apply_central_impulse((desired - velocity).limit_length(0.30) * slime.total_mass)
		await physics_frame
		_field._physics_process(STEP)
		if radial:
			_field._flow.contour.fill(_field._drive.z)
		_field.step(STEP)
		_surface.set_shader_parameter("water_phase", 1.75 + tick * STEP)
		if tick % 3 != 0:
			continue
		await RenderingServer.frame_post_draw
		if Engine.get_physics_frames() != start_tick + tick:
			push_error("Steering replay missed a physics frame")
			_failed = true
			break
		var frame := _view.get_texture().get_image()
		if frame.save_jpg(_directory.path_join("%s_%03d.jpg" % [action, tick]), 0.96) != OK:
			_failed = true
		var position: Vector3 = slime.body_center()
		var record := {"tick": tick, "body": [position.x, position.y, position.z],
				"anchor": [anchor.x, anchor.y]}
		if release:
			var speed: float = slime.body_velocity().x
			record["swim_speed_mps"] = speed
			# After ten ticks of drag, the water form should still be coasting.
			if tick == 72 and not (speed >= 1.0 and speed <= 1.9):
				push_error("Expected 1.0–1.9 m/s at tick 72 after release, got %.3f m/s." % speed)
				_failed = true
		else:
			record["requested_velocity_xz"] = [desired.x, desired.z]
		if dense and tick >= 69:
			record["visible_lift_px"] = _visible_lift(frame, slime)
		if spin_case:
			record["body_rate_rad_s"] = rate
			if slime.is_grounded():
				push_error("Bed contact during open-water " + action)
				_failed = true
		record["spin_drops"] = 0
		record["spin_fans"] = _field._spray._fans.size()
		var omega: Vector3 = _field._skin_spin
		record["waterline_rad_s"] = [omega.x, omega.y, omega.z]
		for drop in _field._spray._drops:
			record["spin_drops"] += int(drop.from_spin)
		if action == "spin":
			_record_swirl(record)
		if rolling:
			_record_roll(record, Vector2(-axis.z, axis.x))
		if action in ["cruise", "stop", "turn"]:
			_record_transport(record, position, path_patch)
			if action == "cruise" and tick >= 30 and record.has("peak_spin_per_s"):
				var spin: Array = record["peak_spin_per_s"]
				saw_return_flow = saw_return_flow or (spin[0] < 0.0 and spin[1] > 0.0)
		var samples: PackedFloat32Array = _field._flow.crest
		var waterline_peak := 0.0
		var max_current := 0.0
		for i in range(0, samples.size(), 4):
			var current := Vector2(samples[i + 1], samples[i + 2])
			_failed = _failed or not (is_finite(samples[i]) and current.is_finite() and is_finite(samples[i + 3]))
			waterline_peak = maxf(waterline_peak, samples[i])
			max_current = maxf(max_current, current.length())
		record["waterline_peak_mm"] = 1000.0 * waterline_peak
		record["waterline_current_mps"] = max_current
		record["drops"] = _field._spray._drops.size()
		saw_crest = saw_crest or (waterline_peak > 0.0 and max_current > 0.0)
		var bow = _field._spray._bow
		if bow != null:
			record["birth_tick"] = tick - roundi(bow.age / STEP)
			record["tip_m"] = _highest_tip(bow)
			if action == "cruise":
				record["nose_tip_m"] = bow.rim.offset(0.0).y
				record["rim_samples"] = samples
			record["rim_openings"] = 0
			for i in bow.rim.COUNT - 1:
				record["rim_openings"] += int(bow.rim.torn(i))
			record["active_lip_px"] = _lip_pixel(bow)
			record["active_heading"] = [bow.bias.x, bow.bias.y]
		var released: Array = _field._spray._released_bows
		if not released.is_empty():
			record["old_lip_px"] = _lip_pixel(released[0])
			record["old_heading"] = [released[0].bias.x, released[0].bias.y]
			record["old_tip_m"] = _highest_tip(released[0])
		var texture: Texture2D = _surface.get_shader_parameter("height_field")
		var area: Vector4 = _field.rect()
		var uv := (path_patch - Vector2(area.x, area.y)) / area.z
		var img := texture.get_image()
		# The disabled viewport retains its last texture after the flow sleeps.
		if not _surface.get_shader_parameter("ripple_enabled"):
			img.fill(Color(0.5, 0.5, 0.5, 1.0))
		_measure_wash(record, img, area, anchor, coast)
		if action in ["stop", "cruise"] or dense:
			_record_wake_profile(record, img, area, Vector2(position.x, position.z))
			var sway: Vector3 = _field._sway
			record["gel_mm"] = [sway.x * 1000.0, sway.y * 1000.0, sway.z * 1000.0]
			record["grounded"] = slime.is_grounded()
			var support: Vector3 = _field._flow.support
			record["support_mm"] = [support.x * 1000.0, support.y * 1000.0, support.z * 1000.0]
		if coast:
			# Brake at tick 30. The free wave should still be travelling
			# two seconds later, then settle before the replay ends.
			if tick == 150 and not record["forward_crests"].any(
					func(peak): return peak.radius_m > 2.0 and peak.height_mm >= 5.0):
				push_error("Missing outgoing wave two seconds after braking")
				_failed = true
			if tick == duration_ticks and record["area_over_5mm_m2"] > 0.0:
				push_error("Wake did not settle after braking")
				_failed = true
		var sample := _sample_field(img, uv * Vector2(img.get_size()) - Vector2(0.5, 0.5))
		record["path_height_mm"] = (sample.g - 0.5) * 256.0
		var pixel: Vector2 = _scene.camera.unproject_position(Vector3(path_patch.x, level, path_patch.y))
		record["patch_px"] = [pixel.x, pixel.y]
		for peak in record["forward_crests"]:
			var crest_position := Vector3(anchor.x + float(peak.radius_m), level + float(peak.height_mm) / 1000.0, anchor.y)
			var screen: Vector2 = _scene.camera.unproject_position(crest_position)
			peak["pixel"] = [screen.x, screen.y]
		frames.append(record)
	if release:
		Input.action_release("move_right")
	if action == "cruise" and not saw_return_flow:
		push_error("No counter-rotating wake during straight swimming")
		_failed = true
	if dense:
		_check_dense_return(frames)
	if not saw_crest and not stationary:
		push_error("No moving water returned from the GPU during " + action)
		_failed = true
	if spin_case:
		_check_spin(action, frames)
	_metrics[action] = frames
	slime.free()
	_field.step(_field.FLOW_LIFETIME + 0.1)


func _visible_lift(frame: Image, slime: SoftBody3D) -> float:
	# Project the unsheared physical silhouette into this exact frame.
	# Locate the bright upper rim against open water in the rendered RGB.
	var top := Vector2.INF
	for point in slime.body_surface_points():
		var screen: Vector2 = _scene.camera.unproject_position(point)
		if screen.y < top.y:
			top = screen
	var window := Rect2i(Vector2i(top) - Vector2i(8, 14), Vector2i(17, 28))
	if not Rect2i(Vector2i.ZERO, frame.get_size()).encloses(window):
		return NAN
	var best := 0.0
	var edge := 0
	for y in range(roundi(top.y) - 12, roundi(top.y) + 13):
		var contrast := 0.0
		for x in range(roundi(top.x) - 6, roundi(top.x) + 7):
			contrast += frame.get_pixel(x, y).b - frame.get_pixel(x, y - 1).b
		if contrast > best:
			best = contrast
			edge = y
	return top.y - edge if best > 1.0 else NAN


func _check_dense_return(frames: Array) -> void:
	var caught := false
	var lifted := false
	var fell := false
	var up_frames := 0
	var down_frames := 0
	for frame in frames:
		if frame.tick < 69:
			continue
		var gel: Array = frame.gel_mm
		if frame.grounded or not Vector3(gel[0], gel[1], gel[2]).is_finite() or absf(gel[1]) > 30.0:
			push_error("Invalid open-water response at tick %d" % frame.tick)
			_failed = true
			return
		caught = caught or (frame.tick <= 93 and frame.stern_mm[1] > 20.0)
		lifted = lifted or (caught and gel[1] > 5.0)
		fell = fell or (lifted and gel[1] < -2.0)
		# Require sustained motion in the captured silhouette as well as
		# the spring state. Dropping the shader uniform must fail this check.
		var visible: float = frame.visible_lift_px
		if not is_finite(visible):
			push_error("Missing visible gel rim at tick %d" % frame.tick)
			_failed = true
			return
		if up_frames < 2:
			up_frames = up_frames + 1 if caught and gel[1] > 5.0 and visible > 2.0 else 0
		elif down_frames < 2:
			down_frames = down_frames + 1 if gel[1] < -2.0 and visible < -1.0 else 0
	if not fell or absf(frames.back().gel_mm[1]) > 6.0:
		push_error("Expected a returning crest, lift, rebound and settling after braking.")
		_failed = true
	if down_frames < 2:
		push_error("The rendered gel rim did not lift and rebound with the returning wake.")
		_failed = true


func _record_roll(record: Dictionary, down: Vector2) -> void:
	record["impact_sheets"] = 0
	record["peeling_sheets"] = 0
	record["opening_strands"] = 0
	for sheet: SpinFan in _field._spray._fans:
		if sheet.kind == SpinFan.Kind.IMPACT:
			record["impact_sheets"] += 1
		elif sheet.kind == SpinFan.Kind.PEEL:
			record["peeling_sheets"] += 1
			for i in SpinFan.COLUMNS:
				var u := 2.0 * i / (SpinFan.COLUMNS - 1) - 1.0
				if sheet.strain(u) > 0.8 and sheet.lip(u).y > sheet.level + 0.05:
					record["opening_strands"] += 1
	# Keep the two sectors fixed through reversal so the two traces swap roles.
	var state: Image = _field._flow.texture.get_image()
	var corner: Vector2 = _field._flow.tile_origin
	var cell: float = _field.rect().z / state.get_width()
	var drive: Vector4 = _field._drive
	for side in [1, -1]:
		var peak := 0.0
		var flux := 0.0
		for i in range(-2, 3):
			var n := down.rotated(0.18 * i) * float(side)
			var crest := 0.0
			for j in 8:
				var site := Vector2(drive.x, drive.y) + n * (drive.z + cell * j)
				var flow := _sample_field(state, (site - corner) / cell - Vector2(0.5, 0.5))
				crest = maxf(crest, flow.r)
				if j == 1:
					flux += Vector2(flow.g, flow.b).dot(n)
			peak += crest
		var bank := "down" if side == 1 else "up"
		record[bank + "_crest_mm"] = 1000.0 * peak / 5.0
		record[bank + "_flux_m2_s"] = flux / 5.0


func _record_swirl(record: Dictionary) -> void:
	# Current reverses before the accumulated foam displacement does.
	var state: Image = _field._flow.texture.get_image()
	var history: Image = _field._flow.transport.get_image()
	var corner: Vector2 = _field._flow.tile_origin
	var cell: float = _field.rect().z / state.get_width()
	var drive: Vector4 = _field._drive
	var discharge := 0.0
	var displacement := 0.0
	for i in 32:
		var n := Vector2.from_angle(TAU * i / 32.0)
		var site := Vector2(drive.x, drive.y) + n * drive.z * 1.1
		var pixel := (site - corner) / cell - Vector2(0.5, 0.5)
		var flow := _sample_field(state, pixel)
		var drift := _sample_field(history, pixel)
		var tangent := Vector2(n.y, -n.x)
		discharge += Vector2(flow.g, flow.b).dot(tangent)
		displacement += Vector2(drift.r, drift.g).dot(tangent)
	record["swirl_discharge_m2_s"] = discharge / 32.0
	record["swirl_offset_m"] = displacement / 32.0


func _check_spin(action: String, frames: Array) -> void:
	var seen := false
	var reversed := false
	var overlap := false
	var opened := false
	for frame in frames:
		var spray: bool = frame.spin_fans > 0 and frame.spin_drops > 0
		if frame.has("impact_sheets"):
			overlap = overlap or (frame.impact_sheets > 0 and frame.peeling_sheets > 0 and spray)
			opened = opened or frame.opening_strands > 0
		if action == "glide":
			seen = true
			if frame.spin_fans > 0 or frame.spin_drops > 0:
				push_error("Spin spray on the straight control")
				_failed = true
		elif action == "rock":
			seen = seen or (spray and frame.body_rate_rad_s > 3.0
					and frame.down_crest_mm > frame.up_crest_mm + 5.0)
			reversed = reversed or (spray and frame.body_rate_rad_s < -3.0
					and frame.up_crest_mm > frame.down_crest_mm + 5.0)
		elif action == "spin":
			if not is_finite(frame.swirl_offset_m) or not is_finite(frame.swirl_discharge_m2_s):
				_failed = true
			seen = seen or (spray and frame.body_rate_rad_s > 3.0 and frame.swirl_discharge_m2_s > 0.0)
			reversed = reversed or (spray and frame.body_rate_rad_s < -3.0 and frame.swirl_discharge_m2_s < 0.0)
		elif spray and frame.body_rate_rad_s > 3.0 and frame.get("tip_m", 0.0) > 0.1:
			seen = true
	if not seen or (action in ["spin", "rock"] and not reversed):
		push_error("Missing rotation response in " + action)
		_failed = true
	if not frames.is_empty() and frames[0].has("impact_sheets") and not (overlap and opened):
		push_error("Missing overlapping impact and peeling sheets or film breakup in " + action)
		_failed = true
	if not frames.is_empty() and (frames.back().spin_fans > 0 or frames.back().spin_drops > 0):
		push_error("Rotation spray did not clear after " + action)
		_failed = true


func _measure_wash(record: Dictionary, img: Image, area: Vector4, anchor: Vector2, wide: bool) -> void:
	# Measure the packed surface before shoreline attenuation and ambient waves.
	var cell := area.z / img.get_width()
	if wide:
		var count := 0
		for y in img.get_height():
			for x in img.get_width():
				var height := absf(img.get_pixel(x, y).g - 0.5) * 256.0
				count += int(height >= 5.0)
		record["area_over_5mm_m2"] = count * cell * cell
	var center := (anchor - Vector2(area.x, area.y)) / cell - Vector2(0.5, 0.5)
	var forward := PackedFloat32Array()
	var steps := floori(6.75 / cell * 2.0) if wide else 88
	steps = mini(steps, floori((img.get_width() - 2.0 - center.x) * 2.0))
	for i in steps + 1:
		var sample := _sample_field(img, center + Vector2(i * 0.5, 0.0))
		forward.append((sample.g - 0.5) * 256.0)
	record["patch_mm"] = forward[0]
	record["forward_crests"] = _crest_peaks(forward, cell * 0.5)


func _record_wake_profile(record: Dictionary, img: Image, area: Vector4, center: Vector2) -> void:
	# Straight +X runs. Sample the stern, then a transverse cut through
	# the trailing shoulders one metre behind the body.
	var cell := area.z / img.get_width()
	var pixel := (center - Vector2(area.x, area.y)) / cell - Vector2(0.5, 0.5)
	var radius: float = _field._drive.z
	var stern := PackedFloat32Array()
	for i in 9:
		var point := pixel - Vector2(radius / cell + i, 0.0)
		stern.append((_sample_field(img, point).g - 0.5) * 256.0)
	record["stern_mm"] = stern
	record["radius_m"] = radius
	var fine := PackedFloat32Array()
	var broad := PackedFloat32Array()
	for i in 33:
		var sample := _sample_field(img, pixel + Vector2(-1.0 / cell, i))
		fine.append((sample.r - 0.5) * 40.0)
		broad.append((sample.g - 0.5) * 256.0)
	record["flank_fine_mm"] = fine
	record["flank_broad_mm"] = broad


func _record_transport(record: Dictionary, body: Vector3, path_patch: Vector2) -> void:
	# Read back only during the fixed-camera review, never in play.
	var image: Image = _field._flow.transport.get_image()
	if image == null or image.is_empty():
		push_error("Missing surface transport map")
		_failed = true
		return
	var origin: Vector2 = _field._flow.tile_origin
	var cell: float = _field.rect().z / image.get_width()
	var bounds := Rect2i(Vector2i.ZERO, image.get_size())
	var pixel := (path_patch - origin) / cell - Vector2(0.5, 0.5)
	if not bounds.grow(-1).has_point(Vector2i(pixel.floor())):
		push_error("The fixed wake sample left the simulation window")
		_failed = true
		return
	var trail := _sample_field(image, pixel)
	record["trail_offset_m"] = [trail.r, trail.g]
	record["trail_spin_per_s"] = trail.b
	if not Vector4(trail.r, trail.g, trail.b, trail.a).is_finite():
		push_error("Non-finite wake at the fixed sample")
		_failed = true
		return
	# The straight run goes along +X. Sample the two banks behind it.
	var centre := Vector2i((Vector2(body.x, body.z) - origin) / cell)
	var peaks: Array[float] = []
	for side in [-1, 1]:
		var peak := 0.0
		for x in range(-15, -2):
			for z in range(2, 13):
				var sample_at := centre + Vector2i(x, z * side)
				if not bounds.has_point(sample_at):
					continue
				var state := image.get_pixelv(sample_at)
				if not Vector4(state.r, state.g, state.b, state.a).is_finite():
					push_error("Non-finite surface transport")
					_failed = true
					return
				if absf(state.b) > absf(peak):
					peak = state.b
		peaks.append(peak)
	record["peak_spin_per_s"] = peaks


func _highest_tip(sheet) -> float:
	var height := 0.0
	for offset in sheet.rim.positions:
		height = maxf(height, offset.y)
	return height


func _lip_pixel(sheet) -> Array:
	var direction: Vector2 = sheet.bias.rotated(sheet.shoulder_angle(1.0))
	var pixel: Vector2 = _scene.camera.unproject_position(sheet.bow_point(direction, 1.0))
	return [pixel.x, pixel.y]


func _record_splash(
		label: String, slime: SoftBody3D, at: Vector2, level: float, ticks: Array, pushing := false) -> Dictionary:
	var frames := {}
	var elapsed := 0
	var start_frame := Engine.get_physics_frames()
	for tick: int in ticks:
		for frame in tick - elapsed:
			if pushing:
				slime.apply_central_impulse(Vector3.RIGHT * (2.0 * STEP * slime.total_mass))
			await physics_frame
			_field.step(STEP)
		elapsed = tick
		var milliseconds := roundi(tick * STEP * 1000.0)
		if _replay:
			await RenderingServer.frame_post_draw
			if Engine.get_physics_frames() != start_frame + tick:
				push_error("Replay missed a physics frame. Run the probe with --fixed-fps 60.")
				_failed = true
				return frames
		else:
			paused = true
			for settle in 4:
				await process_frame
				RenderingServer.force_draw(false)
		frames[str(milliseconds)] = _entry_metrics(slime, at, level)
		if pushing:
			var body: Vector3 = slime.body_center()
			frames[str(milliseconds)]["body_center_m"] = [body.x, body.y, body.z]
			var bow = _field._spray._bow
			if bow != null:
				frames[str(milliseconds)]["bow_forward_height_m"] = bow.bow_point(bow.bias, 1.0).y - level
				frames[str(milliseconds)]["bow_rear_height_m"] = bow.bow_point(-bow.bias, 1.0).y - level
		var image := _view.get_texture().get_image()
		var frame_label := "%s_%04dms" % [label, milliseconds]
		if image == null or image.save_png(_directory.path_join(frame_label + ".png")) != OK:
			_failed = true
		if not _replay:
			paused = false
		print("SPLASH ", frame_label)
	return frames


func _entry_metrics(slime: SoftBody3D, center: Vector2, level: float) -> Dictionary:
	var spray = _field._spray
	var large := 0
	var small := 0
	var total_x := 0.0
	for drop in spray._drops:
		if drop.diameter >= 0.039:
			large += 1
		else:
			small += 1
		total_x += drop.velocity.x
	var result := {
		"drops": large + small,
		"large_drops": large,
		"small_drops": small,
		"mean_drop_x_mps": total_x / maxf(1.0, large + small),
		"waves": _field._waves.size(),
	}
	if not spray._crowns.is_empty():
		var crown = spray._crowns[0]
		var forward: Vector3 = crown.point(0, 0.0, 1.0)
		var rear: Vector3 = crown.point(4, 0.0, 1.0)
		result["crown_forward_height_m"] = forward.y - level
		result["crown_rear_height_m"] = rear.y - level
		result["crown_forward_reach_m"] = forward.x - center.x
		result["crown_rear_reach_m"] = center.x - rear.x
		var crown_mesh := spray._crown_mesh.mesh as ArrayMesh
		var mesh_data := crown_mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = mesh_data[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = mesh_data[Mesh.ARRAY_TEX_UV]
		var radius := 0.0
		var height := 0.0
		for i in vertices.size():
			var point := vertices[i]
			if uvs[i].y < 0.5 and point.y > level:
				radius = maxf(radius, center.distance_to(Vector2(point.x, point.z)))
				height = maxf(height, point.y - level)
		var exposed := 0.0
		for i: int in slime.point_count():
			exposed = maxf(exposed, slime.get_point_transform(i).y - level)
		result["slime_exposed_height_m"] = exposed
		result["crown_outer_radius_m"] = radius
		result["crown_peak_height_m"] = height
		result["crown_radius_ratio"] = radius / _field._player_radius
		result["crown_height_ratio"] = height / maxf(0.001, exposed)
		var valleys := PackedFloat32Array()
		var lip_points := PackedVector3Array()
		var foot_width := 0.0
		for lobe: int in crown.LOBES:
			var valley: Vector3 = crown.point(lobe, 1.0, 1.0)
			valleys.append(maxf(0.0, valley.y - level))
			for side: float in [-1.0, -0.5, 0.0, 0.5]:
				lip_points.append(crown.point(lobe, side, 1.0))
			var foot: Vector3 = crown.point(lobe, 0.0, 0.0)
			var waist: Vector3 = crown.point(lobe, 0.0, 0.50)
			var foot_r := center.distance_to(Vector2(foot.x, foot.z))
			var waist_r := center.distance_to(Vector2(waist.x, waist.z))
			foot_width += maxf(0.0, foot_r - waist_r)
		valleys.sort()
		@warning_ignore("integer_division")
		var middle := valleys.size() / 2
		var wall_height := 0.5 * (valleys[middle - 1] + valleys[middle])
		result["crown_wall_height_m"] = wall_height
		result["crown_wall_height_ratio"] = wall_height / maxf(0.001, exposed)
		result["crown_foot_spread_m"] = foot_width / crown.LOBES
		var attached := 0
		var filament := 0.0
		var near_body := 0
		for thread in crown.lip_threads:
			attached += int(thread.attached(crown.age))
			filament = maxf(filament, thread.length_m * thread.extension(crown.age))
		for drop in spray._drops:
			near_body += int(drop.near_body)
		var close := 0
		for drop in spray._drops:
			if drop.diameter >= 0.039:
				continue
			for rim_point in lip_points:
				if rim_point.distance_squared_to(drop.position) <= 0.15 * 0.15:
					close += 1
					break
		result["rim_attached_beads"] = attached
		result["rim_filament_reach_m"] = filament
		result["near_body_drops"] = near_body
		result["small_drops_within_15cm_of_lip"] = close
	if not _field._waves.is_empty() or _field._flow_left > 0.0:
		result.merge(_ripple_profile(center))
	return result


func _ripple_profile(center: Vector2) -> Dictionary:
	var texture: Texture2D = _surface.get_shader_parameter("height_field")
	var field_image := texture.get_image()
	var area: Vector4 = _field.rect()
	var size := Vector2(field_image.get_size())
	var cell := area.z / size.x
	var increment := cell * 0.5
	var profile := PackedFloat32Array()
	var fine_profile := PackedFloat32Array()
	var forward := PackedFloat32Array()
	var rear := PackedFloat32Array()
	var foam_max_by_angle := PackedFloat32Array()
	foam_max_by_angle.resize(48)
	for sample in 89:
		var radius := sample * increment
		var total := 0.0
		var fine_total := 0.0
		for angle in foam_max_by_angle.size():
			var point := center + Vector2.from_angle(TAU * angle / foam_max_by_angle.size()) * radius
			var uv := (point - Vector2(area.x, area.y)) / area.z
			var water := _sample_field(field_image, uv * size - Vector2(0.5, 0.5))
			var height := (water.g - 0.5) * 256.0
			var foam := maxf(0.0, (water.b - 0.5) * 2.0)
			foam_max_by_angle[angle] = maxf(foam_max_by_angle[angle], foam)
			if angle % 3 == 0:
				total += height
				fine_total += (water.r - 0.5) * 40.0
				if angle == 0:
					forward.append(height)
				elif angle == 24:
					rear.append(height)
		profile.append(total / 16.0)
		fine_profile.append(fine_total / 16.0)
	var foam_angles := 0
	var foam_peak := 0.0
	for coverage in foam_max_by_angle:
		foam_angles += int(coverage > 0.18)
		foam_peak = maxf(foam_peak, coverage)
	return {
		"contact_displacement_mm": profile[0],
		"displacement_crests_inner_to_outer": _crest_peaks(profile, increment),
		"forward_displacement_crests": _crest_peaks(forward, increment),
		"rear_displacement_crests": _crest_peaks(rear, increment),
		"fine_wave_crests": _crest_peaks(fine_profile, increment),
		"crest_foam_peak": foam_peak,
		"crest_foam_angle_fraction": float(foam_angles) / foam_max_by_angle.size(),
	}


func _sample_field(field_image: Image, pixel: Vector2) -> Color:
	var base := Vector2i(pixel.floor())
	var weight := pixel - Vector2(base)
	var low := field_image.get_pixelv(base).lerp(field_image.get_pixelv(base + Vector2i.RIGHT), weight.x)
	var high := field_image.get_pixelv(base + Vector2i.DOWN).lerp(
			field_image.get_pixelv(base + Vector2i.ONE), weight.x)
	return low.lerp(high, weight.y)


func _crest_peaks(profile: PackedFloat32Array, increment: float) -> Array:
	var peaks := []
	for i in range(1, profile.size() - 1):
		if profile[i] > 0.55 and profile[i] >= profile[i - 1] and profile[i] > profile[i + 1]:
			peaks.append({"radius_m": i * increment, "height_mm": profile[i]})
	return peaks


func _rain() -> void:
	_field.follow(ENTRY_POINT)
	_field.set_rain(60.0)
	_field.step(2.6)
	_metrics["rain_samples"] = _field._waves.size()
	_failed = _failed or _field._waves.is_empty()
	await _save("rain_on")
	_field.set_rain(0.0)
	_field.step(1.0)
	_failed = _failed or not _field._waves.is_empty()
	await _save("rain_off")


func _shoreline(level: float) -> void:
	var at := Vector3(SHORE_POINT.x, level - 0.06, SHORE_POINT.y)
	var slime: SoftBody3D = _scene.respawn_slime(at, 0.0, level)
	slime.set_physics_process(false)
	# Let Jolt apply the spawn transform before removing the parked body.
	await physics_frame
	await physics_frame
	slime.disable_mode = SoftBody3D.DISABLE_MODE_REMOVE
	slime.process_mode = Node.PROCESS_MODE_DISABLED
	_scene.camera.look_at_from_position(at + Vector3(3.6, 1.28, 4.15), at, Vector3.UP)
	await _save("shoreline_grazing")
	_scene.camera.look_at_from_position(at + Vector3(1.1, 3.3, 3.7), at, Vector3.UP)
	await _save("shoreline_steep")
	slime.free()


func _save(label: String) -> void:
	for frame in 20:
		await RenderingServer.frame_post_draw
	var samples := PackedFloat64Array()
	for batch in 3:
		var start := Time.get_ticks_usec()
		for frame in 30:
			await RenderingServer.frame_post_draw
		samples.append((Time.get_ticks_usec() - start) / 30000.0)
	samples.sort()
	var elapsed := samples[1]
	var image := _view.get_texture().get_image()
	if image == null or image.save_png(_directory.path_join(label + ".png")) != OK:
		_failed = true
	_metrics[label] = {"frame_ms": elapsed}
	print("RIPPLE ", label, " frame_ms=", elapsed)
