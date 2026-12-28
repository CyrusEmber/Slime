extends SceneTree

const Graphics := preload("res://scripts/render/game_graphics.gd")
const Rig := preload("res://scripts/render/islet_sunset.gd")
var failed := false


class ShadowSubject extends Node3D:
	func body_center() -> Vector3:
		return global_position


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	failed = failed or not ok


func _choose(button: OptionButton, index: int) -> void:
	button.select(index)
	button.item_selected.emit(index)


func _run() -> void:
	var scratch := DirAccess.create_temp("slime-graphics")
	if not scratch:
		quit(1)
		return
	var path := scratch.get_current_dir().path_join("graphics.cfg")
	var view := SubViewport.new()
	view.size = Vector2i(3840, 2160)
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(view)
	var rig := Rig.new()
	view.add_child(rig)
	rig._environment = Environment.new()
	rig._environment.ssil_enabled = true
	var sun := DirectionalLight3D.new()
	rig._sun = sun
	rig.add_child(sun)
	var row := Graphics.new()
	view.add_child(row)
	row.profile_path = path
	row.setup(rig)
	_check("graphics_defaults", view.msaa_3d == Viewport.MSAA_4X and view.scaling_3d_scale == 1.0
			and sun.shadow_enabled and sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			and sun.directional_shadow_max_distance == 30.0 and not FileAccess.file_exists(path))
	var scale := row.get_node("RenderScale") as OptionButton
	var grass := row.get_node("GrassQuality") as OptionButton
	_check("grass_default", grass.selected == Rig.Grass.HIGH)
	_choose(grass, Rig.Grass.LOW)
	_check("grass_low", rig.grass_quality == Rig.Grass.LOW)
	_choose(grass, Rig.Grass.MEDIUM)
	_check("grass_medium", rig.grass_quality == Rig.Grass.MEDIUM)
	var previous_locale := TranslationServer.get_locale()
	for locale in ["zh_CN", "en"]:
		TranslationServer.set_locale(locale)
		_check("grass_language_" + locale, grass.selected == Rig.Grass.MEDIUM
				and grass.tr(grass.get_item_text(1)) == ("草地  中" if locale == "zh_CN" else "Grass  Medium"))
	TranslationServer.set_locale(previous_locale)
	var shadows := row.get_node("Shadows") as OptionButton
	var denoise := row.get_node("SunDenoise") as OptionButton
	_check("sun_default_off", denoise.selected == 0)
	_check("sun_module_registered", ClassDB.class_exists(&"SlimeSunShadows"))
	var supported := RenderingServer.get_current_rendering_method() == "forward_plus"
	_check("sun_available", denoise.disabled != supported)
	for taa in [false, true]:
		view.use_taa = taa
		_choose(denoise, 0)
		_check("sun_off_taa_%s" % taa, view.use_taa == taa)
		_choose(denoise, 1)
		_check("sun_on_taa_%s" % taa, view.use_taa == taa)
	var indirect := row.get_node("Indirect") as OptionButton
	var ray := row.get_node("RayShadows") as OptionButton
	var slime_ssr := row.get_node("SlimeSSR") as OptionButton
	var wet_ssr := row.get_node("WetSSR") as OptionButton
	_check("rt_default_off", ray.selected == 0)
	_check("slime_ssr_default_off", slime_ssr.selected == 0)
	_check("wet_ssr_default_on", wet_ssr.selected == 1)
	_choose(wet_ssr, 3)
	_check("probe_mode", rig._environment.ssr_enabled and rig._wet_player_requested and rig._street_probe_requested)
	_choose(wet_ssr, 0)
	_check("probe_off", not rig._street_probe_requested)
	_check("wet_ssr_off", wet_ssr.selected == 0 and not rig._environment.ssr_enabled and not rig._wet_player_requested)
	_choose(wet_ssr, 2)
	_check("scene_only", rig._environment.ssr_enabled and not rig._wet_player_requested)
	_choose(wet_ssr, 1)
	_check("wet_ssr_on", wet_ssr.selected == 1 and rig._wet_player_requested)
	_check("legacy_gel_no_probe", not rig._street_probe_requested)
	_check("wet_ssr_engine", rig._environment.ssr_enabled and rig._environment.ssr_max_steps == 48)
	_choose(slime_ssr, 1)
	_check("slime_ssr_on", slime_ssr.selected == 1)
	_check("slime_ssr_independent", ray.selected == 0 and indirect.selected == 0)
	if not RenderingServer.get_rendering_device():
		_check("rt_no_device", ray.disabled)
	_check("gi_default", not rig._environment.sdfgi_enabled and rig._environment.ssil_enabled)
	_choose(indirect, 1)
	_check("gi_on", rig._environment.sdfgi_enabled and rig._environment.sdfgi_cascades == 2
			and rig._environment.sdfgi_use_occlusion and rig._environment.ssil_enabled)
	var camera := Camera3D.new()
	view.add_child(camera)
	camera.make_current()
	var fixtures: Array[OmniLight3D] = []
	for i in 6:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0, 0, -2 - i)
		lamp.omni_range = 2.4
		lamp.add_to_group(&"kingdom_shadow_candidates")
		view.add_child(lamp)
		fixtures.append(lamp)
	rig._update_local_shadows()
	var shadowed := func(lamp): return lamp.shadow_enabled
	_check("balanced_local", fixtures.filter(shadowed) == fixtures.slice(0, 2))
	fixtures[2].position.z = -2.95
	rig._update_local_shadows()
	_check("stable_slots", not fixtures[2].shadow_enabled)
	fixtures[0].hide()
	rig._update_local_shadows()
	_check("hidden_releases", not fixtures[0].shadow_enabled and fixtures[2].shadow_enabled)
	var room := OmniLight3D.new()
	room.position.z = -11.0
	room.omni_range = 1.0
	room.add_to_group(&"room_shadow_candidates")
	view.add_child(room)
	fixtures.append(room)
	var subject := ShadowSubject.new()
	view.add_child(subject)
	subject.position = room.position
	rig.shadow_subject = subject
	rig._update_local_shadows()
	_check("player_shadow_priority", room.shadow_enabled and fixtures.filter(shadowed).size() == 2)
	subject.free()
	rig._sheltered_camera = camera
	rig._update_local_shadows()
	_check("shelter_budget", room.shadow_enabled and fixtures.filter(shadowed).size() == 2)
	camera.rotation.y = PI
	rig._update_local_shadows()
	_check("room_turn_releases", not room.shadow_enabled and room.light_energy == 1.0)
	camera.rotation.y = 0
	rig._update_local_shadows()
	_choose(scale, 2)
	_check("internal_resolution", view.size == Vector2i(3840, 2160) and scale.text.contains("2560×1440")
			and is_equal_approx(view.scaling_3d_scale, 2.0 / 3.0))
	view.size = Vector2i(1920, 1080)
	_check("resize_label", scale.text.contains("1280×720"))
	_choose(row.get_node("MSAA"), Viewport.MSAA_2X)
	_choose(shadows, Rig.Shadows.OFF)
	_check("sun_suspended", denoise.disabled and denoise.selected == 1)
	_check("local_off", not fixtures.any(shadowed))
	_check("shadows_off", not sun.shadow_enabled and view.msaa_3d == Viewport.MSAA_2X)
	_choose(shadows, Rig.Shadows.LOW)
	_check("low_local", fixtures.filter(shadowed) == [room])
	_check("sun_resume", denoise.disabled != supported and denoise.selected == 1)
	_check("low_shadows", sun.shadow_enabled and sun.directional_shadow_max_distance == 18.0
			and is_equal_approx(sun.directional_shadow_split_1 * sun.directional_shadow_max_distance, 8.1))
	_choose(shadows, Rig.Shadows.HIGH)
	_check("high_local", fixtures.filter(shadowed).size() == 4)
	camera.position.z = 100.0
	rig._update_local_shadows()
	_check("far_releases", not fixtures.any(shadowed))
	_check("original_shadows", sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			and sun.directional_shadow_max_distance == 30.0 and is_equal_approx(sun.directional_shadow_split_1, 0.1))
	_choose(wet_ssr, 2)
	row.free()
	_check("restore_viewport", view.msaa_3d == Viewport.MSAA_DISABLED and view.scaling_3d_scale == 1.0)
	var saved := ConfigFile.new()
	_check("rt_saved_off", saved.load(path) == OK and saved.get_value("graphics", "RayShadows") == 0)
	_check("gel_saved_on", saved.get_value("graphics", "SlimeSSR") == 1)
	_check("sun_saved_on", saved.get_value("graphics", "SunDenoise") == 1)
	_check("wet_scene_saved", saved.get_value("graphics", "WetSSR") == 2)
	_check("grass_saved", saved.get_value("graphics", "GrassQuality") == 1)
	saved.set_value("graphics", "RayShadows", 1)
	_check("save_request", saved.save(path) == OK)
	row = Graphics.new()
	view.add_child(row)
	row.profile_path = path
	row.setup(rig)
	_check("grass_restore", row.get_node("GrassQuality").selected == 1 and rig.grass_quality == 1)
	_check("rt_restore_support", row.get_node("RayShadows").selected == int(not row.get_node("RayShadows").disabled))
	slime_ssr = row.get_node("SlimeSSR")
	_check("gel_restored", slime_ssr.selected == 1)
	_check("sun_restored", row.get_node("SunDenoise").selected == 1 and view.use_taa)
	_check("wet_scene_restored", row.get_node("WetSSR").selected == 2
			and rig._environment.ssr_enabled and not rig._wet_player_requested)
	_choose(slime_ssr, 0)
	_check("slime_ssr_off", slime_ssr.selected == 0)
	_check("reload_graphics", view.msaa_3d == Viewport.MSAA_2X and is_equal_approx(view.scaling_3d_scale, 2.0 / 3.0)
			and row.get_node("Shadows").selected == Rig.Shadows.HIGH
			and row.get_node("Indirect").selected == 1)
	_choose(row.get_node("Indirect"), 0)
	_check("gi_off", not rig._environment.sdfgi_enabled and rig._environment.ssil_enabled)
	view.free()
	quit(int(failed))
