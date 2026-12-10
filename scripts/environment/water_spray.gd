extends RefCounted

## Transient crown sheets and ballistic droplets. All droplets share one mesh.
const Crown := preload("res://scripts/environment/water_crown.gd")
const MAX_DROPS := 96
const GRAVITY := 9.81
const MAX_AGE := 0.55
const LARGE_RELEASE := 0.065
const SMALL_RELEASE := 0.110

class Drop:
	var position: Vector3
	var velocity: Vector3
	var diameter: float
	var age := 0.0

	func _init(at: Vector3, motion: Vector3, size: float) -> void:
		position = at
		velocity = motion
		diameter = size


var _drops: Array[Drop] = []
var _crowns: Array[Crown] = []
var _rng := RandomNumberGenerator.new()
var _mesh: MultiMesh
var _crown_mesh: MeshInstance3D
var _level := 0.0


func _init() -> void:
	_rng.seed = 6379


func bind(parent: Node) -> void:
	var droplet := SphereMesh.new()
	droplet.radial_segments = 8
	droplet.rings = 4
	var water := StandardMaterial3D.new()
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.albedo_color = Color(0.79, 0.89, 0.92, 0.49)
	water.roughness = 0.20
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

	var sheet := StandardMaterial3D.new()
	sheet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sheet.cull_mode = BaseMaterial3D.CULL_DISABLED
	sheet.vertex_color_use_as_albedo = true
	sheet.albedo_color = Color(0.54, 0.76, 0.78, 0.77)
	sheet.roughness = 0.19
	sheet.metallic_specular = 0.58
	sheet.render_priority = 1
	_crown_mesh = MeshInstance3D.new()
	_crown_mesh.name = "SplashCrown"
	_crown_mesh.material_override = sheet
	_crown_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(_crown_mesh)


func crossing(
		at: Vector2, radius: float, speed: float, motion: Vector2,
		level: float, leaving: bool) -> void:
	_level = level
	_crowns.append(Crown.new(at, radius, speed, motion, level, leaving))


func _release(crown: Crown, large: bool) -> void:
	var strength := crown.strength
	var count := roundi(lerpf(2.0, 6.0, strength) if large else lerpf(8.0, 20.0, strength))
	var size_range := Vector2(0.039, 0.058) if large else Vector2(0.016, 0.028)
	var lift_range := Vector2(0.80, 1.22) if large else Vector2(0.55, 1.03)
	for i in count:
		if _drops.size() >= MAX_DROPS:
			break
		var lobe := floori(float(i * Crown.LOBES) / count)
		var side := _rng.randf_range(-0.2, 0.2) if large else _rng.randf_range(-0.55, 0.55)
		var direction := crown.direction(lobe, side)
		var start := crown.point(lobe, side, 0.88)
		var outward := _rng.randf_range(0.63, 1.23) * (0.75 + strength * 0.52)
		var motion := direction * outward + crown.bias * 0.85
		var lift := _rng.randf_range(lift_range.x, lift_range.y) * (0.88 + strength * 0.21)
		lift *= 1.0 + 0.38 * direction.dot(crown.bias)
		if crown.leaving:
			motion -= direction * outward * 0.40
			lift += 0.13
		var velocity := Vector3(motion.x, lift, motion.y)
		_drops.append(Drop.new(start, velocity, _rng.randf_range(size_range.x, size_range.y)))


func sides(at: Vector2, radius: float, motion: Vector2, level: float) -> void:
	_level = level
	var forward := motion.normalized()
	var right := Vector2(-forward.y, forward.x)
	for sign_value in [-1.0, 1.0]:
		var side: Vector2 = right * sign_value
		for i in 3:
			var start := at + side * (radius * 0.78) + forward * _rng.randf_range(-0.23, 0.13)
			var velocity := side * _rng.randf_range(0.7, 1.4) + motion * 0.35
			_add(start, velocity, _rng.randf_range(0.6, 1.45), _rng.randf_range(0.014, 0.027))


func advance(delta: float) -> void:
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
		if before < LARGE_RELEASE and crown.age >= LARGE_RELEASE:
			_release(crown, true)
		if before < SMALL_RELEASE and crown.age >= SMALL_RELEASE:
			_release(crown, false)
		if crown.age >= Crown.LIFETIME:
			_crowns.remove_at(i)


func draw() -> void:
	if _mesh == null:
		return
	_draw_crowns()
	for i in _drops.size():
		var drop := _drops[i]
		var size := drop.diameter * smoothstep(0.0, 0.055, drop.position.y - _level)
		var direction := drop.velocity.normalized()
		var axis := Vector3.FORWARD if absf(direction.y) > 0.9 else Vector3.UP
		var right := direction.cross(axis).normalized()
		var cross_axis := right.cross(direction)
		var stretch := size * (1.25 + 0.65 * clampf(drop.velocity.length() / 2.0, 0.0, 1.0))
		var shape := Basis(right * size, direction * stretch, cross_axis * size)
		_mesh.set_instance_transform(i, Transform3D(shape, drop.position))
	_mesh.visible_instance_count = _drops.size()


func _draw_crowns() -> void:
	if _crowns.is_empty():
		_crown_mesh.mesh = null
		return
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for crown in _crowns:
		crown.append_mesh(vertices, normals, colors, indices)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var sheet := ArrayMesh.new()
	sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_crown_mesh.mesh = sheet


func active_count() -> int:
	return _drops.size()


func _add(at: Vector2, motion: Vector2, lift: float, diameter: float) -> void:
	if _drops.size() >= MAX_DROPS:
		return
	_drops.append(Drop.new(
			Vector3(at.x, _level + 0.018, at.y), Vector3(motion.x, lift, motion.y), diameter))
