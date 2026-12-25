extends SceneTree

const Player := preload("res://scripts/slime_forms/player.gd")
const Sounds := preload("res://data/GameAudio.tres")

var _frames := 0
var _room: Node
var _slime: SoftBody3D
var _squish: AudioStreamPlayer3D
var _jump: AudioStreamPlayer3D
var _squish_played := false
var _jump_played := false
var _jump_played_before_release := false

func _initialize() -> void:
	if OS.get_environment("SLIME_AUTOMATION") == "1":
		var driver := AudioServer.get_driver_name()
		print("automation_audio_driver=", driver)
		if driver != "Dummy":
			push_error("Automated audio checks must run without speaker output")
			quit(1)
			return
	_room = preload("res://scripts/gen/preset.gd").build("test_room")
	if _room.has_node("Slime/Interaction") or Sounds.GROUPS.Body[1].has("poke"):
		push_error("The sandbox body must not have a mouse interaction or its sound")
		quit(1)
		return
	_room.get_node("Slime").free()
	# The first tap must expire before support returns. A 2 m fall lands
	# inside the 0.8 s buffer and correctly launches a second jump.
	_slime = preload("res://tests/jump_body.gd").spawn(_room, Vector3(0, 7, 0))
	root.add_child(_room)
	_squish = _slime.get_node("SquishSound")
	_jump = _slime.get_node("JumpSound")
	print("=== TEST: audio hookup ===")
	print("squish_stream=%s jump_stream=%s" % [_squish.stream, _jump.stream])

func _physics_process(_delta: float) -> bool:
	if _frames >= 260:
		return false
	_frames += 1
	if _squish.playing:
		_squish_played = true
	if _frames == 5:
		Input.action_press("jump")
	if _frames == 10:
		Input.action_release("jump")
	if _frames == 150:
		Input.action_press("jump")
	if _frames < 180 and _jump.playing:
		_jump_played_before_release = true
	if _frames == 180:
		Input.action_release("jump")
	if _frames > 180 and _jump.playing:
		_jump_played = true
	if _frames == 260:
		var streams_loaded := _squish.stream != null and _jump.stream != null
		var jump_on_release := _jump_played and not _jump_played_before_release
		print("squish_played_on_landing=%s jump_played_on_jump=%s" % [
			_squish_played, _jump_played
		])
		print("PASS_streams_loaded=%s" % str(streams_loaded))
		print("PASS_squish=%s" % str(_squish_played))
		print("PASS_jump_on_release=%s" % str(jump_on_release))
		if not (streams_loaded and _squish_played and jump_on_release):
			quit(1)
		else:
			_check_forms.call_deferred()
	return false


func _check_forms() -> void:
	_slime.get_parent().free()
	var player := Player.new()
	var ids := ["primitive", "water", "fire", "stone", "rock", "ice"]
	if not player.setup(ids, {}, {}):
		player.free()
		quit(1)
		return
	_room.add_child(player)
	var passed := true
	for id: String in ids:
		var soft := id in ["primitive", "water", "fire"]
		var drop := id in ["rock", "ice"]
		# Use an offset from world zero so a stationary soft-body emitter fails.
		var height := float(player.profiles[id].body.radius_m) + 0.12
		player.spawn(id, Vector3(-4, 2.0 if drop else height, 0))
		_room.get_node("Camera3D").follow_form(player.body, player.profiles[id].camera)
		var source := player.body.get_node("Slime") if soft else player.body
		if soft and source.has_node("Interaction"):
			push_error("Unexpected mouse interaction on " + id)
			quit(1)
			return
		var land := source.get_node("SquishSound" if soft else "LandSound") as AudioStreamPlayer3D
		var jump := source.get_node_or_null("JumpSound") as AudioStreamPlayer3D
		var ok := _pool_matches(land, "squish" if id == "primitive" else id + "_land")
		if drop:
			ok = ok and jump == null
		else:
			ok = ok and _pool_matches(jump, "jump" if id == "primitive" else id + "_jump")
		var jumped := false
		var landed := false
		for tick in (55 if drop else 110):
			if tick == 16:
				Input.action_press("jump")
			if tick == 48:
				Input.action_release("jump")
			await physics_frame
			if jump and jump.playing and not jumped:
				ok = ok and player.body.has_node("SurfaceLift")
				ok = ok and tick >= (48 if soft else 16)
				ok = ok and jump.global_position.distance_to(player.body.body_center()) < 0.2
				jumped = true
			if land.playing and not landed:
				ok = ok and player.body.has_node("SurfaceLand")
				ok = ok and (drop or jumped)
				ok = ok and land.global_position.distance_to(player.body.body_center()) < 0.2
				landed = true
		ok = ok and landed and jumped == (not drop)
		print("PASS_audio_", id, "=", ok)
		passed = passed and ok
	quit(0 if passed else 1)


func _pool_matches(voice: AudioStreamPlayer3D, cue: String) -> bool:
	if voice == null or not voice.stream is AudioStreamRandomizer:
		return false
	var pool := voice.stream as AudioStreamRandomizer
	if pool != Sounds.get(cue) or pool.streams_count != 3:
		return false
	if pool.playback_mode != AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS:
		return false
	var takes: Array[AudioStreamWAV] = []
	for i in pool.streams_count:
		var sample := pool.get_stream(i) as AudioStreamWAV
		if sample == null or sample in takes:
			return false
		takes.append(sample)
		if sample.stereo or sample.loop_mode != AudioStreamWAV.LOOP_DISABLED or sample.get_length() <= 0:
			return false
	return true
