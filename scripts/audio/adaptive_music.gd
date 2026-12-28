extends AudioStreamPlayer
## One non-looping score per F5 session. The island owns all wind and surf.
enum Cue { BIRTH, LEAVING, WANDER, QUIET, REVEAL, THEME }

const BIRTH := preload("res://assets/music/birth.ogg")
const THEME := preload("res://assets/music/slime_theme.ogg")
const THEME_BEAT := 60.0 / 112.0
const COOLDOWN := 900.0
const GAIN := 0.54

var cue := Cue.BIRTH
var awaiting_exit := false
var score: Dictionary
var ensemble := AudioStreamSynchronized.new()
var stars := false
var discovered := false
var cooldown := 0.0
var _origin: Vector2
var _point: Vector2
var _moving := 0.0
var _still := 0.0
var _view := 0.0
var _danger := 0.0
var _coast := false
var _forest := false
var _deep := false
var _running := false
var _sample := 0.0
var _visible := false
var _target := {}
var _levels := {}
var _jump_at := -1.0
var _fade := 1.0


func begin(spawn: Vector3) -> void:
	bus = &"Music"
	score = JSON.parse_string(FileAccess.get_file_as_string("res://assets/music/wanderer.json"))
	ensemble.stream_count = score.tracks.size()
	for i in ensemble.stream_count:
		var id: String = score.tracks[i]
		var part := load("res://assets/music/%s.ogg" % id) as AudioStream
		ensemble.set_sync_stream(i, part)
		_levels[id] = 0.0
	finished.connect(_finish)
	relocate(spawn)
	_arrange(0.0)
	_birth()


func _birth() -> void:
	stop()
	_jump_at = -1.0
	_view = 0.0
	cue = Cue.BIRTH
	_fade = 1.0
	volume_linear = GAIN
	stream = BIRTH
	play()


func relocate(at: Vector3) -> void:
	_point = Vector2(at.x, at.z)
	_origin = _point
	_moving = 0.0
	_still = 0.0
	_visible = false
	_view = 0.0
	_jump_at = -1.0
	_sample = 0.0


func duck() -> void:
	_danger = 2.5


func allows_vista() -> bool:
	return cue in [Cue.REVEAL, Cue.THEME] and _danger <= 0.0


func leave_cave() -> void:
	if not awaiting_exit:
		return
	awaiting_exit = false
	cooldown = 0.0
	if playing:
		cue = Cue.REVEAL
	else:
		_theme()


func _theme() -> void:
	stop()
	cue = Cue.THEME
	stream = THEME
	volume_linear = GAIN
	_fade = 1.0
	_jump_at = -1.0
	play()


func end_life() -> void:
	stop()
	cue = Cue.QUIET
	cooldown = 30.0
	_jump_at = -1.0


func _finish() -> void:
	if cue == Cue.REVEAL:
		_theme()
		return
	if cue == Cue.THEME:
		_wander()
		return
	if cue == Cue.WANDER:
		cooldown = COOLDOWN
		_origin = _point
		_moving = 0.0
	cue = Cue.QUIET


func _wander() -> void:
	stop()
	cue = Cue.WANDER
	_fade = 0.0
	_jump_at = -1.0
	_view = 0.0
	stream = ensemble
	volume_linear = 0.0
	_mix(1.0)
	play()


func _unhandled_key_input(event: InputEvent) -> void:
	if not OS.is_debug_build() or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.is_action_pressed("music_stars"):
		stars = not stars
		_sample = 0.0
	elif event.is_action_pressed("music_reset"):
		cooldown = 0.0
		discovered = false
		if event.shift_pressed:
			_origin = _point
			_moving = 0.0
			_birth()
		else:
			_wander()
	else:
		return
	get_viewport().set_input_as_handled()


# Check the outer coastline in the camera's forward field. Looking back toward
# the island or down into the lake should not earn the ocean phrase.
func _sees_ocean(island: Node3D, level: float) -> bool:
	var camera: Camera3D = island.camera
	var eye := camera.global_position
	if eye.y <= level:
		return false
	var forward := -camera.global_basis.z
	forward.y = 0.0
	var look := eye + forward.normalized() * 20.0
	look.y = level
	if not camera.is_position_in_frustum(look) or island.coast_radius_ratio(look.x, look.z) <= 1.0:
		return false
	for i in range(1, 10):
		var p := eye.lerp(look, i * 0.1)
		if island.height_at(p.x, p.z) > p.y:
			return false
	return true


func observe(delta: float, at: Vector3, speed: float, coast: float, trees: float,
		rain: float, level: float, island: Node3D, wet: bool, burning: bool) -> void:
	_point = Vector2(at.x, at.z)
	_danger = maxf(0.0, _danger - delta)
	if burning:
		duck()
	if cooldown > 0.0:
		cooldown = maxf(0.0, cooldown - delta)
		_origin = _point
		_moving = 0.0
		return
	var walking := speed > 0.28
	_still = 0.0 if walking else _still + delta
	if _still > 1.2 or _danger > 0.0:
		_moving = 0.0
	elif walking and Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.1:
		_moving += delta
	_sample -= delta
	if _sample <= 0.0:
		_sample = 0.2
		_coast = coast < (10.0 if _coast else 7.0) or island.coast_radius_ratio(at.x, at.z) >= 1.0
		_forest = trees < (7.0 if _forest else 4.5)
		_deep = wet and level - at.y > (0.35 if _deep else 0.75)
		_running = speed > (2.2 if _running else 3.0)
		_visible = _coast and not discovered and not _deep and _sees_ocean(island, level)
		_arrange(rain)

	if not awaiting_exit and cue in [Cue.BIRTH, Cue.QUIET] and _moving >= 3.0 and _point.distance_to(_origin) >= 7.0:
		if cue == Cue.QUIET:
			_wander()
		elif get_playback_position() >= 10.0:
			cue = Cue.LEAVING
	if cue == Cue.REVEAL:
		volume_linear = move_toward(volume_linear, 0.0, delta * GAIN / 0.22)
		if volume_linear == 0.0:
			_theme()
		return
	if cue == Cue.LEAVING:
		if _danger > 0.0 or _point.distance_to(_origin) < 4.0:
			cue = Cue.BIRTH
		else:
			_fade = move_toward(_fade, 0.0, delta / 2.0)
			if _fade <= 0.0:
				_wander()
	elif cue == Cue.BIRTH:
		_fade = move_toward(_fade, 1.0, delta)
	elif cue == Cue.WANDER:
		_mix(delta)
		_phrase(delta, get_playback_position())
	var gain := GAIN * _fade * (0.12 if _danger > 0.0 else 1.0)
	volume_linear = move_toward(volume_linear, gain, delta * (5.0 if _danger > 0.0 else 1.0))


func _arrange(rain: float) -> void:
	var night := stars or _deep
	var both := night and _coast
	var resting := _still > 2.5
	var pulse := 0.14 if resting else (1.22 if _running else 1.0)
	_target = {
		"piano": 1.04 if night else (0.96 if _coast else 1.0),
		"cello": 0.85 if night else (1.10 if _coast else 0.98),
		"steel": 0.95 if _forest else (0.0 if night else (0.61 if _coast else 1.0)),
		"banjo": 0.72 if _forest else (0.0 if night or _coast else 1.0),
		"clean": (0.77 if both else 1.0) if _coast else 0.0,
		"arp": (0.70 if both else 1.0) if night else 0.0,
		"pad": (0.84 if both else 1.0) if night else rain * 0.4,
		"sky": 1.0 if _coast and not night else 0.0,
		"bass": 1.22 if _coast else (0.0 if night else 0.78),
		"sub": 1.0 if night and not _coast else 0.0,
		"kit": (0.52 if both else 1.0) if _coast else (0.47 if _running else 0.0),
	}
	if resting:
		_target.kit = 0.0
		_target.steel *= 0.55
		_target.pad = maxf(0.48, _target.pad)
	if _forest:
		_target.clean *= 0.52
		_target.arp *= 0.56
		_target.kit *= 0.65
	_target.kit *= 1.0 - rain * 0.45
	_target.banjo *= 1.0 - rain * 0.4
	for id in ["banjo", "arp", "bass", "sub", "kit"]:
		_target[id] *= pulse


func _mix(delta: float) -> void:
	for i in ensemble.stream_count:
		var id: String = score.tracks[i]
		_levels[id] = move_toward(_levels[id], _target[id], delta / 1.45)
		ensemble.set_sync_stream_volume(i, linear_to_db(maxf(_levels[id], 0.00001)))


func _phrase(delta: float, position: float) -> void:
	var bar := 240.0 / float(score.bpm)
	var lead := float(score.firstBeat)
	var reveal := lead + bar * float(score.sections["展开"])
	var finish := lead + bar * float(score.sections["归静"])
	_view = _view + delta if _visible and _danger <= 0.0 else 0.0
	var ocean := _view >= 5.0 and not discovered
	var home := _still >= 8.0 and _point.distance_to(_origin) < 4.0
	var target := reveal if ocean else finish
	if ocean and position >= reveal:
		discovered = true
	if _danger > 0.0 or not (ocean or home) or position >= target:
		_jump_at = -1.0
	elif _jump_at < 0.0:
		_jump_at = lead + ceilf((position + 0.4 - lead) / (4.0 * bar)) * 4.0 * bar
		# Already playing the phrase that leads into this section.
		if _jump_at >= target:
			_jump_at = -1.0
	if _jump_at >= 0.0 and position >= _jump_at:
		volume_linear = 0.0
		seek(target)
		_jump_at = -1.0
		_fade = 0.0
		discovered = discovered or ocean
	elif _jump_at >= 0.0 and _jump_at - position < 0.25:
		_fade = clampf((_jump_at - position) / 0.25, 0.0, 1.0)
	else:
		_fade = move_toward(_fade, 1.0, delta * 2.0)
