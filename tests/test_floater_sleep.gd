extends SceneTree

const Water := preload("res://scripts/environment/rigid_water_body.gd")
const STEP := 1.0 / 60.0
var passed := true


class Preview extends RefCounted:
	const FAR_SECONDS := 0.2
	const Visibility := preload("res://scripts/environment/water_visibility.gd")
	var ready := true
	var floating := {"_Probes": [{"_Weight": 1.0, "_Position": Vector3.ZERO}], "_BuoyancyForceStrength": 6.0,
			"_MaximumBuoyancyForce": 1.0e6, "_Drag": {"x": 3.0, "y": 3.0, "z": 3.0}}
	var tuning := {"lift": {"model": 0}}

	func mark_local(_body: Node, _period: float) -> void:
		pass


class Sea extends Node:
	var crest_preview := Preview.new()
	var height := 0.0
	var current := Vector3.ZERO
	var samples := 0
	var presentation_interval := 1

	func sample(_body: Node, _at: Vector2, _radius: float) -> Dictionary:
		samples += 1
		return {"valid": true, "height": height, "surface_velocity": current, "tick": Engine.get_physics_frames()}

	func buoyancy_period(_body: Node, _sample: Dictionary, _size: Vector3) -> float:
		return 1.0 / 30.0


class Field extends Node:
	var sea := Sea.new()
	var level := 0.0

	func submit_body() -> void:
		pass


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	passed = passed and ok


func _ball(at: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	var collider := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.1
	collider.shape = sphere
	body.add_child(collider)
	body.position = at
	root.add_child(body)
	return body


func _run() -> void:
	var body := _ball(Vector3.ZERO)
	var motion := Water.new()
	motion.passive = true
	motion.configure(body, body.get_child(0), {}, 0.5, 8.5, null)
	motion.step(STEP)
	for tick in 180:
		await physics_frame
		motion.step(STEP)
	_check("flat_rest", body.sleeping)
	var striker := _ball(Vector3.LEFT * 0.6)
	striker.gravity_scale = 0.0
	striker.linear_velocity = Vector3.RIGHT * 2.0
	for tick in 24:
		await physics_frame
		motion.step(STEP)
	_check("collision_wakes", not body.sleeping and body.position.x > 0.05)
	striker.free()
	body.free()
	var field := Field.new()
	field.add_child(field.sea)
	root.add_child(field)
	for event in ["wave", "flow", "ebb"]:
		body = _ball(Vector3.DOWN * 0.1)
		field.sea.height = 0.0
		field.sea.current = Vector3.ZERO
		motion = Water.new()
		motion.passive = true
		motion.configure(body, body.get_child(0), {}, 0.5, 8.5, field)
		motion._crest._last_position = body.position
		motion.step(STEP)
		for tick in 120:
			await physics_frame
			motion.step(STEP)
		_check(event + "_rest", body.sleeping)
		var queries := field.sea.samples
		match event:
			"wave": field.sea.height = 0.02
			"flow": field.sea.current = Vector3.RIGHT
			"ebb": field.sea.height = -0.3
		await physics_frame
		motion.step(STEP)
		_check(event + "_wake", not body.sleeping and field.sea.samples > queries)
		await physics_frame
		var axis := Vector3.RIGHT if event == "flow" else (Vector3.DOWN if event == "ebb" else Vector3.UP)
		_check(event + "_response", body.linear_velocity.dot(axis) > 0.0)
		body.free()
	field.free()
	quit(0 if passed else 1)
