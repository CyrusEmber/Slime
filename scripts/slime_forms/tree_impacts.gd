extends Node

## Sample after the solver and before ordinary wall audio. No per-tree update.
signal struck(point: Vector3, strength: float)

const MIN_SPEED := 1.85
const HEAVY_SPEED := 3.5
const RECOVERY := 60.0
const FLAT := Vector3(1, 0, 1)
var _course: Node3D
var _previous := Vector3.ZERO
var _clock := 0.0
var _next_hit := 0.0
var _ready_at := {}
var _origin := Vector2.ZERO
var _push := Vector2.ZERO
var _age := 1.0
var _materials: Array[ShaderMaterial] = []


func _ready() -> void:
	_course = get_parent()
	process_physics_priority = 9
	_course.player_state.form_changed.connect(_reset_motion)


func _reset_motion(_id: String, _body: Node3D) -> void:
	_previous = Vector3.ZERO


func remaining() -> Dictionary:
	var result := {}
	for key in _ready_at:
		if _ready_at[key] > _clock:
			result[key] = _ready_at[key] - _clock
	return result


func restore(saved: Dictionary) -> void:
	_ready_at.clear()
	for key in saved:
		_ready_at[key] = _clock + minf(saved[key], RECOVERY)


func _physics_process(delta: float) -> void:
	_clock += delta
	if _age < 0.9:
		_age += delta
		_bend(sin(19.0 * _age) * exp(-4.8 * _age) if _age < 0.9 else 0.0)
	var player: Node = _course.player_state
	if player.form_id != "primitive":
		return
	var body: Node3D = player.body
	var velocity: Vector3 = body.body_velocity() * FLAT
	var incoming := _previous
	_previous = velocity
	if _clock < _next_hit or incoming.length_squared() < MIN_SPEED * MIN_SPEED:
		return
	var direction := incoming.normalized()
	if (incoming - velocity).dot(direction) < 0.18:
		return
	var center: Vector3 = body.body_center()
	var reach: float = body.body_extent(direction)
	var space := body.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(center, center + direction * (reach + 0.065),
			body.body_collision_mask(), [body.body_rid()])
	# The centre line can miss a fluted trunk while the compressed flank touches.
	var side := direction.cross(Vector3.UP) * reach * 0.44
	for shift: Vector3 in [Vector3.ZERO, side, -side]:
		ray.from = center + shift
		ray.to = ray.from + direction * (reach + 0.065 - (0.0 if shift.is_zero_approx() else reach * 0.10))
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			continue
		var tree := hit.collider as StaticBody3D
		if not tree or not tree.get_parent().has_meta(&"trunk_contacts"):
			if shift.is_zero_approx():
				return
			continue
		# Use the trunk axis rather than the normal of an individual bark triangle.
		var axis := ((tree.global_position - center) * FLAT).normalized()
		var speed := incoming.dot(axis)
		if speed < MIN_SPEED or axis.dot(direction) < 0.68 or (incoming - velocity).dot(axis) < 0.15:
			continue
		var mass: float = body.get_node("Slime").total_mass
		var ratio: float = mass / player.profiles.primitive.body.mass_kg
		_strike(tree, hit.position, axis, speed, ratio)
		return


func _strike(tree: Node3D, point: Vector3, axis: Vector3, speed: float, mass_ratio: float) -> void:
	var strength := smoothstep(1.3, 4.1, speed * sqrt(mass_ratio))
	_next_hit = _clock + 0.36
	_course.resources.feedback.show_impact(&"pounce", point, axis, 1.4 * strength, strength * 0.68)
	_course.camera.shake.shake(axis, 0.28 * strength)
	struck.emit(point, 0.35 + strength * 0.65)
	var root := tree.global_position
	_origin = Vector2(root.x, root.z)
	_push = Vector2(axis.x, axis.z) * (0.10 + 0.23 * strength)
	_age = 0.0
	if _materials.is_empty() and RenderingServer.get_rendering_device():
		var library: RefCounted = _course.get_parent()._material_library
		for id in ["beach_bark", "beach_frond"]:
			_materials.append(library.get_material(id))
	if RenderingServer.get_rendering_device():
		var leaves := preload("res://scripts/slime_forms/loose_leaves.gd").new()
		add_child(leaves)
		leaves.scatter(point, axis, strength)
	var key := "%.3f/%.3f" % [root.x, root.z]
	if _ready_at.get(key, 0.0) > _clock:
		return
	for old in _ready_at.keys():
		if _ready_at[old] <= _clock:
			_ready_at.erase(old)
	_ready_at[key] = _clock + RECOVERY
	var side := axis.cross(Vector3.UP)
	for i in (2 if speed >= HEAVY_SPEED else 1):
		var sign_x := 1.0 if i == 0 else -1.0
		var start := point - axis * 0.36 + side * 0.24 * sign_x + Vector3.UP * (1.15 + 0.32 * i)
		var item: RigidBody3D = _course.resources.add_item("wood", start)
		item.linear_velocity = side * sign_x * (0.54 + strength * 0.45) - axis * 0.68 + Vector3.UP * 0.45
		item.angular_velocity = Vector3(1.2, sign_x * 3.1, 0.7)


func _bend(amount: float) -> void:
	var bend := Vector4(_origin.x, _origin.y, _push.x * amount, _push.y * amount)
	for material in _materials:
		material.set_shader_parameter("tree_strike", bend)


func _exit_tree() -> void:
	_bend(0.0)
