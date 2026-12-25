extends RefCounted

## This object belongs to the run. Rebuilding landmarks cannot reset the response.
var layer: Node3D
var responded := false
var _active: RefCounted
var _revision := -1


func sync(host: Node3D, world: RefCounted, library: RefCounted, weather: RefCounted, playable: bool) -> bool:
	if not world or not world.mainland:
		if is_instance_valid(layer):
			layer.free()
		layer = null
		_active = null
		_revision = -1
		return true
	if world == _active and world.revision == _revision:
		return true
	var plan = world.mainland
	if world.revision < _revision or plan.cave.is_empty():
		return false
	if not is_instance_valid(layer):
		layer = plan.provider.new()
		layer.name = "EmberLandmarks"
		host.add_child(layer)
		layer.global_transform = Transform3D.IDENTITY
	if not layer.rebuild(plan.profile, plan.churches, library, weather, playable):
		if not _active:
			layer.free()
			layer = null
		return false
	_active = world
	_revision = world.revision
	return true


func observe(camera: Camera3D, body: Node3D, core: Vector4) -> void:
	if responded or not is_instance_valid(layer) or not camera.is_current() or core.w <= 0:
		return
	var profile: Dictionary = _active.mainland.profile
	var eye := camera.global_position
	var local: Vector3 = _active.mainland.cave.frame.affine_inverse() * eye
	if absf(local.x) < 12 and absf(local.z) < 15:
		return
	var center: Vector3 = profile.corona_center
	var radius: float = profile.corona_radius
	if layer.has_method("solar_effects"):
		var fx = layer.solar_effects()
		if not fx.orb.visible:
			return
		center = fx.orb.global_position
		radius = fx.orb.mesh.radius * fx.orb.scale.x
	var distance := eye.distance_to(center)
	if distance <= radius or not _clear(camera, center):
		return
	var point := Vector3(core.x, core.y, core.z)
	if not _clear(camera, point):
		return
	# Project the tangent circle of the sphere, including the off-axis case.
	var plane := Basis.looking_at(center - eye)
	var ratio := radius / distance
	var middle := center + plane.z * radius * ratio
	var extent := radius * sqrt(1.0 - ratio * ratio)
	for i in 16:
		var offset := plane * Vector3(cos(i * TAU / 16), sin(i * TAU / 16), 0)
		if not _clear(camera, middle + offset * extent):
			return
	for target: Vector3 in profile.skyline:
		if _clear(camera, target.move_toward(eye, 0.5)):
			responded = true
			layer.play_resonance(body)
			return


static func _clear(camera: Camera3D, point: Vector3) -> bool:
	if not camera.is_position_in_frustum(point):
		return false
	var query := PhysicsRayQueryParameters3D.create(camera.global_position, point, PhysicsLayers.WORLD)
	return camera.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
