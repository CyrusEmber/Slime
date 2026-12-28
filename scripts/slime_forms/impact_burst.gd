extends Node3D

## The pressure wave follows the gel. Detached beads stay in the contact frame.
const LIFETIME := 0.40
const DROP_TIME := 0.36
const DRAG := 4.0
const GRAVITY := Vector3.DOWN * 9.8
const MAX_REBOUND_DROPS := 5
const Budget := preload("res://scripts/activity/particles.gd")


## Keep the same material points throughout a hit, even as the cage rolls.
## Radial distance removes rigid translation and rotation from the speed.
class ContactPatch:
	var axis: Vector3
	var position: Vector3
	var compression := 0.0
	var speed := 0.0
	var _indices := PackedInt32Array()
	var _weights := PackedFloat32Array()
	var _last_radius := 0.0

	func sample(points: PackedVector3Array, center: Vector3, radius: float, delta: float) -> void:
		if _indices.is_empty():
			var total := 0.0
			for i in points.size():
				var alignment := center.direction_to(points[i]).dot(axis)
				if alignment > 0.88:
					_indices.append(i)
					_weights.append(alignment - 0.88)
					total += alignment - 0.88
			if _indices.is_empty():
				return
			for i in _weights.size():
				_weights[i] /= total
		var offset := Vector3.ZERO
		var distance := 0.0
		for i in _indices.size():
			var arm := points[_indices[i]] - center
			offset += arm * _weights[i]
			distance += arm.length() * _weights[i]
		if offset.is_zero_approx():
			return
		axis = offset.normalized()
		position = center + axis * distance
		compression = clampf(1.0 - distance / radius, -0.25, 0.40)
		if _last_radius > 0.0:
			speed = clampf((distance - _last_radius) / delta, -2.0, 2.0)
		_last_radius = distance


var kind: StringName
var _age := 0.0
var _surface: ShaderMaterial
var _cage: SoftBody3D
var _patch := ContactPatch.new()
var _rest_radius := 0.5
var _period := 1.0
var _stroke := 1.0
var _sample_frame := -1
var _profile := Vector4.ZERO
var _drops: MultiMesh
var _budget: Budget
var _ticket: Budget.Claim
var _velocities := PackedVector3Array()
var _widths := PackedFloat32Array()
var _glint: OmniLight3D
var _release_time := -1.0
var _release_start := 0
var _release_origin := Vector3.ZERO


func _init(effect: StringName) -> void:
	kind = effect
	process_physics_priority = 101
	set_physics_process(false)


func start(point: Vector3, direction: Vector3, magnitude: float, body: Node3D, pounce_charge := 0.0) -> void:
	var up := Vector3.RIGHT if absf(direction.y) > 0.98 else Vector3.UP
	global_transform = Transform3D(Basis.looking_at(direction, up), point)
	_patch.axis = body.body_center().direction_to(point) if body else direction
	if _patch.axis.is_zero_approx():
		_patch.axis = direction
	# One active component per outcome, in the order used by slime_jelly.
	var count := 5 if kind == &"hurt" else 7
	match kind:
		&"pounce":
			# Charge sets the stroke. Normal impact energy limits glancing hits.
			var strength := smoothstep(0.0, 1.0, pounce_charge)
			var contact := clampf(sqrt(magnitude / 2.2), 0.0, 1.0)
			_profile.x = lerpf(0.48, 1.06, strength) * lerpf(0.44, 1.0, contact)
			_stroke = lerpf(0.59, 1.0, strength)
			count = roundi(lerpf(5.0, 15.0, strength))
		&"block":
			_profile.y = 1.0
		&"hurt":
			_profile.z = 1.0
		&"counter", &"arrow_counter":
			_profile.w = lerpf(0.65, 1.0, clampf(magnitude, 0.0, 1.0))
			_glint = OmniLight3D.new()
			_glint.light_color = Color("ffe8b7")
			_glint.omni_range = 1.12
			_glint.omni_attenuation = 1.62
			_glint.position = Vector3.FORWARD * 0.17 + global_basis.inverse() * Vector3.UP * 0.06
			add_child(_glint)
	bind_body(body)
	if kind != &"block":
		var weight := _profile.x + _profile.z + _profile.w
		_make_drops(count, weight * (1.0 + clampf(_patch.compression, -0.1, 0.2)))
	_animate()


func bind_body(body: Node3D) -> void:
	if _surface:
		_surface.set_shader_parameter("impact_profile", Vector4.ZERO)
	_cage = body.get_node("Slime") if body else null
	set_physics_process(_cage != null)
	if not body:
		_surface = null
		return
	_rest_radius = pow(0.75 * _cage.volume() / PI, 1.0 / 3.0)
	if _surface:
		# A rebuilt body has no velocity history. Never count its resize as recoil.
		var axis := _patch.axis
		_patch = ContactPatch.new()
		_patch.axis = axis
	else:
		# Bound the visual period of the spring by its loaded mass and rest size.
		_period = _stroke * clampf(sqrt(_cage.total_mass * 0.5 / maxf(_rest_radius, 0.01)), 0.76, 1.24)
	_surface = body.body_surface_material()
	var wave := 1.0
	if kind == &"pounce":
		wave = _cage.ground_motion.get("pounce_wave", 1.0)
	elif kind in [&"block", &"counter", &"arrow_counter"]:
		wave = _cage.ground_motion.get("guard_wave", 1.0)
	_surface.set_shader_parameter("impact_wave", wave)
	_surface.set_shader_parameter("impact_profile", _profile)
	_surface.set_shader_parameter("impact_axis", _patch.axis)
	_surface.set_shader_parameter("impact_response", Vector3.ZERO)
	_surface.set_shader_parameter("impact_age", _age / _period)
	_sample_skin(get_physics_process_delta_time())


func _physics_process(delta: float) -> void:
	_sample_skin(delta)


func _sample_skin(delta: float) -> void:
	var frame := Engine.get_physics_frames()
	if not _surface or frame == _sample_frame or not _cage.is_physics_processing() or not _cage._initialized:
		return
	_sample_frame = frame
	_patch.sample(_cage.body_surface_points(), _cage.body_center(), _rest_radius, delta)
	_surface.set_shader_parameter("impact_axis", _patch.axis)
	# A glancing hit should only stretch along the part of the motion that reversed.
	var recoil := 0.0
	if kind == &"pounce":
		recoil = clampf(global_basis.z.dot(_cage.body_velocity()), 0.0, 4.0)
	_surface.set_shader_parameter("impact_response", Vector3(_patch.compression, _patch.speed, recoil))
	if _drops and _release_time < 0.0 and _age < 0.205 * _period and _patch.speed > 0.08:
		_release_drops()


func _release_drops() -> void:
	_release_time = _age
	_release_origin = to_local(_patch.position)
	_release_start = _velocities.size()
	var outward := global_basis.inverse() * _patch.axis
	var tangent := outward.cross(Vector3.UP if absf(outward.y) < 0.98 else Vector3.RIGHT).normalized()
	var count := clampi(1 + ceili(_patch.speed * 3.0), 2, MAX_REBOUND_DROPS)
	for i in count:
		var side := tangent.rotated(outward, i * 2.4)
		var velocity := side * (1.8 + _patch.speed) + outward * (0.5 + _patch.speed)
		_velocities.append(velocity + global_basis.inverse() * _cage.body_velocity() * 0.35)
		_widths.append((0.056 + 0.026 * cos(2.4 * i)) * _rest_radius * 2.0 * _stroke)
	_drops.visible_instance_count = _velocities.size()
	if _budget:
		_budget.resize(_ticket, _velocities.size())


func _make_drops(count: int, weight: float) -> void:
	var activity := preload("res://scripts/activity/runtime.gd").find(self)
	if activity:
		_budget = activity.particles
		_ticket = _budget.register(self, Budget.Tier.HIT, count)
		_drops = _budget.take(count + MAX_REBOUND_DROPS)
	if not _drops:
		var gel := ShaderMaterial.new()
		gel.shader = preload("res://assets/shaders/environment/rock_droplet.gdshader")
		var bead := SphereMesh.new()
		bead.radial_segments = 12
		bead.rings = 6
		bead.material = gel
		_drops = MultiMesh.new()
		_drops.transform_format = MultiMesh.TRANSFORM_3D
		_drops.mesh = bead
		_drops.instance_count = count + MAX_REBOUND_DROPS
	_drops.visible_instance_count = count
	var spray := MultiMeshInstance3D.new()
	spray.multimesh = _drops
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(spray)
	var up := global_basis.inverse() * Vector3.UP
	for i in count:
		var angle := i * 2.4 + 0.3
		var radial := Vector3(cos(angle), sin(angle), 0.0)
		var size := pow(absf(cos(i * 2.2)), 4.0)
		var speed := absf(sin(i * 5.2))
		var velocity: Vector3
		var width := 0.024 + 0.064 * size
		if kind == &"pounce":
			# A fast outer spray clears the target while heavier beads stay near the seam.
			velocity = radial * (5.3 + 4.9 * speed) + up * 1.4
			width = 0.052 + 0.112 * size
		elif kind == &"hurt":
			velocity = radial * (2.4 + 1.6 * speed) + up * 2.05 + Vector3.FORWARD * 0.45
			width = 0.036 + 0.077 * size
		else:
			velocity = Vector3.FORWARD * (3.25 + 1.6 * cos(i * 1.7)) + radial * 2.3 + up * 0.9
		_velocities.append(velocity * weight)
		_widths.append(width * weight)


func _exit_tree() -> void:
	if _budget and _drops and is_queued_for_deletion():
		_budget.recycle(_drops)
		_drops = null


func _process(delta: float) -> void:
	_age += delta
	if _surface and _age >= LIFETIME * _period:
		bind_body(null)
	if _age >= LIFETIME * _period and (not _drops or _age >= maxf(0.0, _release_time) + DROP_TIME * _stroke):
		queue_free()
		return
	if _surface:
		_surface.set_shader_parameter("impact_age", _age / _period)
	_animate()


func _animate() -> void:
	if _glint:
		_glint.light_energy = 1.44 * _profile.w * exp(-_age * 22.5)
	if not _drops:
		return
	var gravity := global_basis.inverse() * GRAVITY
	for i in _velocities.size():
		var rebound := _release_time >= 0.0 and i >= _release_start
		var t := _age - _release_time if rebound else _age
		var drag := exp(-DRAG * t)
		var stretch := 1.0 + 2.5 * exp(-t * 11.5)
		var fade := 1.0 - smoothstep(0.145, DROP_TIME, t / _stroke)
		var velocity := _velocities[i] * drag + gravity * t
		var point := _velocities[i] * (1.0 - drag) / DRAG + gravity * (0.5 * t * t)
		if rebound:
			point += _release_origin
		var up := Vector3.RIGHT if absf(velocity.normalized().y) > 0.98 else Vector3.UP
		# Keep the charge-dependent spread and give the longest streaks thinner cores.
		var diameter := _widths[i] * 0.43 * fade
		var width := diameter / sqrt(stretch)
		var axes := Basis.looking_at(velocity, up).scaled_local(Vector3(width, width, diameter * stretch))
		_drops.set_instance_transform(i, Transform3D(axes, point))
