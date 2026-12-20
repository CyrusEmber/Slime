extends "res://tests/test_phase_three.gd"

const Music := preload("res://scripts/audio/adaptive_music.gd")


func _run() -> void:
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	await _ticks(12)
	var island := entry.get_node("Islet")
	var course: Node = island.course
	var audio := course.get_node("CourseAudio")
	var music := audio.get_node("Music") as Music
	var bag: Node = course.resources
	var player: Node = course.player_state
	var home: Vector3 = player.checkpoint
	_check("music_birth", music.playing and music.stream == Music.BIRTH and not music.stream.has_loop())
	_check("music_layers", music.ensemble.stream_count == 11 and not "shore" in music.score.tracks)
	for i in music.ensemble.stream_count:
		var track := music.ensemble.get_sync_stream(i)
		_check("music_" + str(i), absf(track.get_length() - 116.0) < 0.01 and not track.has_loop())

	# Use the real audio clock, with compressed motion samples for long holds.
	AudioServer.add_bus()
	var bus := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bus, "MusicCheck")
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 0.8
	AudioServer.add_bus_effect(bus, capture)
	music.bus = "MusicCheck"
	music.seek(4.62)
	await create_timer(0.45).timeout
	_check("birth_signal", _peak(capture) > 0.0005)
	music.seek(12.0)
	await create_timer(0.12).timeout
	audio.set_physics_process(false)
	Input.action_press("move_forward")
	for i in 45:
		music.observe(0.1, home + Vector3.RIGHT * sin(i), 1.5, 16, 18, 0, 0, island, false, false)
	_check("no_pacing_reward", music.cue == Music.Cue.BIRTH)
	for i in 70:
		music.observe(0.1, home + Vector3.RIGHT * i * 0.2, 2.0, 16, 18, 0, 0, island, false, false)
	Input.action_release("move_forward")
	_check("departure", music.cue == Music.Cue.WANDER and music.stream == music.ensemble)
	music.seek(26.0)
	await create_timer(0.18).timeout
	capture.clear_buffer()
	await create_timer(0.15).timeout
	_check("wander_signal", _peak(capture) > 0.0005)
	var before := music.get_playback_position()
	await _key(KEY_F4)
	var coast := home + Vector3.RIGHT * 16
	for i in 26:
		music.observe(0.1, coast, 3.5, 2, 20, 0, 0, island, false, false)
	_check("night_sea", music.stars and music._levels.arp > 0.5 and music._levels.clean > 0.5
			and music._levels.sub == 0.0 and music._levels.bass > 0.9 and music._levels.kit > 0.4)
	_check("continue", music.get_playback_position() >= before)
	for i in 50:
		music.observe(0.1, coast, 0, 2, 20, 0, 0, island, false, false)
	_check("rest", music._levels.kit == 0.0 and music._levels.bass < 0.2)
	var camera: Camera3D = island.camera
	var saved := camera.global_transform
	var east: Vector2 = island.scale_point(island.ORIGIN + Vector2.RIGHT * island.RADII.x)
	var beach := Vector3(east.x, bag.water.level + 0.5, east.y)
	camera.global_position = beach + Vector3(-3, 3, 0)
	camera.look_at(beach + Vector3.RIGHT * 12)
	music.observe(0.3, beach, 0.0, 1, 20, 0, bag.water.level, island, false, false)
	_check("looking_out", music._visible)
	music._view = 5.2
	music._phrase(0.1, 26.0)
	_check("scheduled", music._jump_at > 26)
	camera.look_at(beach + Vector3.LEFT * 12)
	music.observe(0.3, beach, 0.0, 1, 20, 0, bag.water.level, island, false, false)
	_check("cancelled", music._jump_at < 0 and not music.discovered)
	camera.look_at(beach + Vector3.RIGHT * 12)
	music.observe(0.3, beach, 0.0, 1, 20, 0, bag.water.level, island, false, false)
	camera.global_transform = saved
	music._view = 5.2
	music._phrase(0.1, 27.0)
	music._phrase(0.1, music._jump_at + 0.01)
	await create_timer(0.1).timeout
	_check("ocean_phrase", music.discovered and music.get_playback_position() > 65.0)
	for i in 85:
		music.observe(0.1, home, 0, 16, 2, 1, 0, island, false, false)
	_check("home_coda", music._jump_at > 65.0 and music._jump_at < 88.0)
	music.observe(0.3, home, 1, 16, 2, 1, 0, island, false, false)
	_check("cancel_home", music._jump_at < 0)
	_check("rain_and_trees", music._target.steel > 0.9 and music._target.banjo < 0.5)
	await _key(KEY_F4)
	music.observe(0.3, Vector3(home.x, -1, home.z), 1, 16, 20, 0, 0, island, true, false)
	_check("dive", not music.stars and music._target.arp > 0.9 and music._target.bass == 0.0)
	audio.set_physics_process(true)
	player.spawn("stone", home)
	await _ticks(5)
	_check("same_song", music.playing and music.get_playback_position() > 65.0)
	bag.take_damage(0.01)
	await _ticks(16)
	_check("hurt_duck", music._danger > 0 and music.volume_linear < 0.12)
	bag.respawn(true)
	await _ticks(3)
	_check("death", not music.playing and music.cooldown > 0)
	await _key(KEY_F2)
	_check("preview", music.playing and music.cue == Music.Cue.WANDER)
	music.seek(115.85)
	await create_timer(0.55).timeout
	_check("cooldown", not music.playing and music.cooldown > 890.0)
	music.bus = "Master"
	AudioServer.remove_bus(bus)
	quit(0 if _passed else 1)


func _peak(capture: AudioEffectCapture) -> float:
	var peak := 0.0
	for sample in capture.get_buffer(capture.get_frames_available()):
		peak = maxf(peak, sample.length())
	return peak
