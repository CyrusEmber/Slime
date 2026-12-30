extends Node3D

const Pose := preload("res://scripts/environment/meadow_pose.gd")
const Motion := preload("res://scripts/ai/action_motion.gd")
const LEAF := Color("70a950")

var _rabbit: Pose
var _cache := Node3D.new()
var _burrow: Vector3
var _head_turn := 0.0


func setup(burrow: Vector3, leaf: Vector3, recipe: Dictionary) -> void:
	_oval(self, burrow, Vector3(0.55, 0.11, 0.48), Color("93664b"))
	_oval(self, burrow + Vector3.UP * 0.06, Vector3(0.39, 0.08, 0.32), Color("49372c"))
	_burrow = burrow
	add_child(_cache)
	_cache.position = leaf
	for side in [-1, 1]:
		var blade := _oval(_cache, Vector3(0.14 * side, 0.055, 0), Vector3(0.32, 0.05, 0.26), LEAF)
		blade.rotation.z = 0.24 * side
	_cache.hide()
	mount_rabbit(recipe)


func mount_rabbit(recipe: Dictionary) -> void:
	_rabbit = Pose.new()
	add_child(_rabbit)
	_rabbit.assemble("rabbit", recipe, hash(_burrow))
	hide_rabbit()


func release_rabbit() -> void:
	_rabbit.free()
	_rabbit = null


func hide_rabbit() -> void:
	_head_turn = 0.0
	_rabbit.position = _burrow
	_rabbit.hide()


func refresh(at: Vector3, eating: bool, adult: bool, delta: float, motion: Motion, peek: float,
		visitor := Vector3.INF, update_pose := true) -> void:
	_cache.visible = adult
	if not _rabbit:
		return
	if at == _burrow and peek <= 0.0:
		hide_rabbit()
		return
	var previous := _rabbit.position
	previous.y = at.y
	var distance := previous.distance_to(at)
	var yaw_step := angle_difference(_rabbit.rotation.y, motion.heading) if _rabbit.visible else 0.0
	_rabbit.show()
	_rabbit.position = at
	_rabbit.rotation.y = motion.heading
	if not update_pose:
		return
	var alert := motion.phase == Motion.Phase.PREPARE or peek > 0.0
	_rabbit.hop(delta, distance, eating, &"observe" if alert else &"move")
	_rabbit.finish_step(delta, previous, at, yaw_step, Vector3.ZERO, motion.heading, 0.0, Callable())
	var turn := 0.0
	if peek > 0.0:
		_rabbit.position.y -= 0.98 * (1.0 - smoothstep(0.0, 1.0, peek))
		turn = 0.62 * sin(peek * TAU)
	elif motion.action in [&"flee", &"return"]:
		var offset := _burrow - at
		var bearing := atan2(offset.x, offset.z)
		turn = clampf(angle_difference(motion.heading, bearing), -0.7, 0.7)
		_rabbit.position.y -= 0.84 * (1.0 - smoothstep(0.0, 0.38, offset.length()))
		if alert:
			_rabbit.position.y -= 0.05 * sin(motion.progress() * PI)
	elif not eating and visitor.is_finite():
		var bearing := atan2(visitor.x - at.x, visitor.z - at.z)
		turn = clampf(angle_difference(motion.heading, bearing), -0.7, 0.7)
	_head_turn = move_toward(_head_turn, turn, delta * 10.0)
	_rabbit.parts.head.rotation.y = _head_turn


func _oval(host: Node3D, at: Vector3, radii: Vector3, tint: Color) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radial_segments = 12
	shape.rings = 6
	var surface := StandardMaterial3D.new()
	surface.albedo_color = tint
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.material_override = surface
	preload("res://scripts/environment/survival_finish.gd").paint(part,
			"herb" if tint == LEAF else "outpost_masonry", tint)
	part.scale = radii * 2.0
	part.position = at
	host.add_child(part)
	return part
