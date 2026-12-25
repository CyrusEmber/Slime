extends SceneTree

const Sounds := preload("res://data/GameAudio.tres")
const Mixer := preload("res://scripts/audio/bus_mixer.gd")

var _passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, result: bool) -> void:
	print("PASS_", label, "=", result)
	_passed = _passed and result


func _run() -> void:
	var mix := Sounds.mixer
	var examples := {
		"Music": [], "Ambience": ["rain", "campfire", "surf"], "UI": ["pack_move", "ui_accept"],
		"Motion": ["crawl", "move_ice", "swim"], "Action": ["jump", "charge", "fire_land"],
		"Combat": ["guard_release", "impact_wood"], "Interaction": ["swallow", "grind", "spit"],
		"Creature": ["flee", "birth"],
	}
	var voice := AudioStreamPlayer.new()
	for bus: String in examples:
		var index := AudioServer.get_bus_index(bus)
		var direct := bus in ["Ambience", "UI", "Music"]
		_check(bus, index > 0 and AudioServer.get_bus_send(index) == ("Master" if direct else "SFX"))
		for id: String in examples[bus]:
			Sounds.bind_voice(voice, id)
			_check(id, voice.bus == bus)
	voice.free()
	_check("limiter", AudioServer.get_bus_effect(0, 0) is AudioEffectHardLimiter)
	var editor := preload("res://scripts/audio/audio_editor.gd").new()
	root.add_child(editor)
	editor.find_child("OpenMixer", true, false).pressed.emit()
	var slider := editor.find_child("GainMotion", true, false) as VSlider
	_check("mixer", slider.is_visible_in_tree() and not editor._list.is_visible_in_tree())
	slider.value = -4
	_check("motion", is_equal_approx(_db("Motion"), -4.0) and is_zero_approx(_db("Action")))
	editor.find_child("SoloAction", true, false).button_pressed = true
	_check("solo", _muted("Music") and _muted("Motion") and not _muted("SFX") and not _muted("Action"))
	editor.find_child("SoloAction", true, false).button_pressed = false
	editor.find_child("SoloSFX", true, false).button_pressed = true
	_check("family", _muted("Music") and not _muted("Motion") and not _muted("Combat"))
	editor.find_child("MuteMotion", true, false).button_pressed = true
	_check("mute", _muted("Motion") and not _muted("Combat"))
	editor.find_child("PresetB", true, false).pressed.emit()
	_check("preset", is_zero_approx(slider.value) and is_zero_approx(_db("Motion")))
	slider.value = -2
	editor.find_child("StrengthMotion", true, false).value = 50
	if OS.get_cmdline_user_args().size() == 1:
		var path := OS.get_cmdline_user_args()[0].path_join("mixer.cfg")
		_check("save", mix.save(path) == OK)
		var restored := Mixer.new()
		restored.restore(path)
		_check("restore", restored.slot == "B" and restored.solo.is_empty()
				and restored.muted.is_empty() and restored.gain(&"Motion") == -2
				and restored.option("motion_trim") == 50)
		restored.select("A")
		_check("restore_a", _db("Motion") == -4)
	editor.find_child("PresetA", true, false).pressed.emit()
	_check("recall", slider.value == -4)
	editor._mixer._reset()
	_check("reset", not _muted("Motion") and not _muted("Music") and is_zero_approx(_db("Motion")))
	editor.free()
	_dynamics()
	quit(0 if _passed else 1)


func _dynamics() -> void:
	var mix := Sounds.mixer
	var live := preload("res://scripts/audio/mix_dynamics.gd").new(mix)
	var targets := {120: 0.0, 300: -2.0, 600: -4.0, 1200: -6.0}
	for i in range(1, 1201):
		live.advance(1.0 / 60, 3.0, "grass", 0.0, false, false)
		if i in targets:
			_check("trim_%d" % i, is_equal_approx(_db("Motion"), targets[i]) and is_zero_approx(_db("Music")))
	mix.set_gain(&"Motion", -3)
	_check("independent", _db("Motion") == -9 and mix.gain(&"Motion") == -3)
	live.advance(0.1, 3, "rock", 0, false, false)
	_check("surface", _db("Motion") > -9)
	live.advance(0.6, 3, "rock", 0, false, false)
	_check("steady", _db("Motion") == -9)
	live.advance(1, 0, "", 0, false, false)
	_check("rest", _db("Motion") == -3)
	live.landed(2)
	live.advance(0.03, 0, "", 0, false, false)
	_check("light", is_zero_approx(_db("Music")))
	live.landed(6)
	live.advance(0.03, 0, "", 0, false, false)
	_check("heavy", _db("Music") == -2)
	live.hit(&"whip", null, null, Vector3.ZERO, Vector3.ZERO, 1)
	live.advance(0.03, 0, "", 0, false, false)
	_check("hit", _db("Music") == -3)
	live.hit(&"counter", null, null, Vector3.ZERO, Vector3.ZERO, 1)
	live.advance(0.03, 0, "", 0, false, false)
	_check("counter", _db("Music") == -5)
	for i in 40:
		live.advance(1.0 / 60, 0, "", 1, false, false)
	var ambience := AudioServer.get_bus_index(&"Ambience")
	_check("release", is_zero_approx(_db("Music")))
	_check("dive", _db("Ambience") == -2 and AudioServer.is_bus_effect_enabled(ambience, 0))
	live.landed(6)
	live.advance(0.5, 0, "", 0, true, true)
	_check("danger", is_zero_approx(_db("Music")))
	_check("focus", _db("Ambience") == -3 and not AudioServer.is_bus_effect_enabled(ambience, 0))
	mix.set_option("dynamic", 0)
	live.advance(1, 0, "", 1, true, false)
	_check("bypass", is_zero_approx(_db("Ambience")) and _db("Motion") == -3)
	mix.set_option("dynamic", 1)
	live.advance(0.5, 0, "", 1, true, false)
	live.reset()
	_check("exit", _db("Motion") == -3 and not AudioServer.is_bus_effect_enabled(ambience, 0))


func _db(bus: StringName) -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus))


func _muted(bus: StringName) -> bool:
	return AudioServer.is_bus_mute(AudioServer.get_bus_index(bus))
