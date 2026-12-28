extends "res://tests/test_phase_three.gd"

const Sounds := preload("res://data/GameAudio.tres")
var _heard: Array[String] = []


func _run() -> void:
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	node_added.connect(_track_sound)
	root.add_child(entry)
	current_scene = entry
	await _ticks(35)
	var island := entry.get_node("Islet")
	var course: Node3D = island.course
	var bag: Node3D = course.resources
	var state: Node3D = course.player_state
	var hud := course.get_node("InventoryHUD")
	var audio := course.get_node("CourseAudio")
	_check("silent_initial_growth", not _heard.has("ripe") and not _heard.has("plant_bed"))
	await _key(KEY_F3)
	var menu := course.get_node("SlimePhysics/Overlay")
	menu.find_child("AudioPanel", true, false).pressed.emit()
	var editor := menu.get_node("AudioEditor") as Control
	_check("gm_mix", not has_group(&"audio_focus_menu") and audio.get_node("Music").bus == &"Music")
	_check("menu_audio", _heard.count("ui_open") == 1 and _heard.has("ui_select"))
	var recording := "--record" in OS.get_cmdline_user_args()
	if recording:
		await _audition(editor)
	else:
		for category in ["Interface", "Pack", "Gather", "Grow", "Craft", "Water"]:
			editor.find_child("Tab" + category, true, false).pressed.emit()
			_check("list_" + category, editor._list.get_child_count() == Sounds.GROUPS[category][1].size())
	await _key(KEY_F3)
	_check("closed", _heard.count("ui_close") == 1 and not editor._preview.playing)
	var clay: Node3D = bag.add_item("clay", state.body.body_center())
	var fruit: Node3D = bag.add_item("berry", state.body.body_center())
	_check("clay", bag.collect_item(clay) and not bag.collect_item(clay) and _heard.count("pick_clay") == 1)
	_check("fruit", bag.collect_item(fruit) and _heard.count("pick_fruit") == 1)
	await _key(KEY_TAB)
	var ambience := AudioServer.get_bus_index(&"Ambience")
	var motion := AudioServer.get_bus_index(&"Motion")
	await _ticks(ceili(0.55 * Engine.physics_ticks_per_second))
	_check("inventory_mix", is_equal_approx(AudioServer.get_bus_volume_db(ambience), -3.0)
			and is_equal_approx(AudioServer.get_bus_volume_db(motion), -6.0))
	hud._move_item(hud._slots[0], hud._slots[1])
	hud._move_item(hud._slots[1], hud._slots[2])
	await _key(KEY_TAB)
	await _ticks(ceili(0.55 * Engine.physics_ticks_per_second))
	_check("close_mix", is_zero_approx(AudioServer.get_bus_volume_db(ambience))
			and is_zero_approx(AudioServer.get_bus_volume_db(motion)))
	for id in ["pack_move", "pack_swap", "pack_open", "pack_close", "pick_fruit"]:
		_check("sort_" + id, _heard.count(id) == 1)
	_check("release", bag.release_last() and _heard.count("spit") == 1)
	bag.consume_carried("clay", 1)
	_check("no_recipe", not bag.transform_cargo([], "flour") and not _heard.has("grind"))

	var garden: Node3D = course.colony.garden
	var plot: RefCounted = garden.crops.plant_plot(course.colony.catalog.structures.mycelium_bed, garden._bed, false)
	var half: float = plot.duration * 0.5
	garden.crops.step(half)
	garden.crops.step(0.1)
	_check("sprout", _heard.count("plant_bed") == 1 and _heard.count("sprout") == 1 and not _heard.has("ripe"))
	garden.crops.step(half)
	garden.crops.step(0.1)
	_check("ripe_once", _heard.count("ripe") == 1 and plot.items.size() == 1)
	_check("cultivated", bag.collect_item(plot.items.front()) and _heard.count("harvest") == 1
			and not _heard.has("pick_fungus"))
	bag.consume_carried("mushroom", 1)

	var swim := audio.get_node("Swim") as AudioStreamPlayer3D
	var dive := audio.get_node("Dive") as AudioStreamPlayer3D
	var land := audio.get_node("Motion") as AudioStreamPlayer3D
	state.water_learned = true
	state.spawn("water", Vector3(11.2, bag.water.level - 0.2, -16.8))
	await _ticks(114)
	_check("float", state.body.touches_water() and not swim.playing and not dive.playing)
	var record: AudioEffectRecord
	if recording:
		record = _start_recording()
	# Reverse after the first glide. A stroke from rest doesn't reach full thrust.
	Input.action_press("move_left")
	var slime := state.body.get_node("Slime") as Node
	var kick := 0.0
	var glide := 0.0
	var at_push := false
	for tick in 80:
		await physics_frame
		if tick == 46:
			Input.action_release("move_left")
			Input.action_press("move_right")
		if slime.motion_sample.get("swim_push", 0.0) > 12.0:
			kick = maxf(kick, swim.volume_linear)
			at_push = at_push or (swim.playing and swim.volume_linear > 0.1 and not dive.playing and not land.playing)
		elif tick >= 30 and tick < 46:
			glide = maxf(glide, swim.volume_linear)
	_check("swim_push", glide > 0.0 and kick > 2.0 * glide)
	_check("swim", at_push and swim.playing and not dive.playing and not land.playing)
	var level := swim.volume_db
	Sounds.tune("swim", Sounds.db("swim") - 6.0, -12.0)
	_check("swim_mix", is_equal_approx(swim.volume_db, level - 6.0) and swim.pitch_scale < 0.65)
	Sounds.reset_cue("swim")
	# Release just after a push, with enough momentum to coast through the quiet band.
	await _ticks(203 - 80)
	Input.action_release("move_right")
	var heard_glide := false
	for tick in 95:
		await physics_frame
		var velocity: Vector3 = state.body.body_velocity()
		var speed := Vector2(velocity.x, velocity.z).length()
		# The recovering belly can still blend in a little underwater sound.
		if speed >= 0.32 and speed <= 0.4 and swim.volume_linear > dive.volume_linear:
			var gain := swim.volume_linear / db_to_linear(Sounds.db("swim"))
			heard_glide = heard_glide or (swim.playing and gain >= 0.20 and gain <= 0.26)
	_check("quiet_glide", heard_glide)
	_check("coast", not swim.playing and not dive.playing)
	Input.action_press("crawl")
	await _ticks(44)
	_check("dive", dive.playing and dive.volume_linear > 0.05 and not swim.playing and not land.playing)
	await _ticks(54)
	Input.action_release("crawl")
	await _ticks(55)
	_check("rise", dive.playing and not swim.playing)
	state.spawn("primitive", state.checkpoint)
	await _ticks(28)
	_check("shore", not swim.playing and not dive.playing)
	if record:
		_finish_recording(record, "swimming")
	# Let the mixer release the last spatial voices before exiting the test process.
	entry.queue_free()
	await create_timer(0.2).timeout
	quit(0 if _passed else 1)


func _track_sound(node: Node) -> void:
	if node.has_meta(&"cue"):
		_heard.append(node.get_meta(&"cue"))


func _start_recording(bus := 0) -> AudioEffectRecord:
	var record := AudioEffectRecord.new()
	AudioServer.add_bus_effect(bus, record)
	record.set_recording_active(true)
	return record


func _finish_recording(record: AudioEffectRecord, label: String, bus := 0) -> void:
	record.set_recording_active(false)
	var wav := record.get_recording()
	AudioServer.remove_bus_effect(bus, AudioServer.get_bus_effect_count(bus) - 1)
	if _passed:
		_check("record_" + label, wav.save_to_wav("res://output/slime-" + label + ".wav") == OK)


func _audition(editor: Control) -> void:
	# Keep ambient events such as rabbit bites out of the isolated preview.
	var bus := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(bus, "ActionPreview")
	editor._preview.bus = "ActionPreview"
	var record := _start_recording(bus)
	for category in ["Interface", "Pack", "Gather", "Grow", "Craft", "Water"]:
		editor.find_child("Tab" + category, true, false).pressed.emit()
		for id: String in Sounds.GROUPS[category][1]:
			if id in ["splash", "surf"]:
				continue
			if editor._id != id:
				editor._list.get_node(id).pressed.emit()
			editor.find_child("Audition", true, false).pressed.emit()
			_check("play_" + id, editor._preview.playing and editor._preview.stream == Sounds.sample(id))
			await _ticks(180 if category == "Water" else (48 if category in ["Grow", "Craft"] else 32))
	editor._stop()
	_finish_recording(record, "actions", bus)
	editor._preview.bus = "Master"
	AudioServer.remove_bus(bus)
