extends Node
## Game bindings only. Crest owns wave propagation and contact history.
var sea: Node
var target: SoftBody3D
var radius := 0.0
var level := 0.0
var lift := 0.0
var hulls := {}
var spray := preload("res://scripts/environment/water_spray.gd").new()
var crossings := 0
var returned := 0
var _last_break := {}
var _carry := 0.0
var _revision := -1


func bind_surface(surface: ShaderMaterial) -> void:
	spray.boundary = _boundary
	spray.bind(self, surface)
	if is_instance_valid(target):
		target.water_surface_crossed.connect(_crossing)


func _crossing(at: Vector2, velocity: Vector3) -> void:
	var sample: Dictionary = sea.crest_preview._samples.get(target.get_instance_id(), {})
	if sample.is_empty() or sample.generation != target._water_generation:
		return
	var relative: Vector3 = velocity - sample.surface_velocity
	if absf(relative.y) < 1.35 or relative.y * velocity.y <= 0.0:
		return
	var height: float = level + sample.AnimatedWavesLod.y
	var size := pow(3.0 * target.volume() / (4.0 * PI), 1.0 / 3.0)
	var motion := Vector2(relative.x, relative.z)
	spray.crossing(at, size, absf(relative.y), motion, height, relative.y > 0.0)
	if relative.y < 0.0:
		spray.entrain(at, size, height, sample.flow_velocity)
	crossings += 1


func _boundary(position: Vector3, probe: int) -> Dictionary:
	var at := Vector2(position.x, position.z)
	var sample: Dictionary = sea.crest_preview.sample_fields(self, at, 0.04, probe)
	if sample.is_empty() or Engine.get_physics_frames() - sample.tick > sea.crest_preview.FRESH_TICKS:
		return {}
	var wet: bool = sample.ClipLod.x < 0.5 and sample.DepthLod.x + sample.AnimatedWavesLod.y > 0
	return {"wet": wet, "height": level + sample.AnimatedWavesLod.y + sample.slope.dot(at - sample.position),
			"flow": sample.flow_velocity, "key": Vector2i(get_instance_id() & 0x7fffffff, probe)}


func _ambient(preview: RefCounted) -> void:
	if preview.calm_water or not preview.enabled_layers.has("FoamLod"):
		return
	# A snapped patch around the camera samples incident compression, never
	# transported foam or the player's own dynamic displacement.
	var origin: Vector2 = preview.view_center.snapped(Vector2.ONE)
	for i in 25:
		var at := origin + Vector2(i % 5 - 2, floori(i / 5.0) - 2) * 2.0
		var sample: Dictionary = preview.sample_fields(self, at, 0.1, 1000000000 + i)
		if sample.is_empty() or sample.position != at or Engine.get_physics_frames() - sample.tick > preview.FRESH_TICKS:
			continue
		if sample.ClipLod.x >= 0.5 or sample.DepthLod.x + sample.after_animated.y <= 0.0 \
				or sample.after_animated.y <= sample.after_animated.w or sample.incident_velocity.y <= 0 \
				or sample.compression >= preview.tuning.foam._WaveFoamCoverage:
			continue
		if _last_break.get(i, -1) == sample.tick:
			continue
		_last_break[i] = sample.tick
		spray.break_crest(Vector3(at.x, level + sample.AnimatedWavesLod.y, at.y), sample.flow_velocity + sample.incident_velocity)


func advance(delta: float) -> void:
	var preview = sea.crest_preview
	if _revision != preview.revision:
		_revision = preview.revision
		spray._crowns.clear()
		spray._drops.clear()
		spray.impacts.clear()
		spray._geometry_dirty = true
	_ambient(preview)
	_carry += delta
	while _carry + 0.00000001 >= 1.0 / 60:
		_carry -= 1.0 / 60
		if spray.active_count() or not spray._crowns.is_empty():
			spray.advance(1.0 / 60)
	spray.draw()
	for hit in spray.impacts:
		hulls[hit.query_id] = hit
		returned += 1
	spray.impacts.clear()


func track_player(slime: SoftBody3D, height: float) -> void:
	if is_instance_valid(target):
		_release_player()
	target = slime
	target.water_skin = preload("res://scripts/environment/crest_skin.gd").new()
	level = height
	lift = 0.0
	target.water_sampler = sea
	target.tree_exiting.connect(_release_player)
	if spray.boundary.is_valid():
		target.water_surface_crossed.connect(_crossing)


func _release_player() -> void:
	target.tree_exiting.disconnect(_release_player)
	if target.water_surface_crossed.is_connected(_crossing):
		target.water_surface_crossed.disconnect(_crossing)
	if is_instance_valid(sea):
		sea.crest_preview.forget_body(target)
	target.water_sampler = null
	target.water_skin = null
	target = null


func submit_sphere(body: RigidBody3D, position: Vector3, size: float) -> void:
	var id := body.get_instance_id()
	var key := Vector2i(id & 0x7fffffff, -1)
	hulls[key] = {"query_id": key, "sample_id": id, "position": position, "radius": size, "velocity": body.linear_velocity}


func submit_body(body: RigidBody3D, pose: Transform3D, size: Vector3) -> void:
	var preview = sea.crest_preview
	# Boats_Probes has an identity interaction parent. Convert its two sockets
	# from Unity forward (+Z) into the collider frame used by the probes.
	var align: bool = bool(preview.tuning.lift.model)
	var inputs: Array = preview.align_inputs if align else preview.hull_inputs
	var width: float = preview.align._ObjectWidth if align else 5.0
	var length: float = preview.align._ObjectLength if align else 12.0
	for i in inputs.size():
		var input: Dictionary = inputs[i]
		var p: Dictionary = input.transform.position
		var arm := pose.basis * (Vector3(p.x / width, p.y, -p.z / length) * size)
		var position := pose.origin + arm
		var radius: float = input.settings._Radius * size.x / width
		var probe: int = 1000 + i
		var key := Vector2i(body.get_instance_id() & 0x7fffffff, probe)
		preview.sample_fields(body, Vector2(position.x, position.z), radius, probe)
		var sphere: Dictionary = input.settings.duplicate()
		sphere.merge({"query_id": key, "position": position, "radius": radius,
				"velocity": body.linear_velocity + body.angular_velocity.cross(position - body.global_position)})
		hulls[key] = sphere
