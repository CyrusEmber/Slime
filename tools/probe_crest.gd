extends SceneTree

## Replay the same swim in play_test with the native ocean or the island fallback.
const PLAY := preload("res://scenes/play_test.tscn")


# Exercise the real selection and fallback paths without touching project settings.
class NoRipplesIsland extends "res://scripts/gen/islet.gd":
	func _build_water(animate_water: bool, environment: Dictionary, rain_rate: float) -> void:
		environment.water.ripple.enabled = false
		super(animate_water, environment, rain_rate)


class MissingCrestIsland extends "res://scripts/gen/islet.gd":
	func _create_crest() -> Node3D:
		return null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [1, 2] or not args[0].is_valid_filename() or args[0] in [".", ".."] \
			or (args.size() == 2 and args[1] not in ["shore", "cruise", "disabled", "fallback"]):
		push_error("Supply a fresh capture label and optionally shore, cruise, disabled or fallback")
		quit(1)
		return
	var folder := ProjectSettings.globalize_path("res://screenshots/islet/").path_join(args[0])
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_recursive_absolute(folder) != OK:
		push_error("Cannot create fresh capture directory")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	var mode := args[1] if args.size() == 2 else "swim"
	var scene := PLAY.instantiate()
	var island := scene.get_node("Islet")
	if mode in ["disabled", "fallback"]:
		island.set_script(NoRipplesIsland if mode == "disabled" else MissingCrestIsland)
		island.playable = true
	root.add_child(scene)
	current_scene = scene
	for layer in scene.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	var native := island.get_node_or_null("NativeCrest")
	var enabled := bool(island._environment_settings.water.get("ripple", {}).get("enabled", false))
	var full_ocean := OS.get_environment("SLIME_ISLAND_WATER") == "0" and mode != "fallback"
	var legacy := OS.get_environment("SLIME_LEGACY_FLANKS") == "1"
	var expect_crest := full_ocean or (enabled and not legacy and mode != "fallback")
	var field := island.get_node_or_null("Ripples")
	if expect_crest != (native != null) or full_ocean == island.has_node("Water") \
			or (field != null) != (enabled and not full_ocean):
		push_error("Unexpected water implementation")
		quit(1)
		return
	var state = island.course.player_state
	var camera: Camera3D = island.camera
	camera.set_process_input(false)
	camera._orbit_yaw = 0.0
	for i in 20:
		await physics_frame
	if not full_ocean:
		var flow = field._flow if field != null else null
		var surface: ShaderMaterial = island.get_node("Water").material_override
		var sun: Vector3 = surface.get_shader_parameter("sun_direction_world")
		var want_fft := OS.get_environment("SLIME_ANALYTIC_WATER") != "1"
		if bool(surface.get_shader_parameter("ocean_waves")) != want_fft \
				or not sun.is_equal_approx(island._weather_rig.sun_direction()):
			push_error("Unexpected island wave or sunlight settings")
			quit(1)
			return
		if not enabled:
			if surface.get_shader_parameter("ripple_enabled"):
				push_error("Ripple shading still active")
				quit(1)
				return
		elif native == null:
			if flow == null or not flow.ready or (legacy and flow.dynamic_waves != null):
				push_error("Unexpected fallback solver")
				quit(1)
				return
		elif flow != null \
				or native.has_node("CrestSheet") or native.has_node("CrestSpray") \
				or not surface.get_shader_parameter("ld_animated_waves") is Texture2DArrayRD \
				or not surface.get_shader_parameter("ld_foam") is Texture2DArrayRD \
				or float(surface.get_shader_parameter("ocean_scale")) <= 0.0:
			push_error("Expected native Crest interaction on island water")
			quit(1)
			return
		print("Island water, native contact: ", native != null)
	var shore := mode == "shore"
	state.spawn("water", Vector3(2.60, 0.7, -2.70) if shore else Vector3(3.7, 0.7, -7.50))
	if mode != "swim":
		# Same low-density control as probe_wake cruise.
		state.body.get_node("Slime").relative_density = 0.0
	camera.set_physics_process(false)
	var focus := Vector3(5.5, 0.05, -7.50)
	var offset := Vector3(-1.2, 1.85, 3.25)
	if shore:
		focus = Vector3(4.3, 0.02, -2.70)
		offset = Vector3(0.35, 2.2, 3.6) * 1.35
	camera.look_at_from_position(focus + offset, focus)
	var frames := []
	var ridges := []
	var fallback_active := false
	var first := Engine.get_physics_frames()
	for tick in range(1, 181):
		if tick == 46:
			Input.action_press("move_right")
		if tick == 108:
			Input.action_release("move_right")
		await physics_frame
		if tick % 3 != 0:
			continue
		await RenderingServer.frame_post_draw
		var pos: Vector3 = state.body.body_center()
		var frame := root.get_texture().get_image()
		if frame.get_size() != Vector2i(1280, 720):
			frame.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
		if Engine.get_physics_frames() != first + tick or not pos.is_finite() \
				or frame.save_jpg(folder.path_join("swim_%03d.jpg" % tick), 0.96) != OK:
			push_error("Invalid replay frame at tick %d" % tick)
			quit(1)
			return
		if field != null:
			if field._spray_bound or field._spray.active_count() > 0 or field._spray._bow != null \
					or not field._spray._crowns.is_empty() or not field._spray._fans.is_empty():
				push_error("Sheet or droplets active at tick %d" % tick)
				quit(1)
				return
			fallback_active = fallback_active or field._flow_left > 0.0
		if not shore and tick in [78, 90, 105]:
			ridges.append(_ridge_contrast(frame))
		frames.append({"tick": tick, "pos": [pos.x, pos.y, pos.z]})
	var result := {"frames": frames, "mode": mode, "ridge_contrast": ridges}
	if not shore:
		print("Entry ridge contrast: ", ridges)
		var visible := ridges.filter(func(c): return c >= 0.13).size() >= 2
		if (enabled and native != null and not visible) or (not enabled and visible):
			push_error("Unexpected visible entry ridge")
			quit(1)
			return
	if field != null and native == null and not fallback_active:
		push_error("Island fallback failed to generate a wake")
		quit(1)
		return
	if frames.back().pos[0] <= frames.front().pos[0]:
		push_error("Swim did not advance")
		quit(1)
		return
	if native != null:
		result["fft"] = native.WaveUpdates()
		result["contact"] = native.ContactUpdates()
		print("Crest FFT %d contact %d" % [result.fft, result.contact])
		if (result.fft > 0) != full_ocean or (result.contact > 0) != enabled \
				or native.has_node("CrestContact") != enabled \
				or native.get_node("CrestOcean")._createDynamicWaveSim != enabled:
			push_error("Unexpected native FFT or sphere activity")
			quit(1)
			return
	var file := FileAccess.open(folder.path_join("metrics.json"), FileAccess.WRITE)
	if not file:
		quit(1)
		return
	file.store_string(JSON.stringify(result))
	file.close()
	print("SWIM ", frames[0].pos, " -> ", frames.back().pos)
	quit(0)

# Fixed 1280x720 open-water view. The swimmer has left this band by tick 78.
# A narrow bright crest must span at least half the columns, unlike a glint.
func _ridge_contrast(frame: Image) -> float:
	var peaks := PackedFloat32Array()
	for x in range(270, 430, 3):
		var peak := 0.0
		for y in range(310, 374):
			var above := frame.get_pixel(x, y - 6).get_luminance()
			var below := frame.get_pixel(x, y + 6).get_luminance()
			peak = maxf(peak, frame.get_pixel(x, y).get_luminance() - 0.5 * (above + below))
		peaks.append(peak)
	peaks.sort()
	return peaks[peaks.size() >> 1]
