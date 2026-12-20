extends "res://tests/test_water_combat.gd"

const Sounds := preload("res://data/GameAudio.tres")
var _events: Array[String] = []


func _button(panel: Control, id: String) -> void:
	var button := panel.find_child(id, true, false) as Button
	_check("button_" + id, button.is_visible_in_tree() and not button.disabled)
	button.pressed.emit()


func _run() -> void:
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	await _ticks(35)
	var island := entry.get_node("Islet")
	var course: Node3D = island.course
	var weather: Node = island.weather
	var menu := course.get_node("SlimePhysics/Overlay") as Control
	await _key(KEY_F3)
	_button(menu, "AudioPanel")
	var editor := menu.get_node("AudioEditor") as Control
	var preview := editor.get_node("Preview") as AudioStreamPlayer
	_check("editor", not paused and editor.is_visible_in_tree() and not menu.get_node("Center").visible)
	for key: String in Sounds.GROUPS:
		for id: String in Sounds.GROUPS[key][1]:
			var clip := Sounds.sample(id)
			_check("source_" + id, clip != null and (clip is AudioStreamOggVorbis and clip.loop) == (id in Sounds.LOOPS))
	if "--record" in OS.get_cmdline_user_args():
		await _record(editor)
		_button(editor, "rain")
	else:
		_button(editor, "TabWeather")
	_button(editor, "Audition")
	var rain := weather.get_node("Rain") as AudioStreamPlayer
	var wind := weather.get_node("Wind") as AudioStreamPlayer
	var snow := weather.get_node("Snow") as AudioStreamPlayer
	weather.change({"rain": 1.0, "wind_speed": 8.0})
	await _ticks(65)
	_check("downpour", preview.playing and rain.playing and wind.playing and not snow.playing)
	var before := rain.volume_db
	var gain := editor.find_child("CueGain", true, false) as HSlider
	var shift := editor.find_child("CuePitch", true, false) as HSlider
	gain.value = Sounds.db("rain") - 6.0
	shift.value = -12.0
	_check("live_trim", is_equal_approx(rain.volume_db, before - 6.0)
			and is_equal_approx(preview.volume_db, gain.value)
			and is_equal_approx(rain.pitch_scale, 0.5) and is_equal_approx(preview.pitch_scale, 0.5))
	var path := ProjectSettings.globalize_path("res://assets/audio/arrow.wav")
	editor._picker.file_selected.emit(path)
	await _ticks(3)
	_check("replace_loop", rain.stream is AudioStreamWAV and rain.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD
			and rain.stream == preview.stream and rain.playing and preview.playing)
	editor._picker.file_selected.emit(path + ".missing")
	_check("keep_on_error", Sounds.filename("rain") == path and rain.stream == preview.stream)
	var near := editor.find_child("CueNear", true, false) as HSlider
	var far := editor.find_child("CueFar", true, false) as HSlider
	_check("no_rain_distance", not near.is_visible_in_tree())
	_button(editor, "canopy")
	_check("tree_controls", near.is_visible_in_tree() and near.value == 3 and far.value == 15)
	near.value = 16
	_check("ordered_distances", Sounds.distances("canopy") == Vector2(16, 16.5))
	far.value = 12
	_check("lower_far", Sounds.distances("canopy") == Vector2(11.5, 12))
	_button(editor, "rain")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mix-test="):
			var config := arg.trim_prefix("--mix-test=")
			_check("write", Sounds.save_mix(config) == OK)
			Sounds.reset_cue("rain")
			Sounds.reset_cue("canopy")
			Sounds.load_mix(config)
			_check("reload_distance", Sounds.distances("canopy") == Vector2(11.5, 12))
			_check("reload", Sounds.filename("rain") == path and Sounds.db("rain") == gain.value
					and Sounds.semitones("rain") == -12.0 and rain.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD)
	Sounds.reset_cue("canopy")
	_button(editor, "ResetCue")
	_check("reset", rain.stream == Sounds.rain and is_equal_approx(rain.pitch_scale, 1.0)
			and not preview.playing and rain.playing)
	weather.inspect("held", 1.0)
	await _ticks(3)
	_check("hold", rain.stream_paused)
	weather.inspect("held", 0.0)
	weather.change({"rain": 0.0, "snow": 1.0, "wind_speed": 0.0})
	await _ticks(95)
	_check("snow", snow.playing and not wind.playing and not rain.playing)
	_button(editor, "Audition")
	_button(editor, "TabLife")
	_check("stop_on_category", not preview.playing)
	_button(editor, "Audition")
	await _key(KEY_F3)
	_check("stop_on_close", not preview.playing and not editor.visible)
	await _key(KEY_F3)
	_check("return_to_gm", menu.get_node("Center").is_visible_in_tree())
	await _key(KEY_F3)

	node_added.connect(_track)
	var field: Node3D = course.colony.foraging
	if not field.fruit:
		field.refresh_fruit(60.0)
	field._wait = 0.0
	for i in 3:
		field.step_rabbit(0.05, field.rabbit, false)
	_check("one_flee", _events.count("flee") == 1)
	field.fled = false
	field.step_rabbit(10.0, Vector3.INF, false)
	_check("bite", _events.count("bite") == 1 and not field.fruit)
	var kiln := course.get_node("Kiln")
	kiln._try_fire()
	_check("no_clay", not _events.has("kiln"))
	var bag: Node3D = course.resources
	var state: Node3D = course.player_state
	_check("give_clay", bag.collect_item(bag.add_item("clay", state.body.body_center())))
	kiln._try_fire()
	kiln._try_fire()
	kiln._remaining = 0.01
	await _ticks(3)
	_check("firing", _events.count("kiln") == 1 and _events.count("ceramic") == 1)
	course.camera.set_process_input(false)
	course.camera.reset_orbit()
	var combat := course.get_node("WaterCombat")
	var cap: Area3D = combat.get_children().filter(func(node): return node is Cap).front()
	state.water_learned = true
	state.spawn("water", cap.global_position + Vector3(0, 0.54, 1.8))
	await _ticks(50)
	await _attack(&"water_whip")
	await _attack(&"water_whip")
	await _ticks(30)
	_check("one_swing", _events.count("whip") == 1 and _events.count("water_hit") == 1)
	await _attack(&"water_marble")
	await _ticks(28)
	_check("one_shot", _events.count("marble") == 1 and _events.count("water_hit") == 2)
	await _ticks(60)
	_check("release", not combat.get_children().any(func(node): return node is AudioStreamPlayer3D))
	course._on_stone_contact(course.wall, Vector3.BACK, Vector3.ZERO)
	_check("weak_contact", not _events.has("break_wall"))
	for hit in 2:
		course._on_stone_contact(course.wall, Vector3.BACK, Vector3.FORWARD * 30.0)
	await _ticks(3)
	_check("break_once", _events.count("break_wall") == 1)
	quit(0 if _passed else 1)


func _track(node: Node) -> void:
	if node is AudioStreamPlayer3D and node.has_meta(&"cue"):
		_events.append(node.get_meta(&"cue"))


func _record(editor: Control) -> void:
	var record := AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, record)
	record.set_recording_active(true)
	for key in ["Combat", "Life", "Build", "Weather"]:
		if key != "Combat":
			_button(editor, "Tab" + key)
		for id: String in Sounds.GROUPS[key][1]:
			if editor._id != id:
				_button(editor, id)
			_button(editor, "Audition")
			await _ticks(165 if key == "Weather" else 60)
	editor._stop()
	record.set_recording_active(false)
	var wav := record.get_recording()
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	_check("record", wav.save_to_wav("res://output/slime-events.wav") == OK)
