extends RefCounted
## Owns the opening composition and the one-shot orbit. Returns offsets only.
const Settings := preload("res://scripts/camera/slime_camera.gd")
const STEP := PI / 36.0
const MIN_STEPS := 9

var turn := 0.0
var lift := 0.0
var extra := 0.0
var _release_distance := 0.0
var arc := 0.0
var opening_weight := 0.0
var normal_fov := 0.0
var _origin := Vector3.INF
var _angles := Vector2.ZERO
var _time := 0.0
var _still := 0.0
var _heading := Vector3.ZERO
var _beat := -1.0
var _settings: Settings


func _init(settings: Settings) -> void:
	_settings = settings


func begin_opening(point: Vector3, angles: Vector2, fov: float) -> float:
	_origin = point
	_angles = angles
	normal_fov = fov
	opening_weight = 1.0
	return _settings.opening_fov


func update_opening(center: Vector3, angles: Vector2, delta: float) -> float:
	var travel := Vector2(center.x - _origin.x, center.z - _origin.z).length()
	var rotation := Vector2(angle_difference(_angles.x, angles.x), angles.y - _angles.y)
	var release := maxf(smoothstep(0.08, _settings.opening_release, travel), smoothstep(0.01, 0.55, rotation.length()))
	# Turning back toward the vessel cannot replay the zoom.
	opening_weight = move_toward(opening_weight, minf(opening_weight, 1.0 - release), delta * 2.0)
	return lerpf(normal_fov, _settings.opening_fov, opening_weight)


func reset() -> void:
	stop()
	extra = 0.0
	opening_weight = 0.0
	_still = 0.0
	_heading = Vector3.ZERO
	_beat = -1.0


func stop() -> void:
	_release_distance = extra
	arc = 0.0
	turn = 0.0
	lift = 0.0


func ready_on_beat(forward: Vector3, idle: bool, position: float, beat: float, delta: float) -> bool:
	if not idle or forward.dot(_heading) < 0.99999:
		_heading = forward
		_still = 0.0
		_beat = -1.0
		return false
	_still += delta
	if _still < beat * _settings.vista_wait_beats:
		return false
	if _beat < 0:
		_beat = ceilf(position / beat) * beat
	return position >= _beat


func _pose(angle: float, elevation: float) -> Vector2:
	var weight := smoothstep(0.0, PI * 0.55, absf(angle))
	var raise_by := maxf(0.0, deg_to_rad(_settings.vista_pitch) - elevation)
	return Vector2(raise_by * weight, _settings.vista_distance * weight)


func start(space: PhysicsDirectSpaceState3D, center: Vector3, rid: RID, eye_start: Vector3,
		back_start: Vector3, elevation: float, radius: float, margin: float) -> void:
	if not _settings.vista_enabled:
		return
	arc = 0.0
	var ray := PhysicsRayQueryParameters3D.create(center, center, PhysicsLayers.CAMERA_BLOCKER)
	ray.exclude = [rid]
	var probe := PhysicsShapeQueryParameters3D.new()
	var lens := SphereShape3D.new()
	lens.radius = margin
	probe.shape = lens
	probe.exclude = ray.exclude
	probe.collision_mask = ray.collision_mask
	var best := 0.0
	for side in [-1.0, 1.0]:
		var previous := eye_start
		var score := 0.0
		for step in range(1, roundi(_settings.vista_arc / 5.0) + 1):
			var angle: float = side * step * STEP
			var pose := _pose(angle, elevation)
			var pitch := elevation + pose.x
			var back := back_start.rotated(Vector3.UP, angle)
			var eye := center + (back * cos(pitch) + Vector3.UP * sin(pitch)) * (radius + pose.y)
			probe.transform = Transform3D(Basis.IDENTITY, previous)
			probe.motion = eye - previous
			ray.to = eye
			if space.cast_motion(probe)[0] < 1.0 or not space.intersect_ray(ray).is_empty():
				break
			previous = eye
			ray.to = center - back * 35.0 + Vector3.UP * 2.0
			score += 1.0 if space.intersect_ray(ray).is_empty() else 0.6
			if step >= MIN_STEPS and score > best:
				best = score
				arc = angle
	_time = 0.0


func advance(delta: float, elevation: float, focus: float) -> void:
	if arc == 0.0:
		extra = move_toward(extra, 0.0, delta * _settings.vista_release_speed)
		# A short charge can finish before the normal return. Never restore
		# discarded distance when focus falls on release or cancellation.
		if extra > 0.0:
			extra = minf(extra, _release_distance * (1.0 - smoothstep(0.0, 1.0, focus)))
		return
	_time += delta
	var hold_end := _settings.vista_out + _settings.vista_hold
	var duration := hold_end + _settings.vista_return
	var reach := smoothstep(0.0, _settings.vista_out, _time) - smoothstep(hold_end, duration, _time)
	turn = arc * reach
	var pose := _pose(turn, elevation)
	lift = pose.x
	extra = pose.y
	if _time >= duration:
		stop()
