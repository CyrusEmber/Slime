extends "res://tests/batch_case.gd"

const Course := preload("res://scripts/gen/phase_one.gd")
const Resources := preload("res://scripts/slime_forms/resources.gd")
const StoneCore := preload("res://scripts/slime_forms/stone_core.gd")

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var course := Course.new()
	course.with_view = false
	course.slot_fixture = true
	root.add_child(course)
	var state := course.player_state
	var resources := Resources.new()
	course.add_child(resources)
	resources.setup(state, {})
	state.spawn("stone", Vector3(0.0, 10.5, 6.0))
	state.body.rotation.z = 0.4
	var rebuilt := false
	for tick in 150:
		await physics_frame
		if state.volume_ratio < 1.0:
			rebuilt = true
			break
	_check(rebuilt, "landing_resizes_stone")
	var core := state.body.get_node("StoneCore") as StoneCore
	var motion := core.capture_state()
	var radius: float = state.body.body_extent(Vector3.UP)
	var armor := state.body.get_node("StoneArmor") as Node3D
	_check(motion.impact_elapsed_s >= 0.0 and motion.impact_compression > 0.0,
			"landing_rebound_survives_body_rebuild")
	_check(is_equal_approx(armor.scale.x, radius) and is_equal_approx(state.body.rotation.z, 0.4),
			"visual_uses_new_radius_and_previous_orientation")
	print("stone_visual_radius_m=%.3f impact_compression=%.3f volume=%.3f" %
			[radius, motion.impact_compression, state.volume_ratio])
	await _check_moving_impact(state)
	_case_done(1 if _failed else 0)


func _check_moving_impact(state: Node3D) -> void:
	state.spawn("stone", Vector3(0.0, 0.52, 6.0))
	for tick in 25:
		await physics_frame
	var striker := RigidBody3D.new()
	striker.position = state.body.body_center() + Vector3.RIGHT * 1.6
	striker.gravity_scale = 0.0
	striker.collision_mask = state.body.collision_layer
	striker.linear_velocity = Vector3.LEFT * 8.0
	var collision := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.20
	collision.shape = sphere
	striker.add_child(collision)
	root.add_child(striker)
	var core := state.body.get_node("StoneCore") as StoneCore
	var rebounded := false
	for tick in 30:
		await physics_frame
		var motion := core.capture_state()
		if motion.impact_elapsed_s >= 0.0:
			rebounded = motion.impact_axis.x < -0.85 and motion.impact_compression > 0.06
			break
	_check(rebounded, "moving_collider_rebounds_idle_stone")


func _check(passed: bool, label: String) -> void:
	print("PASS_", label, "=", passed)
	_failed = _failed or not passed
