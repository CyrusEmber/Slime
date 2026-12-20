extends Node3D

## Children have no player input. The follower retraces the parent's path through
## the slot instead of steering straight through the walls on a turn.
const OilReaction := preload("res://scripts/slime_forms/oil_reaction.gd")
const Sounds := preload("res://data/GameAudio.tres")

var volume: float
var adult := false
var shell: MeshInstance3D
var oil_reaction: OilReaction
var blaze: AudioStreamPlayer3D
var brain: BTPlayer
var _body := Node3D.new()
var _trail: Array[Vector3] = []
var _time := 0.0
var _radius: float
var _bounce := 0.0
var _label := Label3D.new()


func setup(center: Vector3, initial: float, stays: bool) -> void:
	position = center
	add_child(_body)
	blaze = Sounds.voice(_body, "Blaze", "blaze")
	var gel := Color("78bfeb") if stays else Color("86d6cd")
	shell = _ball(Vector3.ZERO, 1.0, gel)
	var mat := shell.material_override as StandardMaterial3D
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(gel, 0.68)
	mat.rim_enabled = true
	mat.rim = 0.7
	var core := _ball(Vector3(0, -0.12, 0), 0.38, Color("ffb36a"))
	core.name = "LifeCore"
	var light := core.material_override as StandardMaterial3D
	light.emission_enabled = true
	light.emission = Color("ffb36a")
	for side in [-1.0, 1.0]:
		var eye := _ball(Vector3(side * 0.34, 0.04, 0.928), 0.095, Color("172f39"))
		eye.scale.y = 1.52
		_ball(eye.position + Vector3(-0.015, 0.06, 0.081), 0.033, Color.WHITE)
	_label.text = "Home" if stays else "Follow"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 32
	_label.pixel_size = 0.003
	_label.visibility_range_end = 6.0
	add_child(_label)
	volume = initial
	grow(0.0)


func _ball(at: Vector3, radius: float, color: Color) -> MeshInstance3D:
	var ball := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 20
	mesh.rings = 10
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.19
	ball.mesh = mesh
	ball.material_override = material
	ball.position = at
	_body.add_child(ball)
	return ball


func grow(amount: float) -> void:
	volume += amount
	_radius = 0.5 * pow(volume, 1.0 / 3.0)
	_bounce = 0.28


func tend_den(bowl: Vector3, fed: bool, delta: float) -> void:
	var offset := Vector3(-0.42, 0, 0) if fed else Vector3(
			-0.83 + 0.24 * sin(_time * 1.5), 0, 0.46 * cos(_time))
	var target := bowl + offset
	target.y += _radius * 0.84 - 0.12
	_move(target, 1.75, delta)


func forage(ground: Vector3, speed: float, delta: float) -> bool:
	var target := ground + Vector3.UP * (_radius * 0.84)
	_move(target, speed, delta)
	_label.position.y += 0.35
	return position.is_equal_approx(target)


func follow(center: Vector3, gap: float, delta: float) -> void:
	if center.distance_to(position) > 9.0:
		_trail.clear()
		position = center
	if _trail.is_empty() or _trail.back().distance_to(center) > 0.085:
		_trail.append(center)
	var target := position
	if position.distance_to(center) > gap or _trail.size() > 17:
		target = _trail.front()
		if position.distance_to(target) < 0.09:
			_trail.pop_front()
	elif _trail.size() <= 1 and position.distance_to(center) < gap - 0.08:
		target = center + Vector3.RIGHT * gap
	_move(target, maxf(4.5, center.distance_to(position) * 2.0), delta)
	_fit_trail()


func _fit_trail() -> void:
	# Trace the actual walls along the recorded path. Scale in world axes so
	# turning around inside a gap cannot rotate the wide axis into the wall.
	var space := get_world_3d().direct_space_state
	var foot := PhysicsRayQueryParameters3D.create(position, position + Vector3.DOWN * 0.65, 1)
	var ground := space.intersect_ray(foot)
	if not ground.is_empty():
		_body.position.y += ground.position.y + _body.scale.y - position.y
	var origin := position + Vector3.UP * _body.position.y
	var fit := Vector3.ONE
	for axis in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var reach := _body.scale.x
		var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + axis * reach, 1))
		if not wall.is_empty():
			var ratio := clampf(origin.distance_to(wall.position) / reach, 0.22, 1.0)
			if axis.x != 0:
				fit.x = minf(fit.x, ratio)
			else:
				fit.z = minf(fit.z, ratio)
	if fit != Vector3.ONE:
		fit.y = minf(1.45, 1.0 / sqrt(fit.x * fit.z))
		_body.position.y += _body.scale.y * (fit.y - 1.0)
		_body.global_basis = _body.global_basis.scaled(fit)


func _move(target: Vector3, speed: float, delta: float) -> void:
	_time += delta
	var direction := target - position
	var moving := direction.length() > 0.045
	position = position.move_toward(target, speed * delta)
	if moving and Vector2(direction.x, direction.z).length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), minf(1, delta * 9))
	elif not moving:
		var camera_dir := get_viewport().get_camera_3d().global_position - position
		rotation.y = lerp_angle(rotation.y, atan2(camera_dir.x, camera_dir.z), minf(1, delta * 3))
	var wave := absf(sin(_time * 8.0)) if moving else 0.0
	_bounce = maxf(0.0, _bounce - delta)
	var stretch := 0.84 + 0.05 * sin(_time * 3.2) + 0.12 * wave
	_body.position.y = 0.065 * wave + _bounce * (0.28 - _bounce) * 8.0
	_body.basis = Basis.from_scale(Vector3(1.0 / sqrt(stretch), stretch, 1.0 / sqrt(stretch)) * _radius)
	_label.position.y = _radius + 0.23
