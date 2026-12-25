extends Node

## Magnitude is damage for attacks and charge fraction for counters.
signal hit(kind: StringName, source: Node3D, target: Node3D, point: Vector3, direction: Vector3, magnitude: float)

const COUNTER_TICKS := 4
const ImpactBurst := preload("res://scripts/slime_forms/impact_burst.gd")

var _pending := {}
var _held := {}
var _primitive: Node3D
var _surface_impact: ImpactBurst


func _ready() -> void:
	# Commit together after both controllers have finished the contact tick.
	process_physics_priority = 100


func report(kind: StringName, source: Node3D, target: Node3D, point: Vector3, direction: Vector3,
		magnitude: float, pounce_charge := 0.0) -> void:
	var ticks := 0
	match kind:
		&"pounce":
			ticks = clampi(1 + ceili(magnitude), 2, 4)
		&"counter":
			ticks = COUNTER_TICKS
	if ticks > 0:
		for body in [source, target]:
			_pending[body] = maxi(_pending.get(body, 0), ticks)
	if kind in [&"pounce", &"counter", &"arrow_counter"]:
		show_impact(kind, point, direction, magnitude, pounce_charge)
	hit.emit(kind, source, target, point, direction, magnitude)


func bind_body(id: String, body: Node3D) -> void:
	_primitive = body if id == "primitive" else null
	# A damage resize replaces the material while the same hit is still visible.
	if not _primitive:
		clear_surface()
	elif is_instance_valid(_surface_impact):
		_surface_impact.bind_body(_primitive)


func clear_surface() -> void:
	if is_instance_valid(_surface_impact):
		_surface_impact.bind_body(null)
	_surface_impact = null


## Incoming attacks have their own sound and never request hit stop or camera shake.
func show_impact(kind: StringName, point: Vector3, direction: Vector3, magnitude: float,
		pounce_charge := 0.0) -> void:
	if magnitude <= 0.0 or direction.is_zero_approx():
		return
	var burst := ImpactBurst.new(kind)
	add_child(burst)
	if _primitive:
		clear_surface()
		_surface_impact = burst
	burst.start(point, direction.normalized(), magnitude, _primitive, pounce_charge)


func is_stopped(body: Node3D) -> bool:
	return _held.has(body)


func _physics_process(_delta: float) -> void:
	if _pending.is_empty() and _held.is_empty():
		return
	for body in _held.keys():
		if not is_instance_valid(body):
			_held.erase(body)
			continue
		_held[body].left -= 1
		if _held[body].left <= 0 and not _pending.has(body):
			_resume(body)
			_held.erase(body)
	for body in _pending:
		if not is_instance_valid(body) or not body.is_inside_tree():
			continue
		if not _held.has(body):
			_held[body] = {left = 0, mode = body.process_mode, physics = body.is_physics_processing()}
			if body is SoftBody3D:
				body.set_physics_process(false)
			else:
				body.process_mode = Node.PROCESS_MODE_DISABLED
		_held[body].left = maxi(_held[body].left, _pending[body])
	_pending.clear()
	for body in _held:
		if body is SoftBody3D:
			PhysicsServer3D.soft_body_set_state(body.get_physics_rid(), PhysicsServer3D.BODY_STATE_SLEEPING, true)


func _resume(body: Node3D) -> void:
	if body is SoftBody3D:
		if body.is_inside_tree():
			PhysicsServer3D.soft_body_set_state(body.get_physics_rid(), PhysicsServer3D.BODY_STATE_SLEEPING, false)
		body.set_physics_process(_held[body].physics)
	else:
		body.process_mode = _held[body].mode


func _exit_tree() -> void:
	for body in _held:
		if is_instance_valid(body):
			_resume(body)
	_held.clear()
	_pending.clear()
