@tool
extends Node3D

const Brush := preload("res://assets/models/biomes/meadow/brush.gd")
const HEIGHT := 0.93
const LIMIT := 0.32
const TOP := 0.72
const LOAD_TIME := 0.095

var releases := 0
var depth := 0.0
var warning := false
var action := "breathe"
var _clock := 0.0
var _remaining := 0.0
var _cool := 0.0
var _peak := 0.0
var _last := INF
var _down := 0.0
var _body := 0
var _armed := false
var _stem: MeshInstance3D
var _cap: MeshInstance3D
var _feet: Array[MeshInstance3D] = []
var _solid: AnimatableBody3D
var body_lift := 0.0
var body_tilt := 0.0
var refresh_visuals := true


func setup(meshes: Dictionary, playable: bool) -> void:
	_stem = Brush.mount(self, meshes.stem)
	_cap = Brush.mount(self, meshes.cap, Vector3.UP * (HEIGHT - 0.24))
	for side in [-1, 1]:
		_feet.append(Brush.mount(self, meshes.foot, Vector3.RIGHT * 0.164 * side))
	if playable:
		_solid = AnimatableBody3D.new()
		_solid.sync_to_physics = false
		_solid.collision_layer = PhysicsLayers.SOLID_WORLD
		_solid.collision_mask = 0
		_solid.set_meta(&"surface_material", &"soft")
		var shape := CollisionShape3D.new()
		shape.shape = CylinderShape3D.new()
		shape.shape.radius = TOP
		shape.shape.height = 0.31
		_solid.add_child(shape)
		add_child(_solid)
		_solid.position.y = HEIGHT - 0.155


func interrupt() -> void:
	_body = 0
	_last = INF
	_down = 0.0
	_remaining = 0.0
	_cool = 0.0
	_armed = false
	warning = false
	depth = 0.0
	action = "breathe"
	_commit_body(0.0, 0.0)


## Resolve at most one impulse against the same body. Sample the incoming
## speed before Jolt arrests it. Side overlap never arms a landing.
func sample(id: int, bottom: float, radial: float, velocity: float, mass: float, delta: float) -> float:
	if id != _body:
		interrupt()
		_body = id
	_clock += delta
	_cool = maxf(0.0, _cool - delta)
	var gap := bottom - HEIGHT + depth
	var inside := radial <= TOP
	var launch := 0.0
	# A retreating cap must not count its own compression as a separation.
	var clear := bottom > HEIGHT + 0.18
	if not inside or clear or gap < -0.39:
		_remaining = 0.0
		warning = false
		_armed = inside and clear
	elif _remaining > 0.0:
		_remaining = maxf(0.0, _remaining - delta)
		depth = _peak * smoothstep(0.0, 1.0, 1.0 - _remaining / (LOAD_TIME + (0.12 if warning else 0.0)))
		if _remaining == 0.0:
			launch = 8.1 if warning else 6.25
			releases += 1
			_cool = 2.35
			warning = false
	elif _armed and gap <= 0.055:
		# A gentle touchdown spends this approach too. Pressing down later
		# while standing on the cap is not another landing.
		_armed = false
		if _last > gap and minf(velocity, _down) < -0.65:
			warning = _cool > 0.0
			_peak = minf(LIMIT, 0.082 + 0.043 * mass + 0.014 * absf(minf(velocity, _down)))
			_remaining = LOAD_TIME + (0.12 if warning else 0.0)
	_last = gap
	_down = velocity
	if _remaining == 0:
		depth = move_toward(depth, 0.0, delta * 3.2)
	var idle := fmod(_clock, 7.0)
	var lift := 0.0
	var tilt := 0.0
	if warning:
		action = "warn"
		tilt = 0.17 * sin(_clock * 47)
	elif _remaining > 0:
		action = "compress"
	elif launch > 0.0:
		action = "launch"
	elif _cool > 1.85:
		action = "wobble"
		tilt = 0.14 * sin((_cool - 1.85) * 32) * (_cool - 1.85) * 2.0
	elif radial > 2.2 and idle < 0.44:
		action = "hop"
		lift = _hop(idle)
	elif radial > 2.2 and idle > 5.4:
		action = "hide"
		depth = _hide(idle - 5.4)
	else:
		action = "breathe"
		lift = _breath(_clock)
	_commit_body(lift, tilt)
	return launch


func _commit_body(lift: float, tilt: float) -> void:
	body_lift = lift
	body_tilt = tilt
	if _solid:
		_solid.position.y = HEIGHT - 0.155 + lift - depth
	if refresh_visuals:
		refresh_pose()


func refresh_pose() -> void:
	if _cap:
		_pose(body_lift, body_tilt, depth)


static func _hop(seconds: float) -> float:
	return 0.23 * sin(PI * seconds / 0.44)


static func _hide(seconds: float) -> float:
	return 0.29 * sin(PI * seconds / 1.6)


static func _breath(seconds: float) -> float:
	return 0.015 * sin(seconds * 3.0)


func present(motion: String, seconds: float) -> void:
	var lift := _hop(fmod(seconds, 0.44)) if motion == "hop" else _breath(seconds)
	_pose(lift, 0.0, _hide(fmod(seconds, 1.6)) if motion == "hide" else 0.0)


func _pose(lift: float, tilt: float, compression: float) -> void:
	_cap.position.y = HEIGHT - 0.24 + lift - compression
	_cap.rotation.z = tilt
	_cap.scale = Vector3(1 + compression * 0.38, 1, 1 + compression * 0.38)
	_stem.scale.y = 1.0 - compression / 0.61
	_stem.position.y = lift
	for foot in _feet:
		foot.position.y = maxf(0.0, lift * 0.82)
		foot.rotation.x = -lift * 1.4
