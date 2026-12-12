extends SceneTree

var _frames := 0
var _room: Node
var _slime: SoftBody3D
var _squish: AudioStreamPlayer3D
var _jump: AudioStreamPlayer3D
var _squish_played := false
var _jump_played := false
var _jump_played_before_release := false

func _initialize() -> void:
	_room = preload("res://scripts/gen/preset.gd").build("test_room")
	root.add_child(_room)
	_slime = _room.get_node("Slime")
	_squish = _room.get_node("Slime/SquishSound")
	_jump = _room.get_node("Slime/JumpSound")
	_slime.position = Vector3(0, 2.0, 0)
	print("=== TEST: audio hookup ===")
	print("squish_stream=%s jump_stream=%s" % [_squish.stream, _jump.stream])

func _physics_process(_delta: float) -> bool:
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
		quit(0 if streams_loaded and _squish_played and jump_on_release else 1)
	return false
