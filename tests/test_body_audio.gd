extends "res://tests/test_action_audio.gd"

const CATEGORIES := ["Forms", "Charge", "Impact", "Burn", "Damage", "Death"]


func _run() -> void:
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	node_added.connect(_track_sound)
	root.add_child(entry)
	current_scene = entry
	await _ticks(55)
	var course: Node3D = entry.get_node("Islet").course
	var state: Node3D = course.player_state
	var audio := course.get_node("CourseAudio")
	var recording := "--record" in OS.get_cmdline_user_args()
	_check("quiet_spawn", not _heard.has("shift_primitive") and not _heard.has("revive"))
	var ear := AudioListener3D.new()
	entry.add_child(ear)
	ear.make_current()
	for place in ["Kiln", "Outpost"]:
		var hearth := course.get_node(place + "/Hearth") as AudioStreamPlayer3D
		ear.global_position = hearth.global_position + Vector3.UP * (hearth.max_distance + 1.0)
		await _ticks(3)
		_check("silent_" + place, not hearth.playing and audio._voices.metrics().virtual >= 1)
		ear.global_position = hearth.global_position
		await _ticks(3)
		_check("hearth_" + place, hearth.playing and hearth.stream == Sounds.sample("campfire"))
	paused = true
	var before: float = audio._voices._clock
	for i in 4:
		await process_frame
	_check("timeline_paused", audio._voices._clock == before)
	paused = false
	ear.queue_free()
	await _key(KEY_F3)
	var menu := course.get_node("SlimePhysics/Overlay")
	menu.find_child("AudioPanel", true, false).pressed.emit()
	var editor := menu.get_node("AudioEditor") as Control
	for category in CATEGORIES:
		editor.find_child("Tab" + category, true, false).pressed.emit()
		_check("list_" + category, editor._list.get_child_count() == Sounds.GROUPS[category][1].size())
	if recording:
		await _audition(editor)
	await _key(KEY_F3)
	await _ticks(30)
	var record: AudioEffectRecord
	if recording:
		record = _start_recording()
	await _jump(state, audio)
	await _forms(state, audio)
	await _walls(course, state)
	await _damage(course, state)
	if record:
		_finish_recording(record, "body-play")
	await _other_forms(course, state)
	entry.queue_free()
	await create_timer(0.2).timeout
	quit(0 if _passed else 1)


func _jump(state: Node3D, audio: Node) -> void:
	var charge := audio.get_node("Charge") as AudioStreamPlayer3D
	Input.action_press("jump")
	await _ticks(14)
	var pitch := charge.pitch_scale
	_check("charging", charge.playing and pitch < 1.2 and not _heard.has("charged"))
	await _ticks(48)
	_check("full_once", charge.playing and charge.pitch_scale > pitch and _heard.count("charged") == 1)
	var full_pitch := charge.pitch_scale
	Sounds.tune("charge", Sounds.db("charge"), -12.0)
	_check("live_charge_pitch", is_equal_approx(charge.pitch_scale, full_pitch * 0.5))
	Sounds.reset_cue("charge")
	Input.action_release("jump")
	await _ticks(12)
	_check("released", not charge.playing)
	await _ticks(90)
	Input.action_press("jump")
	await _ticks(12)
	var slime: SoftBody3D = state.body.get_node("Slime")
	_check("second_charge", charge.playing)
	slime.cancel_jump_charge()
	Input.action_release("jump")
	await _ticks(9)
	_check("cancelled", not charge.playing and _heard.count("charged") == 1)


func _forms(state: Node3D, audio: Node) -> void:
	var blaze := audio.get_node("Blaze") as AudioStreamPlayer3D
	var point: Vector3 = state.checkpoint + Vector3.UP * 0.4
	state.spawn("primitive", point)
	state.rebuild_body()
	_check("no_false_shift", not state.debug_form("primitive") and not state.debug_form("water")
			and not _heard.has("shift_primitive") and not _heard.has("shift_water"))
	_check("fire", state.debug_form("fire") and _heard.count("shift_fire") == 1)
	await _ticks(35)
	_check("burn", blaze.playing and _heard.count("shift_fire") == 1)
	_check("stone", state.debug_form("stone") and _heard.count("shift_stone") == 1)
	await _ticks(34)
	_check("cooled", not blaze.playing)
	_check("gel", state.debug_form("primitive") and _heard.count("shift_primitive") == 1)
	await _ticks(30)


func _walls(course: Node3D, state: Node3D) -> void:
	# The same wall takes a soft impact, a light stone impact and finally a breaking ram.
	var at: Vector3 = course.wall.global_position + Vector3.BACK * 1.02
	state.spawn("primitive", at)
	await _ticks(4)
	var slime: SoftBody3D = state.body.get_node("Slime")
	slime.apply_central_impulse(Vector3.FORWARD * 5.0 * slime.total_mass)
	await _ticks(40)
	_check("soft_wall", _heard.count("soft_bump") == 1)
	state.spawn("stone", at)
	state.body.linear_velocity = Vector3.FORWARD * 3.4
	await _ticks(36)
	_check("hard_wall", _heard.count("stone_hit") == 1 and not _heard.has("break_wall"))
	state.spawn("stone", at)
	state.body.linear_velocity = Vector3.FORWARD * 7.0
	await _ticks(44)
	_check("ram_once", _heard.count("break_wall") == 1 and _heard.count("stone_hit") == 1)


func _damage(course: Node3D, state: Node3D) -> void:
	var bag: Node3D = course.resources
	var blaze := course.get_node("CourseAudio/Blaze") as AudioStreamPlayer3D
	var fire: Node3D = course.colony.campfire
	_heard.clear()
	var camp: Array[String] = []
	var actor: Array[String] = []
	fire.child_entered_tree.connect(func(node): camp.append(node.get_meta(&"cue", "")))
	blaze.get_parent().child_entered_tree.connect(func(node): actor.append(node.get_meta(&"cue", "")))
	fire.toggle()
	await _ticks(30)
	fire.toggle()
	await _ticks(30)
	_check("campfire", camp.count("ignite") == 1 and camp.count("snuff") == 1)
	state.spawn("primitive", state.checkpoint)
	await _ticks(28)
	bag.oil_reaction.set_carried(true)
	_check("oil", bag.oil_reaction.ignite(Vector3.LEFT))
	await _ticks(72)
	_check("scald", blaze.playing and _heard.count("scald") == 1 and actor.count("ignite") == 1
			and not _heard.has("shift_primitive") and not _heard.has("hurt"))
	bag.oil_reaction.rinse_pending = true
	await _ticks(28)
	_check("rinsed", not blaze.playing and actor.count("snuff") == 1)
	state.body.landed.emit(bag.settings.fall_threshold_mps)
	await _ticks(2)
	_check("safe_landing", not _heard.has("fall_hurt"))
	state.body.landed.emit(bag.settings.fall_threshold_mps + 1.5)
	await _ticks(32)
	_check("injured", _heard.count("fall_hurt") == 1)
	bag.respawn()
	await _ticks(30)
	_check("manual_reset", not _heard.has("death") and not _heard.has("revive"))
	bag.take_damage(2.0)
	await _ticks(5)
	_check("fatal", _heard.count("death") == 1 and not _heard.has("revive") and not _heard.has("hurt"))
	await _ticks(88)
	_check("revived", _heard.count("revive") == 1 and is_equal_approx(state.volume_ratio, 0.2)
			and not _heard.has("shift_primitive"))


func _other_forms(course: Node3D, state: Node3D) -> void:
	state.spawn("primitive", state.checkpoint + Vector3.UP * 1.3)
	state.unlock_variant("resonance", "stone")
	state.water_learned = true
	state.water_amount = state.evolution.capacity
	_heard.clear()
	for form in ["water", "stone", "resonance", "rock", "primitive"]:
		_check("change_" + form, state.debug_form(form) and _heard.count("shift_" + form) == 1)
		await _ticks(3)
	state.spawn("stone", Vector3(0, -12, 0))
	await _ticks(38)
	_check("void", _heard.count("death") == 1 and _heard.count("revive") == 1)


func _audition(editor: Control) -> void:
	var bus := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(bus, "BodyPreview")
	editor._preview.bus = "BodyPreview"
	var record := _start_recording(bus)
	for category in CATEGORIES:
		editor.find_child("Tab" + category, true, false).pressed.emit()
		for id: String in Sounds.GROUPS[category][1]:
			if id == "hurt":
				continue
			if editor._id != id:
				editor._list.get_node(id).pressed.emit()
			editor.find_child("Audition", true, false).pressed.emit()
			_check("play_" + id, editor._preview.playing and editor._preview.stream == Sounds.sample(id))
			var long_tail := id in ["shift_resonance", "tree_fall", "death", "revive"]
			await _ticks(96 if id in Sounds.LOOPS else (62 if long_tail else 36))
	editor._stop()
	_finish_recording(record, "body", bus)
	editor._preview.bus = "Master"
	AudioServer.remove_bus(bus)
