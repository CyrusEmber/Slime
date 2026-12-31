extends "res://tests/test_phase_three.gd"

const LocalizedText := preload("res://scripts/ui/localized_text.gd")


class TextProbe extends Node:
	var writes: Array[String] = []
	var translation_changes := 0
	var text: String:
		set(value):
			text = value
			writes.append(value)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSLATION_CHANGED:
			translation_changes += 1


func _check_bindings(language: Node) -> void:
	var original := preload("res://data/PlayerBindings.tres")
	var custom := original.duplicate(true)
	custom.cargo_collect = KEY_J
	custom.inventory_toggle = KEY_U
	custom.close_menu = KEY_H
	custom.move_forward = KEY_I
	custom.jump = KEY_K
	custom.region_editor = KEY_F8
	custom.place_building = MOUSE_BUTTON_MIDDLE
	custom.crawl_stations[0] = KEY_9
	custom.apply()
	var press := InputEventKey.new()
	press.physical_keycode = KEY_J
	press.pressed = true
	_check("binding_event", press.is_action_pressed("cargo_collect"))
	for locale in ["zh_CN", "en"]:
		language.set_language(locale, false)
		var catalog := TranslationServer.get_translation_object(locale)
		var expanded := true
		for key in catalog.get_message_list():
			if "{key." in key and "{key." in tr(key):
				expanded = false
		_check("all_bindings_" + locale, expanded)
		_check("collect_hint_" + locale, "J" in tr("Press {key.cargo_collect} nearby to toggle the fire."))
		_check("guide_hint_" + locale, "U" in tr("{key.inventory_toggle}  /  {key.close_menu}")
				and "H" in tr("{key.inventory_toggle}  /  {key.close_menu}"))
		_check("movement_hint_" + locale, "IASD" in tr("Drive boat · {key.movement}")
				and "K" in tr("Hold and release {key.jump} to test changes."))
		_check("editor_hint_" + locale, "F8" in tr("{key.region_editor}   开始试玩"))
		_check("station_hint_" + locale, "9" in tr("{key.station_1}  Start pad"))
		var mouse := "中键" if locale == "zh_CN" else "Middle click"
		_check("placement_hint_" + locale, mouse in tr("{key.place_building} to place   ·   {key.cancel_building} to cancel"))
	original.apply()
	_check("restore_bindings", original.key_name(&"cargo_collect") in tr("Press {key.cargo_collect} here to split. Unlocks upgrades."))
	language.set_language("zh_CN", false)


func _click_switch(button: Button) -> void:
	await process_frame
	await process_frame
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	print("Language pointer ", point, " viewport ", root.get_visible_rect(), " hovered ", root.gui_get_hovered_control())
	_check("pointer_hit", root.gui_get_hovered_control() == button)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)
	await _ticks(3)


func _run() -> void:
	var language := root.get_node("Language")
	var original: String = language.settings_path
	var locale := TranslationServer.get_locale()
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] != "language-settings":
		push_error("Run via verify.ps1 language for private settings")
		quit(1)
		return
	language.settings_path = args[1].path_join("language.cfg")
	var probe_path := args[1].path_join("probe.cfg")
	var writable := ConfigFile.new()
	writable.set_value("display", "language", "en")
	var readback := ConfigFile.new()
	var ready: bool = writable.save(probe_path) == OK and readback.load(probe_path) == OK \
			and readback.get_value("display", "language", "") == "en"
	_check("settings_roundtrip", ready)
	if not ready:
		language.settings_path = original
		quit(1)
		return
	language.load_language()
	_check("default_chinese", tr("Build") == "建造")
	_check_bindings(language)
	_check("english_fallback", ProjectSettings.get_setting("internationalization/locale/fallback") == "en")
	for code in ["zh_CN", "en"]:
		var catalog := load("res://localization/%s.po" % code) as Translation
		_check("native_po_" + code, catalog != null and catalog.locale == code)
		language.set_language(code, false)
		var all_loaded := true
		for key in catalog.get_message_list():
			if tr(key) != String(catalog.get_message(key)):
				all_loaded = false
				push_error("Translation mismatch: %s %s" % [code, key])
		_check("catalog_" + code, all_loaded)
	language.load_language()
	var probe := TextProbe.new()
	root.add_child(probe)
	var values := [&"Kilns", 42]
	LocalizedText.bind_text(probe, "%s  %d m", values)
	_check("first_write", probe.writes == ["窑场  42 米"])
	var changes := probe.translation_changes
	language.set_language("zh_CN", false)
	_check("same_locale", probe.translation_changes == changes)
	LocalizedText.bind_text(probe, "%s  %d m", values)
	_check("same_text", probe.writes.size() == 1)
	values[1] = 99
	language.set_language("en", false)
	_check("snapshot", probe.text == "Kilns  42 m")
	language.set_language("en")
	language.set_language("invalid")
	_check("ignore_invalid", TranslationServer.get_locale() == "en")
	root.remove_child(probe)
	language.set_language("zh_CN", false)
	root.add_child(probe)
	_check("reenter", probe.text == "窑场  42 米")
	language.load_language()
	_check("persist_current", TranslationServer.get_locale() == "en")
	probe.queue_free()
	language.set_language("zh_CN", false)
	var sign := Label3D.new()
	LocalizedText.bind_text(sign, "%s  %d m", [&"Kilns", 42])
	root.add_child(sign)
	_check("sign_chinese", sign.text == "窑场  42 米")
	var label := Label.new()
	root.add_child(label)
	LocalizedText.bind_text(label, "Makes   %s", ["Build"])
	_check("literal_argument", label.text == "可制作   Build")
	LocalizedText.bind_text(label, "Seed %d", [34])
	_check("rebind", label.text == "种子 34" and label.get_child_count() == 1)
	var family: Node3D = _start_at_den().get_node("Islet").course.colony
	await _ticks(12)
	var bag: Node3D = family.resources
	_check("discover_gel", bag.collect_item(bag.add_item("gel", family.player.body.body_center())))
	_check("learn_storage", family.garden.build("gel_nest"))
	_check("chinese_unlock", bag.pickup_card._unlocks.text.contains("凝胶巢"))
	await _key(KEY_B)
	await _key(KEY_3)
	var menu: CanvasLayer = family.garden.sites.menu
	_check("chinese_panel", menu._buttons[2].text.contains("储物囊") and menu._requirements.text.contains("奇亚凝胶"))
	var button := menu.find_child("LanguageSwitch", true, false) as Button
	_check("selection_ready", menu.visible and menu.selected == "storage_sac" and button != null)
	button.pressed.emit()
	await _ticks(3)
	_check("english_panel", menu._buttons[2].text.contains("Storage sac") and menu._requirements.text.contains("Chia gel"))
	_check("english_unlock", bag.pickup_card._unlocks.text.contains("Gel nest"))
	_check("same_preview", menu.visible and menu.selected == "storage_sac" and menu.sites.placed.is_empty())
	_check("sign_english", sign.text == "Kilns  42 m")
	_check("latest_value", label.text == "Seed 34")
	LocalizedText.unbind(label)
	label.text = "123"
	sign.queue_free()
	language.set_language("zh_CN", false)
	language.load_language()
	_check("remember_english", tr("Build") == "Build")
	await _key(KEY_F10)
	_check("restore_chinese", tr("Build") == "建造" and menu._buttons[2].text.contains("储物囊"))
	_check("f10_selection", menu.visible and menu.selected == "storage_sac")
	var previous_size := root.size
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280, 720)
	await _click_switch(button)
	_check("pointer_language", TranslationServer.get_locale() == "en" and menu.visible
			and menu.selected == "storage_sac" and menu._buttons[2].text.contains("Storage sac"))
	await _click_switch(button)
	_check("pointer_restore", TranslationServer.get_locale() == "zh_CN" and menu.selected == "storage_sac")
	root.size = previous_size
	_check("unbound", label.text == "123" and label.get_child_count() == 0)
	label.queue_free()
	await _key(KEY_TAB)
	_check("bag_switch", get_first_node_in_group("open_game_menu").find_child("LanguageSwitch", true, false) != null)
	await _key(KEY_F3)
	_check("settings_switch", get_first_node_in_group("open_game_menu").find_child("LanguageSwitch", true, false) != null)
	var settings := get_first_node_in_group("open_game_menu")
	settings.find_child("AudioPanel", true, false).pressed.emit()
	await _ticks(2)
	var editor: Control = settings._gm._audio_panel
	var cue: String = editor._id
	_check("native_chinese", tr("音频编辑器") == "音频编辑器" and editor._info.text.contains("变体"))
	await _key(KEY_F10)
	_check("audio_english", tr("音频编辑器") == "Audio editor" and editor._info.text.contains("variants"))
	_check("editor_english", tr("区域编辑") == "Regions" and tr("重力") == "Gravity")
	await _key(KEY_F10)
	_check("audio_selection", editor._id == cue and editor._info.text.contains("变体"))
	_check("panel_chinese", tr("Island weather") == "岛屿天气" and tr("Buoyancy") == "浮力")
	_check("graphics_chinese", tr("Shadows  Balanced") == "阴影  均衡")
	_check("route_chinese", tr("Kilns") == "窑场" and tr("Lake clay needed") == "需要湖泥")
	_check("action_error_chinese", tr("Out of reach") == "距离太远" and tr("Bag empty") == "背包为空")
	var cfg := ConfigFile.new()
	cfg.set_value("display", "language", "unknown")
	_check("invalid_fixture", cfg.save(language.settings_path) == OK)
	language.set_language("en", false)
	language.load_language()
	_check("invalid_fallback", tr("Build") == "建造")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(language.settings_path))
	language.settings_path = original
	language.set_language(locale, false)
	quit(0 if _passed else 1)
