extends Node

## Weather can be held or replayed while the live island day continues.
const WeatherState := preload("res://scripts/environment/weather_state.gd")
const Sounds := preload("res://data/GameAudio.tres")
const MAX_STEPS := 60 * 60 * 5
const DAY_SPEEDS := [1, 5, 15, 60, 240]

var state := WeatherState.new()
var schedule := preload("res://scripts/environment/weather_schedule.gd").new()
var surfaces := preload("res://scripts/environment/weather_surfaces.gd").new()
var wind := preload("res://scripts/environment/weather_wind.gd").new()
var precipitation := preload("res://scripts/render/precipitation.gd").new()
var atmosphere := preload("res://scripts/render/weather_atmosphere.gd").new()
var recording := false
var replaying := false
var day_paused := false
var day_speed := 1
var _island: Node3D
var _camera: Camera3D
var _rig: Node3D
var _start := {}
var _frames: Array = []
var _edits: Array = []
var _cursor := 0
var _edit := 0
var _camera_active := false
var _return_pose: Transform3D
var _return_fov := 0.0
var _reduce_playback := false
var _beds := {}
var _rain_filter: AudioEffectLowPassFilter
var _rain_bus: StringName
var _live_minutes := 1080.0
var _take_minutes := 0.0
var _review_hour := -1.0


func hour() -> float:
	if _review_hour >= 0.0:
		return _review_hour
	return (_take_minutes if replaying else _live_minutes) / 60.0


func set_review_hour(value: float) -> void:
	_review_hour = value
	_rig.sample(state, hour())


func can_edit_day() -> bool:
	return not replaying and _review_hour < 0.0 and _island.playable


func set_day_minute(minute: int) -> void:
	if can_edit_day() and minute >= 0 and minute < 1440:
		_live_minutes = minute
		_rig.sample(state, hour())


func set_day_speed(speed: int) -> void:
	if can_edit_day() and speed in DAY_SPEEDS:
		day_speed = speed


func toggle_day_pause() -> void:
	if can_edit_day():
		day_paused = not day_paused


func setup(island: Node3D, rig: Node3D, settings: Dictionary) -> void:
	_island = island
	_rig = rig
	_camera = island.camera
	state.configure(settings, island.weather_preset, get_node("/root/WetnessState").get_wetness())
	if island.playable:
		var sequence_seed := int(settings.weather_seed)
		if island.weather_seed_override == null:
			var source := RandomNumberGenerator.new()
			source.randomize()
			sequence_seed = source.randi()
		if not schedule.configure(settings, sequence_seed):
			push_error("Invalid automatic weather routes")
			get_tree().quit(1)
			return
		if island.scene_file_path != "res://scenes/pcg_test.tscn":
			schedule.start(state)
	surfaces.setup(island, state)
	wind.setup(island)
	precipitation.name = "Precipitation"
	add_child(precipitation)
	precipitation.setup(island, surfaces.exposure, int(settings.weather_seed))
	atmosphere.name = "Atmosphere"
	add_child(atmosphere)
	atmosphere.setup(island, state, surfaces.exposure)
	if island.playable:
		for id in ["rain", "wind", "snow"]:
			var voice := AudioStreamPlayer.new()
			voice.name = id.capitalize()
			Sounds.bind_voice(voice, id)
			add_child(voice)
			_beds[id] = voice
		# Filter only rain. Surf, wind and other ambience keep their own perspective.
		_rain_bus = StringName("Rain_%d" % get_instance_id())
		var index := AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(index, _rain_bus)
		AudioServer.set_bus_send(index, _beds.rain.bus)
		_rain_filter = AudioEffectLowPassFilter.new()
		_rain_filter.cutoff_hz = 7600.0
		_rain_filter.resonance = 0.1
		AudioServer.add_bus_effect(index, _rain_filter)
		_beds.rain.bus = _rain_bus
	if island.inspection_props:
		island.inspection_props.preview_cover_changed.connect(_preview_cover)
	# Use this tick's soft/rigid water probes, before vegetation and heat at 100+.
	process_physics_priority = 1
	set_physics_process(island.playable)
	publish()


func _preview_cover(boxes: Array[AABB]) -> void:
	# Editing a PCG layout changes shelter while preserving the frozen weather sample.
	surfaces.set_cover(boxes, _island)
	precipitation.set_exposure(surfaces.exposure)
	atmosphere.set_exposure(_island, surfaces.exposure)


func publish() -> void:
	_island.weather_preset = state.preset
	surfaces.publish()
	wind.publish(state)
	precipitation.publish(state, _rig.streak_speed)
	atmosphere.publish()
	for voice: AudioStreamPlayer in _beds.values():
		if voice.stream_paused != state.held:
			voice.stream_paused = state.held
	_rig.sample(state, hour())


func set_automatic(enabled: bool) -> void:
	if replaying or not _island.playable or schedule.automatic == enabled:
		return
	_mode(enabled)
	_record(["mode", enabled])
	publish()


func _mode(enabled: bool) -> void:
	state.stop_blending()
	if enabled:
		schedule.resume(state)
	else:
		schedule.automatic = false


func _manual(fields: Dictionary, seconds: float, preset: String) -> bool:
	# Presets already replace every channel. An individual edit must also
	# cancel the other automatic ramps, but only once validation succeeds.
	var valid := state.adjust(fields, seconds, schedule.automatic) if preset.is_empty() \
			else state.select(preset, seconds)
	if valid:
		schedule.automatic = false
	return valid


func change(fields: Dictionary, seconds := 0.0, preset := "") -> bool:
	if replaying:
		return false
	var valid := _manual(fields, seconds, preset)
	if valid:
		_record(["change", fields.duplicate(), seconds, preset])
		publish()
	return valid


func inspect(key: String, value: float) -> void:
	if replaying or not is_finite(value):
		return
	match key:
		"wetness", "cover":
			value = clampf(value, 0.0, 1.0)
			surfaces.inspect(key, value)
		"held", "reduced_flash":
			state.set(key, value > 0.5)
		_:
			return
	_record(["inspect", key, value])
	publish()


func strike(point: Vector3) -> void:
	if replaying or not point.is_finite():
		return
	_record(["strike", point, _camera.global_position])
	state.strike(point, _camera.global_position)
	publish()


func tick_day(delta: float) -> void:
	if not day_paused:
		_live_minutes = fposmod(_live_minutes + delta * day_speed, 1440.0)


func _physics_process(delta: float) -> void:
	tick_day(delta)
	var exposure := {}
	if replaying:
		if _cursor >= _frames.size():
			stop()
			return
		var frame: Array = _frames[_cursor]
		delta = frame[0]
		# Sample the recorded clock so scrubbing never changes live playback speed.
		_take_minutes = frame[4]
		_camera.global_transform = frame[1]
		_camera.fov = frame[2]
		exposure = frame[3]
		while _edit < _edits.size() and _edits[_edit][0] == _cursor:
			var edit: Array = _edits[_edit][1]
			match edit[0]:
				"change":
					_manual(edit[1], edit[2], edit[3])
				"mode":
					_mode(edit[1])
				"inspect":
					if edit[1] in ["held", "reduced_flash"]:
						state.set(edit[1], edit[2] > 0.5)
					else:
						surfaces.inspect(edit[1], edit[2])
				"strike":
					state.strike(edit[1], edit[2])
			_edit += 1
		_cursor += 1
		if _reduce_playback:
			state.reduced_flash = true
	elif recording:
		exposure = surfaces.sample_exposure()
		_frames.append([delta, _camera.global_transform, _camera.fov, exposure, _live_minutes])
		if _frames.size() >= MAX_STEPS:
			recording = false
	advance(delta, exposure)
	publish()
	if not state.held and not _beds.is_empty():
		var outside := 1.0 if surfaces.exposure.exposed(_camera.global_position) else 0.32
		_mix_rain(state.air.rain, outside < 1.0, delta)
		Sounds.fade_loop(_beds.snow, outside * state.air.snow, delta / 0.85)
		Sounds.fade_loop(_beds.wind, breeze_strength(), delta / 1.2)


func _mix_rain(amount: float, sheltered: bool, delta: float) -> void:
	var cutoff := 1650.0 if sheltered else lerpf(5100.0, 9200.0, amount)
	_rain_filter.cutoff_hz = lerpf(_rain_filter.cutoff_hz, cutoff, 1.0 - exp(-delta * 6.0))
	# Keep fine drizzle audible and leave headroom for nearby wind and thunder.
	var level := pow(amount, 0.78) * (0.40 if sheltered else 0.83)
	Sounds.fade_loop(_beds.rain, level, delta / 0.85)


func breeze_strength() -> float:
	var outside := 1.0 if surfaces.exposure.exposed(_camera.global_position) else 0.32
	return outside * smoothstep(1.5, 9.0, state.quick_wind.length())


func advance(delta: float, exposure := {}) -> void:
	if delta <= 0.0:
		return
	if state.held:
		surfaces.refresh_exposure(exposure)
		return
	schedule.step(state)
	state.step(delta, _camera.global_position)
	surfaces.advance(delta, exposure)
	precipitation.advance(state)


func _record(command: Array) -> void:
	if recording:
		_edits.append([_frames.size(), command])


func begin_recording() -> void:
	stop()
	_start = state.snapshot()
	_start.minutes = _live_minutes
	_start.schedule = schedule.snapshot()
	_start.surfaces = surfaces.snapshot()
	_start.precipitation = precipitation.snapshot()
	_frames.clear()
	_edits.clear()
	recording = true


func has_take() -> bool:
	return not _frames.is_empty()


func replay() -> void:
	stop()
	if not has_take():
		return
	_reduce_playback = state.reduced_flash
	atmosphere.reset_playback()
	state.restore(_start)
	schedule.restore(_start.schedule)
	_take_minutes = _start.minutes
	if _reduce_playback:
		state.reduced_flash = true
	surfaces.restore(_start.surfaces)
	precipitation.restore(_start.precipitation)
	_return_pose = _camera.global_transform
	_return_fov = _camera.fov
	_camera_active = _camera.is_physics_processing()
	# FollowCamera gates orbit on physics processing. F3 owns mouse input
	# and may close while this take is playing.
	_camera.set_physics_process(false)
	_cursor = 0
	_edit = 0
	replaying = true
	publish()


func stop() -> void:
	recording = false
	if replaying and is_instance_valid(_camera) and _camera.is_inside_tree():
		_camera.global_transform = _return_pose
		_camera.fov = _return_fov
		_camera.set_physics_process(_camera_active)
	if replaying:
		replaying = false
		if is_inside_tree() and not is_queued_for_deletion() and is_instance_valid(_rig) and _rig.is_inside_tree():
			_rig.sample(state, hour())


func _exit_tree() -> void:
	if _rain_filter:
		var index := AudioServer.get_bus_index(_rain_bus)
		if index > 0:
			AudioServer.remove_bus(index)
	stop()
	surfaces.close()
	wind.close()
	state.pending.clear()
