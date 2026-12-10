extends SceneTree

## Records visible ripple behaviour using the runtime field and emitters.
const ISLET := preload("res://scenes/islet_graybox.tscn")
const DRIFTWOOD := preload("res://scripts/environment/driftwood.gd")
const FRAME := Vector2i(1280, 720)
const STEP := 1.0 / 60.0
const WAKE_START := Vector2(2.10, -2.32)
const WAKE_VELOCITY := Vector2(0.6, 0.0)
const SHORE_POINT := Vector2(2.35, -1.25)
const ENTRY_POINT := Vector2(3.25, -2.25)
const REVIEW_POINT := Vector2(3.70, -2.70)
const ENTRY_REVIEW_TICKS := [1, 3, 6, 10, 16, 24, 33, 36, 48, 60]
const CONTACT_REVIEW_TICKS := [0, 3, 6, 10, 16, 24, 36]

var _view: SubViewport
var _scene: Node3D
var _field: Node
var _surface: ShaderMaterial
var _directory: String
var _failed := false
var _metrics := {}


func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	if (
			args.is_empty() or args.size() > 2 or not args[0].is_valid_filename()
			or args[0] in [".", ".."] or (args.size() == 2 and args[1] not in ["impact", "contact"])
	):
		push_error("Supply a fresh capture label and optionally 'impact' or 'contact'.")
		quit(1)
		return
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
	var water: MeshInstance3D = _scene.get_node("Water")
	water.get_child(0).set("animate", false)
	_surface = water.material_override
	var environment: Dictionary = JSON.parse_string(
			FileAccess.get_file_as_string("res://data/environment.json"))
	var settings: Dictionary = environment["water"]
	var shots: Array = _scene.camera_settings["shots"]
	var seabed: Dictionary = shots.filter(func(shot): return shot["name"] == "seabed_detail")[0]
	var level := float(settings["level"])
	if args.size() == 2:
		_field.set_physics_process(false)
		_field.follow(REVIEW_POINT)
		var focus := Vector3(REVIEW_POINT.x + 0.18, level + 0.02, REVIEW_POINT.y)
		_scene.camera.look_at_from_position(focus + Vector3(0.35, 2.2, 3.6), focus)
		_scene.camera.fov = 34.0
		_metrics["frame_px"] = [FRAME.x, FRAME.y]
		var camera_position: Vector3 = _scene.camera.global_position
		_metrics["camera_position_m"] = [camera_position.x, camera_position.y, camera_position.z]
		_metrics["camera_fov_deg"] = _scene.camera.fov
		var plane := water.mesh as PlaneMesh
		_metrics["water_grid_spacing_m"] = plane.size.x / (plane.subdivide_width + 1)
		if args[1] == "contact":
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
	data["frames"] = await _record_splash(label, wave.center, level, ENTRY_REVIEW_TICKS)
	slime.free()
	_field.step(2.0)


func _contact_review(label: String, level: float, leaving: bool) -> void:
	var at := Vector3(REVIEW_POINT.x, level + (0.0 if leaving else 1.0), REVIEW_POINT.y)
	var slime: SoftBody3D = _scene.respawn_slime(at, 0.0, level)
	if leaving:
		for tick in 300:
			await physics_frame
			_field.step(STEP)
		slime.apply_central_impulse(Vector3.UP * 4.2 * slime.total_mass)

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

	_metrics[label] = await _record_splash(label, anchor, level, CONTACT_REVIEW_TICKS)
	slime.free()
	_field.step(2.0)


func _record_splash(label: String, at: Vector2, level: float, ticks: Array) -> Dictionary:
	var frames := {}
	var elapsed := 0
	for tick: int in ticks:
		for frame in tick - elapsed:
			await physics_frame
			_field.step(STEP)
		elapsed = tick
		var milliseconds := roundi(tick * STEP * 1000.0)
		paused = true
		for settle in 4:
			await process_frame
			RenderingServer.force_draw(false)
		frames[str(milliseconds)] = _entry_metrics(at, level)
		var image := _view.get_texture().get_image()
		var frame_label := "%s_%04dms" % [label, milliseconds]
		if image == null or image.save_png(_directory.path_join(frame_label + ".png")) != OK:
			_failed = true
		paused = false
		print("SPLASH ", frame_label)
	return frames


func _entry_metrics(center: Vector2, level: float) -> Dictionary:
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
		var forward: Vector3 = crown.point(0, 0.0, 0.66)
		var rear: Vector3 = crown.point(4, 0.0, 0.66)
		result["crown_forward_height_m"] = forward.y - level
		result["crown_rear_height_m"] = rear.y - level
		result["crown_forward_reach_m"] = forward.x - center.x
		result["crown_rear_reach_m"] = center.x - rear.x
	if not _field._waves.is_empty():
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
	var forward := PackedFloat32Array()
	var rear := PackedFloat32Array()
	for sample in 89:
		var radius := sample * increment
		var total := 0.0
		for angle in 16:
			var point := center + Vector2.from_angle(TAU * angle / 16.0) * radius
			var uv := (point - Vector2(area.x, area.y)) / area.z
			var height := _sample_entry_height_mm(field_image, uv * size - Vector2(0.5, 0.5))
			total += height
			if angle == 0:
				forward.append(height)
			elif angle == 8:
				rear.append(height)
		profile.append(total / 16.0)
	return {
		"contact_displacement_mm": profile[0],
		"displacement_crests_inner_to_outer": _crest_peaks(profile, increment),
		"forward_displacement_crests": _crest_peaks(forward, increment),
		"rear_displacement_crests": _crest_peaks(rear, increment),
	}


func _sample_entry_height_mm(field_image: Image, pixel: Vector2) -> float:
	var base := Vector2i(pixel.floor())
	var weight := pixel - Vector2(base)
	var low := lerpf(field_image.get_pixelv(base).g,
			field_image.get_pixelv(base + Vector2i.RIGHT).g, weight.x)
	var high := lerpf(field_image.get_pixelv(base + Vector2i.DOWN).g,
			field_image.get_pixelv(base + Vector2i.ONE).g, weight.x)
	return (lerpf(low, high, weight.y) - 0.5) * 128.0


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
