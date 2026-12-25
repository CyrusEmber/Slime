extends RefCounted
## The GameAudio resource owns the live faders. Monitoring is session-only.
const PATH := "user://slime_mixer.cfg"
const BUSES := [&"Master", &"Music", &"Ambience", &"UI", &"SFX",
		&"Motion", &"Action", &"Combat", &"Interaction", &"Creature"]
const SLOTS := ["A", "B", "C"]
const OPTIONS := {"motion_trim": 100, "music_duck": 100, "dynamic": 1}

var slot := "A"
var muted := {}
var solo := {}
var offsets := {&"Motion": 0.0, &"Music": 0.0, &"Ambience": 0.0}
var _depth := 0.0
var _presets := {"A": {}, "B": {}, "C": {}}
var _loaded := false


func gain(bus: StringName) -> float:
	return _presets[slot].get(bus, 0.0)


func set_gain(bus: StringName, db: float) -> void:
	_presets[slot][bus] = clampf(db, -60.0, 6.0)
	_apply(bus)


func _apply(bus: StringName) -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), gain(bus) + offsets.get(bus, 0.0))


func option(key: String) -> int:
	return _presets[slot].get(key, OPTIONS[key])


func set_option(key: String, value: int) -> void:
	_presets[slot][key] = clampi(value, 0, 1 if key == "dynamic" else 150)


func offset(bus: StringName, db: float) -> void:
	if not is_equal_approx(offsets[bus], db):
		offsets[bus] = db
		_apply(bus)


func underwater(depth: float) -> void:
	if is_equal_approx(depth, _depth):
		return
	var index := AudioServer.get_bus_index(&"Ambience")
	var filter := AudioServer.get_bus_effect(index, 0) as AudioEffectLowPassFilter
	filter.cutoff_hz = lerpf(20000.0, 4200.0, depth)
	if (depth > 0) != (_depth > 0):
		AudioServer.set_bus_effect_enabled(index, 0, depth > 0)
	_depth = depth


func monitor(bus: StringName, enabled: bool, isolate: bool) -> void:
	var states := solo if isolate else muted
	if enabled:
		states[bus] = true
	else:
		states.erase(bus)
	# Keep both the return and all its sends audible when soloing SFX.
	var child_solo := false
	for key: StringName in solo:
		if AudioServer.get_bus_send(AudioServer.get_bus_index(key)) == &"SFX":
			child_solo = true
	for key: StringName in BUSES:
		var index := AudioServer.get_bus_index(key)
		var audible := solo.is_empty() or key == &"Master" or key in solo
		if key == &"SFX":
			audible = audible or child_solo
		elif key != &"Master" and AudioServer.get_bus_send(index) == &"SFX":
			audible = audible or &"SFX" in solo
		AudioServer.set_bus_mute(index, key in muted or not audible)


func select(id: String) -> void:
	slot = id
	for bus: StringName in BUSES:
		_apply(bus)


func reset() -> void:
	_presets[slot].clear()
	muted.clear()
	solo.clear()
	monitor(&"Master", false, false)
	select(slot)


func save(path := PATH) -> Error:
	var config := ConfigFile.new()
	config.set_value("mixer", "active", slot)
	for id: String in SLOTS:
		for key: String in OPTIONS:
			config.set_value(id, key, _presets[id].get(key, OPTIONS[key]))
		for bus: StringName in BUSES:
			config.set_value(id, bus, _presets[id].get(bus, 0.0))
	return config.save(path)


func restore(path := PATH) -> void:
	if _loaded:
		return
	_loaded = true
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return
	for id: String in SLOTS:
		slot = id
		for key: String in OPTIONS:
			var setting = config.get_value(id, key, OPTIONS[key])
			if setting is int:
				set_option(key, setting)
		for bus: StringName in BUSES:
			var value = config.get_value(id, bus, 0.0)
			if typeof(value) in [TYPE_FLOAT, TYPE_INT] and is_finite(value):
				_presets[id][bus] = clampf(value, -60.0, 6.0)
	var active = config.get_value("mixer", "active", "A")
	select(active if active in SLOTS else "A")
