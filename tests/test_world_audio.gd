extends "res://tests/test_phase_three.gd"

const Sounds := preload("res://data/GameAudio.tres")


func _check_shore_events() -> void:
	const Shore := preload("res://scripts/audio/shore_audio.gd")
	var post := Shore.Source.new()
	var beach := Shore.Source.new()
	var impacts := []
	var washes := []
	var depths := [0.00, 0.002, 0.0, 0.025, 0.080, 0.078, 0.050, 0.015, 0.0, 0.035]
	for i in depths.size():
		var t := i * 0.1
		if post.event(t, depths[i], true) > 0:
			impacts.append(i)
		if beach.event(t, depths[i], false) > 0:
			washes.append(i)
		_check("duplicate_water_sample", beach.event(t, 0.0, false) == 0.0)
	_check("one_slap_per_surge", impacts == [3, 9])
	_check("backwash_only_on_drain", washes == [6])
	beach.move(Vector2.ONE)
	_check("relocated_sample", beach.event(1.0, 0.0, false) == 0.0)
	_check("stale_sample", post.event(2.0, 0.1, true) == 0.0)
	for id in ["sand_wash", "pile_slap"]:
		var stream := Sounds.sample(id) as AudioStreamWAV
		_check(id, stream and not stream.stereo and stream.loop_mode == AudioStreamWAV.LOOP_DISABLED
				and Sounds.bus_for(id) == &"Ambience")


func _check_motion_layers(audio: Node, at: Vector3) -> void:
	var exits := []
	var track := func(node: Node):
		if node.get_meta(&"cue", "") == "water_exit":
			exits.append(node)
	audio.child_entered_tree.connect(track)
	audio._water_transition(at, Vector3.ZERO, 0.0, true, 0.04)
	audio._water_transition(at, Vector3.UP * 3, 0.0, false, 0.02)
	audio._water_transition(at, Vector3.ZERO, 0.0, true, 0.20)
	audio._water_transition(at, Vector3.UP * 0.1, 0.0, false, 0.02)
	_check("silent_bobbing", exits.is_empty())
	audio._water_transition(at, Vector3.ZERO, 0.0, true, 0.20)
	for i in 4:
		audio._water_transition(at, Vector3.UP * 3, 0.0, false, 0.02)
	_check("exit_once", exits.size() == 1 and exits[0].stream == Sounds.water_exit)
	audio.child_entered_tree.disconnect(track)
	for material in preload("res://scripts/audio/primitive_jump_audio.gd").BANKS:
		audio._ground_motion({material = material}, at, 0.85, 0.10)
		_check("moving_" + material, audio._ground.playing and audio._ground.stream.has_loop()
				and audio._ground.stream == Sounds.sample("move_" + material))
	audio._ground_motion({material = &"sand"}, at, 0.85, 0.02)
	_check("crossfade", audio._trail.playing and audio._ground.playing)
	audio._ground_motion({}, at, 0.0, 0.2)
	_check("no_contact", not audio._trail.playing and not audio._ground.playing)


func _run() -> void:
	_check_shore_events()
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	await _ticks(45)
	var island := entry.get_node("Islet")
	var weather: Node = island.weather
	var rain: AudioStreamPlayer = weather._beds.rain
	weather._mix_rain(1.0, false, 1.0)
	var outside := rain.volume_linear
	_check("open_rain", rain.playing and weather._rain_filter.cutoff_hz > 8500.0
			and AudioServer.get_bus_send(AudioServer.get_bus_index(rain.bus)) == &"Ambience")
	weather._mix_rain(1.0, true, 1.0)
	_check("sheltered_rain", rain.playing and rain.volume_linear < outside
			and weather._rain_filter.cutoff_hz < 2000.0)
	weather._mix_rain(0.0, false, 1.0)
	_check("rain_stopped", not rain.playing)
	var course: Node3D = island.course
	var state: Node3D = course.player_state
	# The current checkpoint is in the laboratory. Exercise the original den floor.
	state.checkpoint = course.origin + course._vector(course._den.spawn)
	state.spawn("primitive", state.checkpoint)
	await _ticks(60)
	var bag: Node3D = course.resources
	var audio := course.get_node("CourseAudio")
	var motion := audio.get_node("Motion") as AudioStreamPlayer3D
	var splash := audio.get_node("Splash") as AudioStreamPlayer3D
	var surf := audio.get_node("Surf") as AudioStreamPlayer
	var trees := audio.get_node("Canopy") as AudioStreamPlayer
	for id in ["surf", "canopy"]:
		var bounds := Sounds.distances(id)
		_check(id + "_fade", Sounds.attenuation(id, bounds.x) == 1.0
				and is_equal_approx(Sounds.attenuation(id, (bounds.x + bounds.y) * 0.5), 0.5)
				and Sounds.attenuation(id, bounds.y) == 0.0)
	var fire: Node3D = course.colony.campfire
	var crackle := fire.get_node("Crackle") as AudioStreamPlayer3D
	for stream: AudioStream in [Sounds.roll, Sounds.crawl, Sounds.surf, Sounds.campfire]:
		_check("loop_" + stream.resource_path.get_file().get_basename(), stream.has_loop())
	_check("quiet_den", not motion.playing and not surf.playing and not crackle.playing)
	var record: AudioEffectRecord
	if "--record" in OS.get_cmdline_user_args():
		record = AudioEffectRecord.new()
		AudioServer.add_bus_effect(0, record)
		record.set_recording_active(true)

	var forward_action := &"move_forward" if root.get_camera_3d().global_basis.z.z > 0.0 else &"move_back"
	Input.action_press(forward_action)
	# A stride can leave the floor briefly even while the body loop fades.
	var textured := 0
	for tick in 58:
		await _ticks(1)
		if state.body.body_is_grounded() and audio._ground.playing and audio._ground.volume_linear > 0.01:
			textured += 1
	_check("crawl", motion.playing and motion.stream == Sounds.crawl and motion.volume_linear > 0.01)
	_check("crawl_texture", textured >= 30)
	Input.action_release(forward_action)
	await _ticks(40)
	_check("stop", not motion.playing)
	state.spawn("stone", state.checkpoint)
	await _ticks(22)
	Input.action_press(forward_action)
	await _ticks(70)
	_check("roll", motion.playing and motion.stream == Sounds.roll and motion.volume_linear > 0.01)
	_check("roll_texture", audio._ground.playing)
	Input.action_release(forward_action)
	state.spawn("primitive", state.checkpoint)
	await _ticks(30)
	_check("new_body", not motion.playing and not splash.playing)
	_check("quiet_surface", not audio._ground.playing and not audio._trail.playing)

	var gel: Node3D = bag.add_item("gel", state.body.body_center() + Vector3.FORWARD * 0.55)
	await _press(&"cargo_collect")
	_check("swallow", gel in bag.carried and audio.get_node("Swallow").playing)
	await _ticks(32)
	await _press(&"cargo_eat")
	_check("digest", state.gel_time_left > 0 and audio.get_node("Digest").playing)
	await _ticks(44)
	_check("rejected_meal", not bag.eat_resource() and not audio.get_node("Digest").playing)
	_check("rejected_pickup", not bag.collect_item(null) and not audio.get_node("Swallow").playing)

	var lake: Vector2 = island.ORIGIN
	state.spawn("primitive", Vector3(lake.x, 2.0, lake.y))
	await _ticks(44)
	_check("entry", splash.playing and not motion.playing and not surf.playing)
	await _ticks(78)
	_check("floating", not splash.playing and not surf.playing)
	state.spawn("primitive", state.body.body_center())
	await _ticks(18)
	_check("wet_spawn", not splash.playing)

	var beach: Vector2 = island.scale_point(lake + Vector2.RIGHT * island.RADII.x)
	state.spawn("primitive", Vector3(beach.x, island.height_at(beach.x, beach.y) + 0.53, beach.y))
	await _ticks(102)
	_check("shore", surf.playing and surf.volume_linear > 0.1)
	state.spawn("primitive", fire.safe_edge + Vector3.UP * 0.48)
	await _ticks(65)
	_check("inland", not surf.playing)
	await _press(&"campfire_toggle")
	await _ticks(75)
	_check("burning", fire.lit and crackle.playing and crackle.max_distance == Sounds.campfire_range)
	await _press(&"campfire_toggle")
	await _ticks(24)
	_check("extinguished", not fire.lit and not crackle.playing)
	island.weather.change({"wind_speed": 8.5, "gust": 0.0})
	# Stand near a generated crown, inland but within reach of the extended surf mix.
	var landscape := island.get_node("SurvivalLandscape")
	var grove_anchor := Vector2(-18.4, 14.7)
	var grove := Vector2.INF
	for palm in landscape._palms:
		var crown: Vector3 = palm.zones.back().end
		var sample := grove_anchor.lerp(Vector2(crown.x, crown.z), 0.5)
		var distance: float = island.coast_distance(sample)
		if distance > Sounds.distances("surf").y and distance < 18.0 \
				and sample.distance_squared_to(grove_anchor) < grove.distance_squared_to(grove_anchor):
			grove = sample
	_check("grove_location", grove.is_finite() and landscape.canopy_distance(grove) <= Sounds.distances("canopy").x)
	if not grove.is_finite():
		quit(1)
		return
	state.spawn("primitive", Vector3(grove.x, island.height_at(grove.x, grove.y) + 0.54, grove.y))
	await _ticks(95)
	_check("grove", trees.playing and trees.volume_linear > 0.1 and not surf.playing)
	Sounds.tune_distance("surf", 3.0, 25.0)
	await _ticks(60)
	_check("longer_reach", surf.playing and surf.volume_linear > 0.05)
	Sounds.reset_cue("surf")
	# Use the generated shoreline so changes to island scale do not put this probe inland.
	var open_beach: Vector2 = beach
	for point: Vector2 in island._coastline:
		if landscape.canopy_distance(point) > landscape.canopy_distance(open_beach):
			open_beach = point
	_check("open_beach_location", island.coast_distance(open_beach) <= Sounds.distances("surf").x
			and landscape.canopy_distance(open_beach) >= Sounds.distances("canopy").y)
	state.spawn("primitive", Vector3(open_beach.x, island.height_at(open_beach.x, open_beach.y) + 0.55, open_beach.y))
	await _ticks(95)
	_check("open_beach", not trees.playing and surf.volume_linear > 0.25)
	var field = island.pcg_plan.valley.field
	var shore := Vector3(-88.30, 1.19, 73.01)
	var detail = audio._shore_audio
	for anchor in [Vector2(-68, 26), Vector2(11, 3)]:
		var edge := Vector2.INF
		for point: Vector2 in island._coastline:
			if point.distance_squared_to(anchor) < edge.distance_squared_to(anchor):
				edge = point
		detail._locate(island.valley_region, edge, field.water_level, island)
		var probe: Vector2 = detail.sand.point
		_check("island_wash_%s" % anchor, probe.is_finite()
				and absf(island.height_at(probe.x, probe.y) - field.water_level + 0.055) < 0.03)
		_check("island_surf_%s" % anchor, audio._surf_strength(Vector3(edge.x, 1, edge.y), 0.0) > 0.9)
	detail._locate(island.valley_region, Vector2(shore.x, shore.z), field.water_level)
	_check("wet_sand_probe", detail.sand.point.is_finite()
			and absf(field.height(detail.sand.point) - field.water_level + 0.055) < 0.03)
	_check("generated_piles", not island.valley_region.water_piles.is_empty())
	var lake_point: Vector2 = field.lakes[1]
	_check("mainland_beach", audio._surf_strength(shore, INF) > 0.5)
	_check("mainland_lake", audio._surf_strength(Vector3(lake_point.x, 1, lake_point.y), INF) == 0)
	var offshore := Vector3(-88, 1.8, 25)
	_check("sea_bridge", is_equal_approx(audio._surf_strength(offshore, INF), 0.38))
	_check("high_over_sea", audio._surf_strength(offshore + Vector3.UP * 12, INF) == 0)
	state.spawn("primitive", shore)
	island.weather.change({"rain": 0.8, "wind_speed": 8.5, "gust": 0.0})
	await _ticks(80)
	_check("mainland_surf_playback", surf.playing and surf.bus == &"Ambience")
	for id in ["rain", "wind"]:
		var voice: AudioStreamPlayer = island.weather._beds[id]
		var bus := voice.bus
		if id == "rain":
			_check("mainland_rain_filter", bus == weather._rain_bus)
			bus = AudioServer.get_bus_send(AudioServer.get_bus_index(bus))
		_check("mainland_" + id, voice.playing and bus == surf.bus and voice.volume_linear > 0)
	island.weather.change({"rain": 0.0})
	if record:
		record.set_recording_active(false)
		var wav := record.get_recording()
		AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
		if _passed:
			_check("record", wav.save_to_wav("res://output/slime-world.wav") == OK)
	_check_motion_layers(audio, state.body.body_center())
	state.spawn("primitive", state.checkpoint + Vector3.UP * 14.0)
	await _ticks(46)
	_check("fast_air", audio._air.playing and not audio._ground.playing)
	state.spawn("stone", state.checkpoint)
	_check("no_air_leak", not audio._air.playing)
	quit(0 if _passed else 1)
