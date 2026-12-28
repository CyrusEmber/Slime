extends "res://tests/batch_case.gd"

const WaterForm := preload("res://scripts/slime_forms/water.gd")
const Profiles := preload("res://scripts/slime_forms/profile.gd")

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	quit(1)


func _add_floor(center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.SOLID_WORLD
	body.position = center
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	root.add_child(body)
	return body


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _check(condition: bool, label: String) -> void:
	print("PASS_%s=%s" % [label, condition])
	_failed = _failed or not condition
