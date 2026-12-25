extends SceneTree

const FollowCamera = preload("res://scripts/camera_follow.gd")
const WATER_CAMERA := {
	"distance_m": 4.5, "pitch_deg": 15.0, "fov_deg": 52.0,
	"follow_rate": 8.0, "transition_s": 0.25,
}
const STONE_CAMERA := {
	"distance_m": 6.0, "pitch_deg": 22.0, "fov_deg": 61.0,
	"follow_rate": 4.0, "transition_s": 0.5,
}
const TOLERANCE := 0.01

var _passed := true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var water := FormTarget.new()
	water.center = Vector3(7.0, 2.0, 3.0)
	root.add_child(water)
	var camera := FollowCamera.new()
	camera.shoulder_offset = 0.0
	camera.look_height = 0.0
	camera.offset = Vector3(1.0, 1.0, 4.0)
	var heading := camera.movement_basis()
	camera.follow_form(water, WATER_CAMERA)
	root.add_child(camera)
	await _run_for(0.1)
	var start_position := camera.global_position
	var start_orientation := camera.global_basis.get_rotation_quaternion()
	_check("tracks_body_center", absf(start_position.distance_to(water.center) - 4.5) < TOLERANCE)
	_check("initial_profile", is_equal_approx(camera.fov, 52.0) and is_equal_approx(camera.smooth, 8.0))
	_check("preserves_initial_heading", camera.movement_basis().is_equal_approx(heading))

	var stone := FormTarget.new()
	stone.center = water.center + Vector3(1.0, 0.1, 0.0)
	root.add_child(stone)
	water.free()
	camera.follow_form(stone, STONE_CAMERA)
	await physics_frame
	_check("no_switch_snap", camera.global_position.distance_to(start_position) < 0.15
		and camera.global_basis.get_rotation_quaternion().angle_to(start_orientation) < 0.05)
	await _run_for(0.2)
	_check("interpolated_profile", camera.fov > 52.0 and camera.fov < 61.0
		and camera.smooth > 4.0 and camera.smooth < 8.0)
	await _run_for(1.4)
	var orbit := camera.global_position - stone.center
	var pitch := rad_to_deg(atan2(orbit.y, Vector2(orbit.x, orbit.z).length()))
	_check("stone_distance_and_pitch", absf(orbit.length() - 6.0) < TOLERANCE
		and absf(pitch - 22.0) < TOLERANCE)
	_check("stone_fov_and_rate", is_equal_approx(camera.fov, 61.0) and is_equal_approx(camera.smooth, 4.0))
	_check("preserves_heading_on_switch", camera.movement_basis().is_equal_approx(heading))

	var moved_water := FormTarget.new()
	moved_water.center = stone.center
	root.add_child(moved_water)
	camera.follow_form(moved_water, WATER_CAMERA)
	await _run_for(0.1)
	camera.follow_form(stone, STONE_CAMERA)
	await _run_for(0.7)
	_check("rapid_switch_uses_latest_profile", is_equal_approx(camera.fov, 61.0)
		and is_equal_approx(camera.smooth, 4.0))
	await _landing(stone)
	quit(0 if _passed else 1)


func _landing(body: FormTarget) -> void:
	var camera := FollowCamera.new()
	camera.follow_form(body, WATER_CAMERA)
	root.add_child(camera)
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.SOLID_WORLD
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3, 0.32, 0.12)
	collider.shape = box
	wall.add_child(collider)
	wall.position = body.center + Vector3(0, 0.22, 0.82)
	root.add_child(wall)
	await _run_for(0.2)
	# This rail is below the elevated aim ray, but across the player's centre.
	var sight := PhysicsRayQueryParameters3D.create(camera.global_position, body.center, PhysicsLayers.WORLD)
	_check("rail_sightline", root.world_3d.direct_space_state.intersect_ray(sight).is_empty())
	box.size = Vector3(3, 4, 0.12)
	wall.position = body.center + Vector3.BACK * 0.7
	await _run_for(0.2)
	_check("landing_framing", camera.is_position_in_frustum(body.center)
			and camera.global_position.distance_to(body.center) > 1.1
			and camera.global_position.z < wall.position.z - 0.06)
	# The form only queries World. A camera-only wall must still limit the
	# full arm, even when the player can pass through it.
	wall.collision_layer = PhysicsLayers.CAMERA_BLOCKER
	wall.collision_mask = PhysicsLayers.NONE
	await _run_for(0.6)
	sight.from = body.center
	sight.to = body.center + camera.offset
	_check("camera_only_wall", root.world_3d.direct_space_state.intersect_ray(sight).is_empty()
			and camera.global_position.z < wall.position.z - 0.06)
	var start := camera.global_position
	wall.free()
	await physics_frame
	_check("wall_release", camera.global_position.distance_to(start) < 0.3)
	await _run_for(0.6)
	_check("restored_orbit", camera.global_position.distance_to(
			body.center + camera.offset + Vector3.RIGHT * camera.shoulder_offset) < TOLERANCE)
	camera.free()


func _run_for(seconds: float) -> void:
	for index in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _check(id: String, passed: bool) -> void:
	print("PASS_%s=%s" % [id, passed])
	_passed = _passed and passed


class FormTarget extends Node3D:
	var center := Vector3.ZERO

	func body_center() -> Vector3:
		return center

	func body_rid() -> RID:
		return RID()

	func body_collision_mask() -> int:
		return PhysicsLayers.WORLD
