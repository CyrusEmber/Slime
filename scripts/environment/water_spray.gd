extends RefCounted

## Transient crown sheets and ballistic droplets. All droplets share one mesh.
const Crown := preload("res://scripts/environment/water_crown.gd")
const MAX_DROPS := 128
const GRAVITY := 9.81
const MAX_AGE := 0.55
const LARGE_RELEASE := 0.098
const SMALL_RELEASE := 0.145
const WASH_RELEASE := 0.208
const EXIT_RELEASE := 0.065
const SHEET_WATER_PARAMETERS := [
	&"bed_height", &"height_field", &"water_extent", &"water_level", &"tint",
	&"wave_a", &"wave_a2", &"wave_b", &"wave_b2", &"wave_c", &"wave_c2",
]
const SHEET_WATER_FRAME_PARAMETERS := [&"water_phase", &"ripple_enabled", &"ripple_rect"]

class Drop:
	var position: Vector3
	var velocity: Vector3
	var diameter: float
	var age := 0.0
	var near_body := false

	func _init(at: Vector3, motion: Vector3, size: float, washed: bool = false) -> void:
		position = at
		velocity = motion
		diameter = size
		near_body = washed


var _drops: Array[Drop] = []
var _crowns: Array[Crown] = []
var _bow: Crown
var _released_bows: Array[Crown] = []
var _rng := RandomNumberGenerator.new()
var _mesh: MultiMesh
var _crown_mesh: MeshInstance3D
var _surface: ShaderMaterial
var _sheet: ShaderMaterial
var _level := 0.0


func _init() -> void:
	_rng.seed = 6379


func bind(parent: Node, surface: ShaderMaterial) -> void:
	var droplet := SphereMesh.new()
	droplet.radial_segments = 12
	droplet.rings = 6
	var water := StandardMaterial3D.new()
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.albedo_color = Color(0.76, 0.91, 0.94, 0.59)
	water.roughness = 0.14
	water.metallic_specular = 0.85
	water.render_priority = 2
	droplet.material = water

	_mesh = MultiMesh.new()
	_mesh.transform_format = MultiMesh.TRANSFORM_3D
	_mesh.mesh = droplet
	_mesh.instance_count = MAX_DROPS
	_mesh.visible_instance_count = 0
	var batch := MultiMeshInstance3D.new()
	batch.name = "SplashDroplets"
	batch.multimesh = _mesh
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(batch)

	_surface = surface
	_sheet = ShaderMaterial.new()
	_sheet.shader = preload("res://assets/shaders/environment/splash_sheet.gdshader")
	for parameter in SHEET_WATER_PARAMETERS:
		var value: Variant = _surface.get_shader_parameter(parameter)
		if value != null:
			_sheet.set_shader_parameter(parameter, value)
	_sheet.render_priority = 1
	_crown_mesh = MeshInstance3D.new()
	_crown_mesh.name = "SplashCrown"
	_crown_mesh.material_override = _sheet
	_crown_mesh.extra_cull_margin = 0.12
	_crown_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(_crown_mesh)


func crossing(
		at: Vector2, radius: float, speed: float, motion: Vector2,
		level: float, leaving: bool) -> void:
	_level = level
	_bow = null
	_crowns.append(Crown.new(at, radius, speed, motion, level, leaving))


func _release(crown: Crown, large: bool) -> void:
	var strength := crown.strength
	var count := roundi(lerpf(2.0, 6.0, strength) if large else lerpf(10.0, 22.0, strength))
	if not large:
		count -= crown.lip_threads.size() / 2
	var size_range := Vector2(0.041, 0.063) if large else Vector2(0.016, 0.028)
	var lift_range := Vector2(0.48, 0.90) if large else Vector2(0.28, 0.69)
	for i in count:
		if _drops.size() >= MAX_DROPS:
			break
		var lobe := floori(float(i * Crown.LOBES) / count)
		var side := _rng.randf_range(-0.2, 0.2) if large else _rng.randf_range(-0.55, 0.55)
		# Fine spray peels off in small groups around the longer lip folds.
		var clustered := not large and i % 3 != 2
		if clustered:
			@warning_ignore("integer_division")
			lobe = (i / 3 * 3 + 1) % Crown.LOBES
			side *= 0.52
		if crown.entry_exposure(crown.direction(lobe, side)) < 0.25:
			lobe = (lobe + Crown.LOBES / 2) % Crown.LOBES
		var direction := crown.direction(lobe, side)
		var start := crown.point(lobe, side, 1.0)
		var outward := _rng.randf_range(0.63, 1.23) * (0.75 + strength * 0.52)
		outward *= 0.68 if clustered else 1.0
		var motion := direction * outward + crown.bias * 0.85
		var lift := _rng.randf_range(lift_range.x, lift_range.y) * (0.80 + strength * 0.21)
		lift *= 1.0 - 0.46 * maxf(0.0, direction.dot(crown.bias))
		var velocity := Vector3(motion.x, lift, motion.y)
		_drops.append(Drop.new(start, velocity, _rng.randf_range(size_range.x, size_range.y)))


func _release_thread(crown: Crown, thread: Crown.LipThread) -> void:
	if _drops.size() >= MAX_DROPS:
		return
	var start := crown.thread_point(thread, 1.0)
	if start.y <= crown.level:
		return
	var outward := crown.direction(thread.lobe, thread.side)
	var motion := outward * _rng.randf_range(0.36, 0.66) + crown.bias * 0.78
	var lift := lerpf(0.36, 0.15, thread.lean) - 0.32 * maxf(0.0, outward.dot(crown.bias))
	var velocity := Vector3(motion.x, lift, motion.y)
	var bead := thread.bead_radius(crown.age)
	_drops.append(Drop.new(start, velocity, bead))
	if thread.satellite and _drops.size() < MAX_DROPS:
		var side := Vector3(-outward.y, 0.0, outward.x) * signf(thread.side)
		var at := crown.thread_point(thread, 0.64)
		var satellite := thread.satellite_radius(crown.age)
		_drops.append(Drop.new(at, velocity * 0.72 + side * 0.24, satellite))
		if thread.double_bead and _drops.size() < MAX_DROPS:
			var lower := crown.thread_point(thread, 0.40)
			_drops.append(Drop.new(lower, velocity * 0.34 + side * 0.26, satellite * 0.62))


func _release_wash(crown: Crown) -> void:
	var strength := crown.strength
	var count := roundi(lerpf(5.0, 9.0, strength))
	for i in count:
		if _drops.size() >= MAX_DROPS:
			break
		var angle := TAU * i / count + _rng.randf_range(-0.22, 0.22) + 0.29
		var outward := Vector2.from_angle(angle)
		var start := crown.center + outward * crown.radius * _rng.randf_range(0.92, 1.44)
		var motion := outward * _rng.randf_range(0.20, 0.52) * (0.82 + strength * 0.35)
		motion += crown.bias * _rng.randf_range(0.12, 0.34)
		var lift := _rng.randf_range(0.11, 0.26)
		var size := _rng.randf_range(0.019, 0.032)
		if i == 0:
			size = lerpf(0.027, 0.041, strength)
		_drops.append(Drop.new(
				Vector3(start.x, _level + 0.014, start.y),
				Vector3(motion.x, lift, motion.y), size, true))
		if i % 2 == 0 and _drops.size() < MAX_DROPS:
			var micro := _rng.randf_range(0.011, 0.019)
			var cluster := crown.center + outward * crown.radius * _rng.randf_range(0.94, 1.50)
			_drops.append(Drop.new(
					Vector3(cluster.x, _level + 0.018, cluster.y),
					Vector3(motion.x * 1.24, lift * 1.40, motion.y * 1.24), micro, true))
	for i in 3:
		if _drops.size() >= MAX_DROPS:
			break
		var churn_angle := _rng.randf_range(0.0, TAU)
		var churn := crown.center + (Vector2.from_angle(churn_angle)
				* crown.radius * _rng.randf_range(0.94, 1.28))
		_drops.append(Drop.new(
				Vector3(churn.x, _level + 0.010, churn.y),
				Vector3(_rng.randf_range(-0.16, 0.16), _rng.randf_range(0.10, 0.24),
						_rng.randf_range(-0.16, 0.16)),
				_rng.randf_range(0.010, 0.017), true))


func _release_exit(crown: Crown) -> void:
	for i in 5:
		if _drops.size() >= MAX_DROPS:
			break
		var angle := TAU * i / 5.0 + 0.22
		if crown.bias.length_squared() > 0.0064:
			angle = (-crown.bias).angle() + lerpf(-1.25, 1.25, i / 4.0)
		var lobe := posmod(roundi(angle * Crown.LOBES / TAU), Crown.LOBES)
		var at := crown.point(lobe, _rng.randf_range(-0.25, 0.25), 1.0)
		var outward := Vector2.from_angle(angle) * _rng.randf_range(0.51, 0.90)
		var motion := Vector3(outward.x, _rng.randf_range(0.58, 1.02), outward.y)
		_drops.append(Drop.new(at, motion, _rng.randf_range(0.025, 0.047)))


func clear_push() -> void:
	_bow = null
	_released_bows.clear()


func update_push(delta: float, at: Vector2, radius: float, motion: Vector2, level: float) -> Crown:
	var speed := motion.length()
	var drive := smoothstep(0.42, 2.45, speed)
	if not _crowns.is_empty():
		drive = 0.0
	var heading := motion.normalized()
	var released: Crown
	if _bow != null and _bow.strength > 0.15:
		var forward_load := drive * maxf(0.0, heading.dot(_bow.bias))
		if forward_load < 0.56 * _bow.strength or heading.dot(_bow.bias) < 0.64:
			released = _bow
			_released_bows.append(released)
			_bow = null
	if _bow == null:
		if drive < 0.01:
			return released
		_bow = Crown.new(at, radius, 0.0, motion, level, false, true)
		_bow.bias = heading
	_bow.strength = move_toward(_bow.strength, drive, 3.6 * delta)
	if drive > 0.0:
		_bow.center = at
		_bow.radius = radius
		_bow.bias = _bow.bias.lerp(heading, 1.0 - exp(-9.0 * delta)).normalized()
	if _bow.strength <= 0.001:
		_bow = null
	return released


func sides(at: Vector2, radius: float, motion: Vector2, level: float) -> void:
	_level = level
	var forward := motion.normalized()
	if _bow != null:
		_bow.last_push_release = _bow.age
	for sign_value: float in [-1.0, 1.0]:
		for i in 3:
			if _drops.size() >= MAX_DROPS:
				return
			var outward := forward.rotated(sign_value * _rng.randf_range(0.22, 1.20))
			var root := at + radius * outward
			var start := Vector3(root.x, level + 0.018, root.y)
			if _bow != null:
				var offset := sign_value * i * 0.065
				outward = _bow.bias.rotated(_bow.shoulder_angle(sign_value) + offset)
				start = _bow.bow_point(outward, 1.0)
				start.y = maxf(start.y, level + 0.018)
			var velocity := outward * _rng.randf_range(0.55, 1.10) + motion * 0.48
			var size := radius * 0.10 if i == 0 else _rng.randf_range(0.018, 0.031)
			_drops.append(Drop.new(start, Vector3(velocity.x, _rng.randf_range(0.6, 1.45), velocity.y),
					size))


func advance(delta: float) -> void:
	for i in range(_released_bows.size() - 1, -1, -1):
		var sheet := _released_bows[i]
		sheet.age += delta
		sheet.center += sheet.bias * (0.46 * delta)
		sheet.radius += 0.78 * delta
		sheet.strength *= exp(-7.0 * delta)
		if sheet.strength < 0.025:
			_released_bows.remove_at(i)
	if _bow != null:
		_bow.age += delta
	for i in range(_drops.size() - 1, -1, -1):
		var drop := _drops[i]
		drop.age += delta
		drop.position += drop.velocity * delta - Vector3.UP * (0.5 * GRAVITY * delta * delta)
		drop.velocity.y -= GRAVITY * delta
		if drop.position.y <= _level or drop.age >= MAX_AGE:
			_drops.remove_at(i)
	for i in range(_crowns.size() - 1, -1, -1):
		var crown := _crowns[i]
		var before := crown.age
		crown.age += delta
		if crown.leaving:
			if before < EXIT_RELEASE and crown.age >= EXIT_RELEASE:
				_release_exit(crown)
		else:
			if before < LARGE_RELEASE and crown.age >= LARGE_RELEASE:
				_release(crown, true)
			if before < SMALL_RELEASE and crown.age >= SMALL_RELEASE:
				_release(crown, false)
			if before < WASH_RELEASE and crown.age >= WASH_RELEASE:
				_release_wash(crown)
			for thread in crown.lip_threads:
				if before < thread.release_age and crown.age >= thread.release_age:
					_release_thread(crown, thread)
		if crown.age >= crown.lifetime:
			_crowns.remove_at(i)


func draw() -> void:
	if _mesh == null:
		return
	_draw_crowns()
	for i in _drops.size():
		var drop := _drops[i]
		var size := drop.diameter * smoothstep(0.0, 0.055, drop.position.y - _level)
		var direction := drop.velocity.normalized()
		var stretch := size * (1.25 + 0.65 * clampf(drop.velocity.length() / 2.0, 0.0, 1.0))
		var shape := _drop_basis(direction, size, stretch)
		_mesh.set_instance_transform(i, Transform3D(shape, drop.position))
	var drawn := _drops.size()
	if _bow != null and _bow.strength > 0.28:
		var pool := smoothstep(0.012, 0.19, _bow.age - _bow.last_push_release)
		for side: float in [-1.0, 1.0]:
			if drawn >= MAX_DROPS or pool < 0.08:
				break
			var dir := _bow.bias.rotated(_bow.shoulder_angle(side))
			var tip := _bow.bow_point(dir, 1.0)
			var size := _bow.radius * 0.10 * pool
			_mesh.set_instance_transform(drawn, Transform3D(Basis.from_scale(Vector3.ONE * size), tip))
			drawn += 1
	for crown in _crowns:
		for thread in crown.lip_threads:
			if drawn >= MAX_DROPS:
				break
			if thread.attached(crown.age):
				var size := thread.bead_radius(crown.age)
				var center := crown.thread_point(thread, 1.0)
				var axis := (center - crown.thread_point(thread, 0.68)).normalized()
				var shape := _drop_basis(axis, size, size * lerpf(0.70, 1.47, thread.extension(crown.age)))
				_mesh.set_instance_transform(drawn, Transform3D(shape, center))
				drawn += 1
				if thread.satellite and drawn < MAX_DROPS:
					var bead := thread.satellite_radius(crown.age)
					var at := crown.thread_point(thread, 0.64)
					_mesh.set_instance_transform(drawn, Transform3D(Basis.from_scale(
							Vector3(bead, bead * 1.1, bead)), at))
					drawn += 1
					if thread.double_bead and drawn < MAX_DROPS:
						var lower := bead * 0.62
						_mesh.set_instance_transform(drawn, Transform3D(Basis.from_scale(
								Vector3(lower, lower, lower)),
								crown.thread_point(thread, 0.40)))
						drawn += 1
	_mesh.visible_instance_count = drawn


func _drop_basis(direction: Vector3, width: float, length_m: float) -> Basis:
	var axis := Vector3.FORWARD if absf(direction.y) > 0.9 else Vector3.UP
	var right := direction.cross(axis).normalized()
	return Basis(right * width, direction * length_m, right.cross(direction) * width)


func _draw_crowns() -> void:
	if _crowns.is_empty() and _bow == null and _released_bows.is_empty():
		_crown_mesh.mesh = null
		return
	for parameter in SHEET_WATER_FRAME_PARAMETERS:
		var value: Variant = _surface.get_shader_parameter(parameter)
		if value != null:
			_sheet.set_shader_parameter(parameter, value)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for crown in _crowns:
		crown.append_mesh(vertices, normals, colors, uvs, indices)
	for sheet in _released_bows:
		sheet.append_mesh(vertices, normals, colors, uvs, indices)
	if _bow != null:
		_bow.append_mesh(vertices, normals, colors, uvs, indices)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var sheet := ArrayMesh.new()
	sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_crown_mesh.mesh = sheet


func active_count() -> int:
	return _drops.size()
