@tool
extends RigidBody3D

## The same physics body and item identity survive every transfer.
enum State { ATTACHED, LOOSE, CARRIED, CACHED, STORED, EATEN }
var state := State.ATTACHED
var ripe := false
var carrier: Node3D
var protected_item := false


func _init() -> void:
	freeze = true
	mass = 0.06
	collision_layer = 0
	var shape := SphereShape3D.new()
	shape.radius = 0.087
	var node := CollisionShape3D.new()
	node.shape = shape
	add_child(node)


func detach() -> bool:
	if state != State.ATTACHED or not ripe:
		return false
	_loose()
	return true


func _loose() -> void:
	state = State.LOOSE
	carrier = null
	collision_layer = 2
	freeze = false
	sleeping = false


func take(actor: Node3D) -> bool:
	if state != State.LOOSE or protected_item or actor.global_position.distance_to(global_position) > 0.65:
		return false
	state = State.CARRIED
	carrier = actor
	freeze = true
	collision_layer = 0
	return true


func release(actor: Node3D, soil := Vector3.INF) -> bool:
	if state != State.CARRIED or actor != carrier:
		return false
	if not soil.is_finite():
		_loose()
	else:
		state = State.CACHED
		carrier = null
		global_position = soil + Vector3.DOWN * 0.045
		collision_layer = 2
	return true


func uncover(at: Vector3) -> bool:
	if state != State.CACHED or global_position.distance_to(at) > 0.55:
		return false
	global_position += Vector3.UP * 0.16
	_loose()
	return true
