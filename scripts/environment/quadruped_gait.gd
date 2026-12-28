@tool
extends RefCounted

## All anchors use the actor's parent space, like the PCG height sampler.
const Leg := preload("res://scripts/environment/quadruped_leg.gd")
const FEET := ["front_l", "back_r", "front_r", "back_l"]
const FLAT := Vector3(1, 0, 1)
const DIAGONALS := [[0, 1], [2, 3]]
const GROUPS := {
	"amble": [[3], [0], [1], [2]],
	"crawl": [[0], [1], [2], [3]],
	"biped": [[0], [1]],
	"bound": [[0, 2], [1, 3]],
}

var legs: Array[Leg] = []
var pattern: String
var pivot_rate: float
var head_drive := 0.0
var tail_drive := 0.0
var _groups: Array
var _lift: float
var _pivoting := false
var _size: float
var _step: float
var _initialized := false
var _group := 0
var _swing := false
var _progress := 0.0
var _duration := 0.0
var _at_rest := true
var _center: Vector3
var _shift := Vector3.ZERO
var _tilt := Vector3.ZERO


func _init(parts: Dictionary, profile: Dictionary, cache: Dictionary, size: float, stride: float) -> void:
	_size = size
	pattern = profile.get("pattern", "trot")
	pivot_rate = profile.get("pivot_rate", 0.0)
	_groups = GROUPS.get(pattern, DIAGONALS)
	_lift = profile.get("lift", 0.17)
	var feet := ["back_l", "back_r"] if pattern == "biped" else FEET
	for id: String in feet:
		legs.append(Leg.new(parts[id], profile, cache, id.begins_with("front")))
		_center += parts[id].position / feet.size()
	# A four-beat walk has three steps of support between swings.
	var beats := _groups.size()
	_step = minf(stride / (2.0 * beats), _center.y * size * 0.51 / (beats - 1))


func _rest(leg: Leg, at: Vector3, facing: Basis, ground: Callable) -> Vector3:
	var point := at + facing * (leg.rest * _size)
	if ground.is_valid():
		var y: float = ground.call(Vector2(point.x, point.z), 0.04)
		if is_finite(y):
			point.y = clampf(y, at.y - 0.08, at.y + 0.08)
	return point


func _reset(at: Vector3, yaw: float, ground: Callable) -> void:
	var facing := Basis(Vector3.UP, yaw)
	for leg in legs:
		leg.anchor = _rest(leg, at, facing, ground)
		leg.yaw = yaw
	_swing = false
	_at_rest = true
	_initialized = true


func _needs_step(at: Vector3, yaw: float, facing: Basis) -> bool:
	for i: int in _groups[_group]:
		var leg := legs[i]
		var offset := at + facing * (leg.rest * _size) - leg.anchor
		if (offset * FLAT).length() > 0.009 or absf(angle_difference(leg.yaw, yaw)) > 0.04:
			return true
	return false


func _begin() -> void:
	for i: int in _groups[_group]:
		var leg := legs[i]
		leg.takeoff = leg.anchor
		leg.takeoff_yaw = leg.yaw
	_progress = 0.0
	_swing = true


func advance(delta: float, previous: Vector3, at: Vector3, facing: float, turn: float,
		body: Transform3D, ground: Callable, bound: float, curl: float, fore: float,
		hop_phase: float) -> Transform3D:
	if not _initialized:
		_reset(previous, facing - turn, ground)
	# On a tight pivot three long support intervals would drag a short leg
	# across the ground. Change support patterns only between steps.
	if not _swing and pattern in ["crawl", "amble", "scurry"]:
		var pivot := absf(turn) > 0.4 * delta
		if pivot != _pivoting:
			_pivoting = pivot
			_groups = DIAGONALS if pivot else GROUPS.get(pattern, DIAGONALS)
			_group = 1 if turn > 0.0 else 0
	if not Engine.is_editor_hint() and Leg.Queries.gait and Leg.Queries.simulation and delta > 0.0:
		return Leg.Queries.gait.gait_step(self, delta, previous, at, facing, turn, body, ground,
				bound, curl, fore, hop_phase)
	var travel := (at - previous) * FLAT
	var heading := Basis(Vector3.UP, facing)
	var turn_step := 0.21 if _pivoting and pattern == "crawl" else (0.28 if _pivoting else 0.52)
	var rate := (travel.length() / _step + absf(turn) / turn_step) / delta
	var moving := rate > 0.04
	var shortest := maxf(0.058, 2.0 * delta) if _pivoting else 0.075
	var seconds := clampf(1.0 / maxf(rate, 0.1), shortest, 0.32) if moving else 0.15
	if pattern == "hop" and (bound > 0.0 or not travel.is_zero_approx()):
		# Keep contacts through compression. Unload each paw progressively as it
		# leaves the ground, then reach ahead for the next support interval.
		_swing = false
		_at_rest = true
		var free := smoothstep(0.04, 0.35, bound)
		var reach := travel.normalized() * (_step * 0.45 * smoothstep(PI * 0.5, PI * 0.8, hop_phase))
		for leg in legs:
			leg.anchor = leg.anchor.lerp(_rest(leg, at + reach, heading, ground), free)
			leg.yaw = lerp_angle(leg.yaw, facing, free)
	elif bound > 0.0 or curl > 0.0:
		# Release all support while airborne or tucked away.
		_reset(at, facing, ground)
	elif not _swing:
		# Lift the diagonal that would otherwise be swept under the belly.
		if _at_rest and absf(turn) > 0.0001 and _groups.size() == 2:
			_group = 1 if turn > 0.0 else 0
		_at_rest = not moving
		if not moving:
			for i in _groups.size():
				if _needs_step(at, facing, heading):
					_at_rest = false
					break
				_group = (_group + 1) % _groups.size()
		if not _at_rest:
			_begin()
			_duration = minf(seconds, 0.10) if _pivoting else seconds
	if _swing:
		_duration = move_toward(_duration, seconds, delta * 4.0)
		_progress = minf(1.0, _progress + delta / _duration)
		# Finish on the nearest physics tick. Never chase a moving target
		# for one extra frame once the sole has already touched down.
		if 1.0 - _progress < 0.5 * delta / _duration:
			_progress = 1.0
	body = _transfer_weight(delta, body, rate, turn)
	if pattern == "hop":
		var pitch := Basis(Vector3.RIGHT, -0.26 * bound * cos(hop_phase))
		body *= Transform3D(pitch, _center - pitch * _center)
	# Swinging feet share a predicted body pose, but sample terrain independently.
	var landing: Vector3
	var yaw: float
	var landing_basis: Basis
	var t: float
	var arc: float
	if _swing:
		var lead := _duration * (1.0 + 0.44 * (_groups.size() - 1) - _progress) / delta
		yaw = facing + clampf(turn * lead, -0.4, 0.4)
		landing_basis = Basis(Vector3.UP, yaw)
		landing = at + (travel * lead).limit_length(_step * (_groups.size() - 1))
		var margin := 0.12 if pattern == "crawl" or pattern == "scurry" else 0.04
		t = smoothstep(margin, 1.0 - margin, _progress)
		arc = sin(PI * _progress)
	var inverse := Basis(Vector3.UP, -facing)
	for i in legs.size():
		var leg := legs[i]
		var lift := 0.0
		if _swing and i in _groups[_group]:
			var goal := _rest(leg, landing, landing_basis, ground)
			leg.anchor = leg.takeoff.lerp(goal, t)
			leg.yaw = lerp_angle(leg.takeoff_yaw, yaw, t)
			var effort := smoothstep(0.0, 0.5 * _step, goal.distance_to(leg.takeoff))
			lift = arc * leg.pivot.y * lerpf(0.045, _lift, effort)
		var release := maxf(curl, fore if leg.front else 0.0)
		_place(leg, at, facing, inverse, body, lift, bound, hop_phase, release)
	if _swing and _progress >= 1.0:
		_swing = false
		_group = (_group + 1) % _groups.size()
	return body


## The supporting foreleg and opposite hip take the load together. Rotate
## around the trunk between them, leaving the root and planted soles alone.
func _transfer_weight(delta: float, body: Transform3D, rate: float, turn: float) -> Transform3D:
	var shift := Vector3.ZERO
	var tilt := Vector3.ZERO
	var nod := 0.0
	var tail := 0.0
	if _swing:
		var effort := smoothstep(0.0, 2.2, rate)
		var arc := sin(PI * _progress)
		var support := -arc * signf(legs[_groups[_group][0]].pivot.x)
		var lean := clampf(turn / (delta * 6.0), -1.0, 1.0)
		# Compress at contact, rise as the legs pass under the body.
		var rise := 0.077 * arc * arc - 0.052
		shift = Vector3(0.023 * support + 0.031 * lean, rise, 0.0) * _center.y * effort
		tilt = Vector3(0.036 * sin(TAU * _progress), 0.073 * support,
				-0.052 * support - 0.095 * lean) * effort
		match pattern:
			"scurry":
				shift *= Vector3(1.7, 0.65, 1.0)
				tilt *= Vector3(0.45, 0.48, 0.9)
				nod = 0.04 * arc * effort
			"bound":
				var rock := arc * (1.0 if _group == 0 else -1.0) * effort
				shift = Vector3(0, 0.13 * arc - 0.075, 0) * _center.y * effort
				tilt = Vector3(-0.14 * rock, 0, -0.08 * lean)
				tail = 0.23 * rock
			"amble":
				var sway := sin((_group + _progress) * PI * 0.5) * effort
				shift.x = 0.078 * _center.y * sway
				tilt = Vector3(0.025 * arc * effort, 0.075 * sway, -0.092 * sway - 0.06 * lean)
			"crawl":
				shift *= Vector3(3.0, 0.24, 1.0)
				tilt *= Vector3(0.15, 0.62, 0.28)
				nod = -0.035 * arc * effort
			"biped":
				shift.x = 0.12 * _center.y * support * effort
				tilt.z = (-0.09 * support - 0.075 * lean) * effort
				nod = sin(TAU * _progress) * 0.11 * effort
	var blend := 1.0 - exp(-24.0 * delta)
	head_drive = lerpf(head_drive, nod, blend)
	tail_drive = lerpf(tail_drive, tail, blend)
	_shift = _shift.lerp(shift, blend)
	_tilt = _tilt.lerp(tilt, blend)
	var rotation := Basis.from_euler(_tilt)
	return body * Transform3D(rotation, _center - rotation * _center + _shift)


func _place(leg: Leg, at: Vector3, facing: float, inverse: Basis, body: Transform3D, lift: float,
		bound: float, hop_phase: float, release: float) -> void:
	var local := inverse * (leg.anchor - at) / _size
	# Yield at extreme turns rather than crossing the legs or stretching the skin.
	var rest := leg.rest
	var reach := leg.pivot.y * 0.45
	var offset := (local - rest) * FLAT
	if offset.length_squared() > reach * reach or local.x * signf(rest.x) < 0.035:
		offset = offset.limit_length(reach)
		local.x = signf(rest.x) * maxf(0.035, signf(rest.x) * (rest.x + offset.x))
		local.z = rest.z + offset.z
		leg.anchor = at + (local * _size).rotated(Vector3.UP, facing)
	local.y += lift
	if pattern == "crawl":
		local.x += signf(rest.x) * maxf(0.0, lift - 0.006 / _size) * 1.65
	elif pattern == "hop":
		local.y += (0.054 if leg.front else 0.032) * bound
		local.z += (0.045 if leg.front else -0.075 * cos(hop_phase)) * maxf(bound - 0.04, 0.0)
	else:
		local.z += (0.24 if leg.front else -0.24) * leg.pivot.y * bound
	var twist := clampf(angle_difference(facing, leg.yaw), -0.52, 0.52)
	leg.support = (1.0 - release) * (1.0 - smoothstep(0.04, 0.55, bound)) * (
			1.0 - smoothstep(0.01, _lift, lift / leg.pivot.y))
	leg.solve(body * leg.pivot - leg.pivot, local - leg.pivot, twist, release)
