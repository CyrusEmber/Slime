extends RefCounted
## One envelope per priority. A cluster of hits can extend a dip, never sum it.
const Mixer := preload("res://scripts/audio/bus_mixer.gd")
const DURATIONS := {2: 0.35, 3: 0.4, 5: 0.6}

var _mix: Mixer
var _remaining := {2: 0.0, 3: 0.0, 5: 0.0}
var _travel := 0.0
var _rest := 0.0
var _surface := ""
var _pace := 0.0
var _accent := 0.0
var _cooldown := 0.0
var _focus := 0.0
var _depth := 0.0


func _init(mixer: Mixer) -> void:
	_mix = mixer


func reset() -> void:
	for db: int in DURATIONS:
		_remaining[db] = 0.0
	_travel = 0.0
	_rest = 0.0
	_surface = ""
	_pace = 0.0
	_accent = 0.0
	_cooldown = 0.0
	_focus = 0.0
	_depth = 0.0
	for bus: StringName in _mix.offsets:
		_mix.offset(bus, 0.0)
	_mix.underwater(0.0)


func landed(speed: float) -> void:
	if speed >= 5.0:
		_remaining[2] = DURATIONS[2]


func hit(kind: StringName, _source: Node3D, _target: Node3D, _point: Vector3,
		_direction: Vector3, magnitude: float) -> void:
	if magnitude <= 0:
		return
	match kind:
		&"counter", &"arrow_counter":
			_remaining[5] = DURATIONS[5]
		&"pounce", &"whip", &"marble":
			_remaining[3] = DURATIONS[3]


func _duck(delta: float, danger: bool) -> float:
	var dip := 0.0
	for db: int in DURATIONS:
		if danger:
			_remaining[db] = 0.0
		var left: float = _remaining[db]
		if left > 0.0:
			var length: float = DURATIONS[db]
			var attack := minf((length - left + delta) / 0.025, 1.0)
			dip = maxf(dip, db * attack * smoothstep(0.0, length - 0.09, left))
			_remaining[db] = maxf(0.0, left - delta)
	return dip


func _movement(delta: float, speed: float, surface: String) -> float:
	_cooldown = maxf(0.0, _cooldown - delta)
	_accent = maxf(0.0, _accent - delta * 2.0)
	if speed > 0.18:
		_rest = 0.0
		_travel += delta
		if _cooldown <= 0 and _travel > 2.0 and (surface != _surface or speed > _pace + 1.8):
			_accent = 1.0
			_cooldown = 1.25
		_surface = surface
	else:
		_rest += delta
		# Bridge contact gaps and the brief pause between strokes.
		if _rest > 0.35:
			_travel = 0.0
	_pace = lerpf(_pace, speed, 1.0 - exp(-delta / 0.25))
	var db := 2.0 * (clampf((_travel - 2.0) / 3.0, 0.0, 1.0)
			+ clampf((_travel - 5.0) / 5.0, 0.0, 1.0)
			+ clampf((_travel - 10.0) / 10.0, 0.0, 1.0))
	return maxf(0.0, db - 2.0 * _accent)


func advance(delta: float, speed: float, surface: String, depth: float, menu: bool, danger: bool) -> void:
	var active := _mix.option("dynamic") != 0
	var trim := _movement(delta, speed, surface) * _mix.option("motion_trim") / 100.0
	var dip := _duck(delta, danger) * _mix.option("music_duck") / 100.0
	_focus = move_toward(_focus, float(active and menu), delta * 4.0)
	_depth = move_toward(_depth, depth if active else 0.0, delta * 3.0)
	_mix.underwater(_depth)
	_mix.offset(&"Ambience", -3.0 * _focus - 2.0 * _depth)
	var target := -maxf(trim if active else 0.0, _focus * 6.0)
	_mix.offset(&"Motion", move_toward(_mix.offsets.Motion, target, delta * 12.0))
	_mix.offset(&"Music", move_toward(_mix.offsets.Music, -dip if active else 0.0, delta * 300.0))
