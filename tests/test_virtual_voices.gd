extends SceneTree

const Runtime := preload("res://scripts/activity/runtime.gd")
const Sounds := preload("res://data/GameAudio.tres")
var _ok := true


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, passed: bool) -> void:
	print("PASS_", label, "=", passed)
	_ok = _ok and passed


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	var runtime := Runtime.new()
	runtime.attach(world)
	var budget := runtime.voices
	var listener := Vector3.ZERO
	Sounds.hearth(world, Vector3.RIGHT)
	Sounds.hearth(world, Vector3.LEFT * 2.0)
	var a := world.get_child(1) as AudioStreamPlayer3D
	var b := world.get_child(2) as AudioStreamPlayer3D
	_check("staged", runtime.request({"ambient_voices": 1}) and budget.limit == 16)
	await physics_frame
	await process_frame
	budget.advance(listener, 0.0)
	_check("back_facing", a.playing and not b.playing and budget.metrics().physical == 1)
	# An offscreen warning is not a background sound, even at capacity.
	Sounds.play_at(world, "bow_draw", Vector3.BACK * 2.0)
	var alert := world.get_child(3) as AudioStreamPlayer3D
	_check("warning", alert.playing and alert.bus == &"Combat" and budget.metrics().virtual == 1)
	var length := b.stream.get_length()
	budget.advance(listener, length * 2.0 + 0.125)
	Sounds.tune("campfire", Sounds.db("campfire"), -12.0)
	budget.advance(Vector3.LEFT * 2.0, 0.25)
	var expected := 0.125 + 0.25 * b.pitch_scale
	_check("cursor", not a.playing and b.playing and absf(b.get_playback_position() - expected) < 0.003)
	Sounds.reset_cue("campfire")
	await physics_frame
	await physics_frame
	var current := b.get_playback_position()
	budget.advance(Vector3.UP * 40.0, 0.0)
	_check("outside", not a.playing and not b.playing and budget.metrics().virtual == 2)
	budget.advance(Vector3.LEFT * 2.0, 0.25)
	_check("return", b.playing and absf(b.get_playback_position() - fposmod(current + 0.25, length)) < 0.03)

	Sounds.play_at(world, "sprout", Vector3.RIGHT * 80.0)
	var shot := world.get_child(-1) as AudioStreamPlayer3D
	var ends := []
	shot.finished.connect(func(): ends.append(1))
	budget.advance(listener, 0.0)
	_check("silent_start", not shot.playing)
	budget.advance(shot.global_position, 0.04)
	_check("late_start", shot.playing and absf(shot.get_playback_position() - 0.04) < 0.003)
	budget.advance(listener, 0.0)
	budget.advance(listener, shot.stream.get_length() + 0.5)
	budget.advance(shot.global_position, 0.25)
	_check("no_replay", ends.size() == 1 and shot.is_queued_for_deletion() and not shot.playing
			and budget.completed == 1)
	var temp := AudioStreamPlayer3D.new()
	world.add_child(temp)
	var sample := AudioStreamWAV.new()
	sample.mix_rate = 8000
	sample.format = AudioStreamWAV.FORMAT_8_BITS
	var bytes := PackedByteArray()
	bytes.resize(8000)
	sample.data = bytes
	sample.loop_mode = AudioStreamWAV.LOOP_FORWARD
	sample.loop_begin = 800
	sample.loop_end = 4000
	temp.stream = sample
	temp.max_distance = 2.0
	_check("wav", budget.register(temp))
	budget.advance(Vector3.UP * 20.0, 1.0)
	budget.advance(listener, 0.0)
	_check("loop_region", absf(temp.get_playback_position() - 0.20) < 0.003)
	temp.free()
	_check("retired", budget.metrics().physical == 0)
	budget.advance(listener, 0.0)
	_check("reassign", a.playing and not b.playing)
	var crackle := Sounds.voice(world, "Crackle", "campfire")
	crackle.position = Vector3(30, 0, 0)
	crackle.max_distance = Sounds.campfire_range
	for cycle in 2:
		Sounds.fade_loop(crackle, 1.0, 1.0, true)
		budget.advance(listener, 0.1)
		_check("hidden_lit_%d" % cycle, not crackle.playing and crackle.volume_linear > 0.0)
		Sounds.fade_loop(crackle, 0.0, 1.0, true)
		budget.advance(crackle.global_position, 0.1)
		_check("hidden_snuff_%d" % cycle, not crackle.playing and budget.metrics().virtual == 2)
	world.queue_free()
	await process_frame
	await process_frame
	_check("teardown", budget.metrics().physical == 0 and budget.metrics().virtual == 0)
	if "--profile" in OS.get_cmdline_user_args():
		await _profile()
	print("PASS_virtual_voices=", _ok)
	quit(0 if _ok else 1)


func _profile() -> void:
	var measured := not Engine.get_write_movie_path().is_empty() and ClassDB.class_has_method(
			&"AudioServer", &"_slime_mix_usec")
	_check("isolated_movie_mixer", measured)
	if not measured:
		return
	var world := Node3D.new()
	root.add_child(world)
	var listener := Camera3D.new()
	world.add_child(listener)
	var runtime := Runtime.new()
	runtime.attach(world)
	var budget := runtime.voices
	for i in 64:
		var angle := i * 2.4
		Sounds.hearth(world, Vector3(cos(angle), 0.0, sin(angle)) * (2.0 + i * 0.13))
	for count in [64, 16, 16, 64]:
		budget.configure(count)
		var samples := PackedInt64Array()
		var updates := PackedInt64Array()
		for frame in 300:
			await process_frame
			listener.position.x = 0.4 * sin(TAU * frame / 120.0)
			var start := Time.get_ticks_usec()
			budget.advance(listener.position, 1.0 / 60.0)
			var update := Time.get_ticks_usec() - start
			if frame >= 60:
				samples.append(ClassDB.class_call_static(&"AudioServer", &"_slime_mix_usec"))
				updates.append(update)
		var playing := 0
		for node in world.get_children():
			if node is AudioStreamPlayer3D and node.playing and node.get_playback_position() > 0.0:
				playing += 1
		_check("physical_%d" % count, playing == count and budget.metrics().physical == count and not samples.has(0))
		samples.sort()
		updates.sort()
		print("MIX count=", playing, " frames=", samples.size(), " us=", float(_sum(samples)) / samples.size(),
				" p95=", samples[227], " select_us=", float(_sum(updates)) / updates.size(),
				" select_p95=", updates[227], " ", budget.metrics())
	world.queue_free()
	await process_frame
	await process_frame


func _sum(samples: PackedInt64Array) -> int:
	var total := 0
	for t in samples:
		total += t
	return total
