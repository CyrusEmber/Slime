extends RefCounted

## World-space contacts feed independent water and snow histories.
signal contact(at: Vector3, velocity: Vector3, radius: float, action: int, player: bool, shape: int)

enum Action { STEP, SLIDE, LAUNCH, POUNCE, LAND }
enum Shape { SLIME, HOOF, BOOT, PAW, TALON }
const PLAYER_SLOTS := 7
const CAPACITY := 16
const LIFETIME := 0.82

var waves := PackedVector4Array() # world origin, age
var motion := PackedVector4Array() # horizontal velocity, contact radius, impulse
var _player_slot := 0
var _foot_slot := PLAYER_SLOTS
var _feet := {}
var _frame := 0
var _elapsed := 0.0
var active := 0
var liquid := true


func _init() -> void:
	waves.resize(CAPACITY)
	motion.resize(CAPACITY)


func clear() -> void:
	waves.fill(Vector4.ZERO)
	motion.fill(Vector4.ZERO)
	_feet.clear()
	active = 0


func clear_player() -> void:
	for i in PLAYER_SLOTS:
		if motion[i].w > 0.0:
			active -= 1
		motion[i] = Vector4.ZERO
		waves[i] = Vector4.ZERO


func advance(delta: float) -> void:
	if delta <= 0.0:
		return
	_elapsed += delta
	_frame += 1
	for id in _feet.keys():
		if _feet[id].frame < _frame - 1:
			_feet.erase(id)
	for i in CAPACITY:
		if motion[i].w <= 0.0:
			continue
		var wave := waves[i]
		wave.w += delta
		if wave.w >= LIFETIME:
			waves[i] = Vector4.ZERO
			motion[i] = Vector4.ZERO
			active -= 1
		else:
			waves[i] = wave


func emit(at: Vector3, velocity: Vector3, radius: float, action: Action, player := false,
		shape := Shape.SLIME) -> void:
	contact.emit(at, velocity, radius, action, player, shape)
	if not liquid:
		return
	_wave(at, velocity, radius, action, player)


func _wave(at: Vector3, velocity: Vector3, radius: float, action: Action, player: bool) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	var force := 0.24 + minf(speed * 0.07, 0.24)
	match action:
		Action.SLIDE:
			force = 0.29 + minf(0.42, speed * 0.11)
		Action.LAUNCH:
			force = 0.62
		Action.POUNCE:
			force = 0.94
		Action.LAND:
			force = 0.52 + minf(0.53, absf(velocity.y) * 0.10)
	var slot := _player_slot if player else _foot_slot
	if player:
		_player_slot = (_player_slot + 1) % PLAYER_SLOTS
	else:
		_foot_slot = PLAYER_SLOTS if slot + 1 == CAPACITY else slot + 1
	if motion[slot].w == 0.0:
		active += 1
	waves[slot] = Vector4(at.x, at.y, at.z, 0.0)
	var drift := Vector2(velocity.x, velocity.z).limit_length(8.0)
	if action == Action.LAND or action == Action.LAUNCH:
		drift *= 0.15
	motion[slot] = Vector4(drift.x, drift.y, clampf(radius, 0.05, 1.0), force)


func foot(id: int, at: Vector3, radius: float, planted: bool, shape := Shape.BOOT) -> void:
	# A stationary foot can compress snow without generating a water wave.
	var track: Dictionary = _feet.get(id, {})
	if track.is_empty():
		_feet[id] = {point = at, time = _elapsed, planted = planted, frame = _frame, peak = at.y}
		if planted:
			contact.emit(at, Vector3.ZERO, radius, Action.STEP, false, shape)
		return
	track.frame = _frame
	track.peak = maxf(track.peak, at.y)
	var step: Vector3 = at - track.point
	var duration: float = _elapsed - track.time
	var distance := Vector2(step.x, step.z).length()
	if planted and (not track.planted or (duration >= 0.075 and distance >= maxf(radius, 0.11))):
		if duration > 0.0:
			var velocity := step / duration
			var action := Action.SLIDE if shape == Shape.SLIME else Action.STEP
			var drop: float = track.peak - at.y
			if not track.planted and drop > (0.16 if shape == Shape.SLIME else 0.24):
				action = Action.LAND
				velocity.y = -sqrt(19.6 * drop)
			if distance < 1.8 or action == Action.LAND:
				contact.emit(at, velocity, radius, action, false, shape)
			if distance < 1.8 and liquid:
				_wave(at, step / duration, radius, Action.STEP, false)
		track.peak = at.y
		track.point = at
		track.time = _elapsed
	track.planted = planted
