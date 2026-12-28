extends SceneTree

const FollowCamera = preload("res://scripts/camera/camera_follow.gd")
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
	var camera := FollowCamera.new(FollowCamera.Settings.new())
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
	# Longhouse exit. The position is already clear but the angular limit
	# still has a few degrees left to apply from the previous frame.
	camera.rotate_y(deg_to_rad(9.0))
	camera._settling_turn = true
	var lagged := camera.global_basis.get_rotation_quaternion()
	camera._place_camera(stone.center, 1.0 / 60.0)
	_check("doorway_settle", camera.global_position.distance_to(stone.center) > 3.5
			and rad_to_deg(lagged.angle_to(camera.global_basis.get_rotation_quaternion())) < 5.0
			and camera._settling_turn)
	for i in 5:
		camera._place_camera(stone.center, 1.0 / 60.0)
	_check("doorway_release", not camera._settling_turn)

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
	await _low_wall_view(stone)
	await _cave_exit(stone)
	await _downhill(stone)
	await _pounce_view(stone)
	await _framing(stone)
	await _vista_view(stone)
	await _camera_settings(stone)
	quit(0 if _passed else 1)


func _camera_settings(body: FormTarget) -> void:
	var live := FollowCamera.new()
	_check("project_camera_resource", live.tuning == preload("res://data/SlimeCamera.tres"))
	var settings := FollowCamera.Settings.new()
	settings.follow_percent = 150
	settings.opening_fov = 51
	settings.vista_arc = 60
	settings.vista_out = 2.0
	settings.vista_hold = 1.0
	settings.vista_return = 1.0
	var camera := FollowCamera.new(settings)
	camera.configure_play()
	camera.follow_form(body, WATER_CAMERA)
	root.add_child(camera)
	camera.make_current()
	await _run_for(0.1)
	_check("follow_multiplier", is_equal_approx(camera.smooth, 12.0))
	camera.frame_opening(body.center)
	_check("opening_override", is_equal_approx(camera.fov, 51.0))
	camera.reset_orbit()
	await _run_for(0.05)
	camera.start_vista()
	camera._place_camera(body.center, 2.5)
	_check("custom_vista_hold", is_equal_approx(absf(camera.vista.turn), deg_to_rad(60.0)))
	_check("independent_cameras", live.vista.arc == 0.0 and live.tuning != settings)
	camera._place_camera(body.center, 1.5)
	_check("custom_vista_end", camera.vista.arc == 0.0 and camera.vista.extra == 0.0)
	settings.vista_enabled = false
	camera.start_vista()
	_check("disabled_vista", camera.vista.arc == 0.0)
	camera.free()
	live.free()


func _cave_exit(body: FormTarget) -> void:
	var camera := FollowCamera.new(FollowCamera.Settings.new())
	camera.shoulder_offset = 0.0
	camera.look_height = 0.0
	camera.follow_form(body, WATER_CAMERA)
	camera._orbit_pitch = deg_to_rad(2.0) - camera._base_elevation()
	root.add_child(camera)
	var roof := StaticBody3D.new()
	roof.collision_layer = PhysicsLayers.CAMERA_BLOCKER
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 0.2, 1.0)
	collider.shape = box
	roof.add_child(collider)
	root.add_child(roof)
	var start := body.center
	roof.position = start + Vector3(0, 0.72, 1.6)
	await _run_for(0.15)
	# At the lip only the elevated warning sweep meets the roof.
	var nearest := INF
	for tick in 90:
		body.center = start + Vector3(0, 0.04 * sin(tick * PI / 10.0), -tick * 0.04)
		await physics_frame
		nearest = minf(nearest, camera.global_position.distance_to(body.center))
	_check("lip_preserves_distance", nearest > 4.4)
	body.center = start
	camera.reset_orbit()
	# A solid ceiling really cuts through the arm at this steeper pitch.
	# The full horizontal arm still fits below it.
	camera._orbit_pitch = deg_to_rad(15.0) - camera._base_elevation()
	roof.position = start + Vector3(0, 0.87, 2.2)
	box.size = Vector3(4, 0.2, 4.4)
	await _run_for(0.25)
	var eye := camera.global_position - start
	_check("lower_under_roof", eye.y > 0 and eye.y < 0.77 and absf(eye.length() - 4.5) < TOLERANCE)
	roof.position += Vector3.UP * 3.0
	await _run_for(0.2)
	eye = camera.global_position - start
	_check("restore_pitch", absf(rad_to_deg(asin(eye.normalized().y)) - 15.0) < 0.1)
	camera._orbit_pitch = deg_to_rad(2.0) - camera._base_elevation()
	box.size = Vector3(4, 4, 0.2)
	roof.position = start + Vector3.BACK * 2.4
	await _run_for(0.3)
	var blocked := camera.global_position.distance_to(start)
	roof.collision_layer = 0
	await _run_for(0.08)
	_check("short_gap_holds", blocked < 2.4 and absf(camera.global_position.distance_to(start) - blocked) < TOLERANCE)
	roof.collision_layer = PhysicsLayers.CAMERA_BLOCKER
	await _run_for(0.1)
	roof.free()
	await _run_for(0.6)
	_check("cave_recovers", absf(camera.global_position.distance_to(start) - 4.5) < TOLERANCE)
	camera.free()


func _framing(body: FormTarget) -> void:
	var camera := FollowCamera.new(FollowCamera.Settings.new())
	camera.configure_play()
	camera.follow_form(body, WATER_CAMERA)
	root.add_child(camera)
	camera.make_current()
	await _run_for(0.1)
	camera._orbit_pitch = deg_to_rad(30.0) - camera._base_elevation()
	for shift in [Vector2.ZERO, Vector2(0.01, 0), Vector2(0, 0.01), Vector2(0.55, 0)]:
		camera.shoulder_offset = shift.x
		camera.look_height = shift.y
		camera._place_camera(body.center, 1.0 / 60.0)
		var y := camera.unproject_position(body.center).y / root.get_visible_rect().size.y
		var expected := 0.5 if is_equal_approx(shift.x, 0.55) else 0.6
		_check("framing_%d_%d" % [roundi(shift.x * 100), roundi(shift.y * 100)], absf(y - expected) < 0.005)
	camera.free()


func _vista_charge(camera: FollowCamera, body: FormTarget) -> void:
	var motion := preload("res://data/SlimeMotion.tres")
	const DT := 1.0 / 60.0
	for profile in [motion.small, motion.standard, motion.large]:
		camera.start_vista()
		camera._place_camera(body.center, 8.1)
		var distance := camera.position.distance_to(body.center)
		var smooth := distance > 6.0
		Input.action_press("water_marble")
		for tick in range(1, ceili(profile.pounce_charge / DT) + 1):
			body.pounce = minf(1.0, tick * DT / profile.pounce_charge)
			camera._place_camera(body.center, DT)
			var next := camera.position.distance_to(body.center)
			smooth = smooth and next <= distance + 0.0001 and distance - next < 0.25
			distance = next
		Input.action_release("water_marble")
		body.pounce = 0.0
		var radius := camera.offset.length()
		var duration := str(roundi(profile.pounce_charge * 1000))
		_check("vista_full_" + duration, smooth and absf(distance - radius * 0.85) < TOLERANCE)
		for tick in 18:
			camera._place_camera(body.center, DT)
			var next := camera.position.distance_to(body.center)
			smooth = smooth and next >= distance - 0.0001 and next <= radius + 0.0001
			distance = next
		_check("vista_release_" + duration, smooth and absf(distance - radius) < TOLERANCE)
		camera.reset_orbit()
		camera._place_camera(body.center, DT)
	camera.start_vista()
	camera._place_camera(body.center, 8.1)
	camera.take_over_vista()
	body.pounce = 0.85
	camera._place_camera(body.center, DT)
	var remaining := camera.vista.extra
	body.pounce = 0.0
	camera._place_camera(body.center, DT)
	_check("vista_cancel_no_rebound", remaining > 0.0 and camera.vista.extra < remaining)
	camera.reset_orbit()
	camera._place_camera(body.center, DT)


func _vista_view(body: FormTarget) -> void:
	var camera := FollowCamera.new(FollowCamera.Settings.new())
	camera.shoulder_offset = 0.0
	camera.look_height = 0.0
	camera.follow_form(body, WATER_CAMERA)
	root.add_child(camera)
	camera.make_current()
	await _run_for(0.1)
	var start := camera.global_transform
	var heading := camera.movement_basis()
	camera.start_vista()
	camera._place_camera(body.center, 8.1)
	_check("vista_wide", camera.global_position.distance_to(body.center) > 6.0
			and camera.global_basis.z.dot(start.basis.z) < 0.0
			and camera.movement_basis().is_equal_approx(heading))
	var key := InputEventKey.new()
	key.keycode = KEY_F10
	key.pressed = true
	camera._input(key)
	_check("vista_ignores_hotkey", camera.vista.arc != 0.0 and camera.movement_basis().is_equal_approx(heading))
	camera._place_camera(body.center, 5.5)
	_check("vista_return", camera.global_transform.is_equal_approx(start) and camera.vista.arc == 0.0)
	_vista_charge(camera, body)
	camera.start_vista()
	camera._place_camera(body.center, 5.0)
	key.physical_keycode = KEY_W
	key.keycode = KEY_W
	camera._input(key)
	_check("vista_immediate_press", camera.vista.arc == 0.0)
	camera.reset_orbit()
	await _run_for(0.05)
	for action in ["move_forward", "jump", "water_marble"]:
		camera.start_vista()
		camera._place_camera(body.center, 5.0)
		var visible := camera.global_basis.z.slide(Vector3.UP).normalized()
		Input.action_press(action)
		await _run_for(0.05)
		Input.action_release(action)
		_check("vista_takeover_" + action, camera.vista.arc == 0.0
				and camera.movement_basis().z.dot(visible) > 0.999)
		camera.reset_orbit()
		await _run_for(0.05)
	var walls := StaticBody3D.new()
	walls.collision_layer = PhysicsLayers.CAMERA_BLOCKER
	walls.position = body.center
	root.add_child(walls)
	for side in [-1, 1]:
		var collider := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.2, 6.0, 10.0)
		collider.position = Vector3(side * 1.4, 0, 0)
		collider.shape = box
		walls.add_child(collider)
		await _run_for(0.05)
		camera.start_vista()
		if side == -1:
			_check("vista_open_side", camera.vista.arc > 0.0)
			camera.take_over_vista()
		else:
			_check("vista_blocked", camera.vista.arc == 0.0)
	walls.free()
	camera.free()


func _pounce_view(body: FormTarget) -> void:
	var tuning := FollowCamera.Settings.new()
	var camera := FollowCamera.new(tuning)
	camera.shoulder_offset = 0.0
	camera.look_height = 0.0
	camera.follow_form(body, WATER_CAMERA)
	root.add_child(camera)
	await _run_for(0.1)
	var radius := camera.offset.length()
	var heading := camera.movement_basis()
	body.pounce = 0.08
	await physics_frame
	_check("tap_keeps_view", absf(camera.position.distance_to(body.center) - radius) < TOLERANCE)
	body.pounce = 0.5
	await physics_frame
	var half := camera.position.distance_to(body.center)
	body.pounce = 1.0
	await _run_for(0.7)
	var loaded := camera.position.distance_to(body.center)
	_check("pounce_push", loaded < half and half < radius and absf(loaded - 0.85 * radius) < TOLERANCE)
	body.pounce = 0.0
	await _run_for(0.1)
	var releasing := camera.position.distance_to(body.center)
	_check("pounce_eases_out", releasing > loaded and releasing < radius)
	await _run_for(0.17)
	_check("pounce_restored", absf(camera.position.distance_to(body.center) - radius) < TOLERANCE
			and camera.movement_basis().is_equal_approx(heading) and is_equal_approx(camera.fov, 52.0))
	tuning.pounce_zoom_percent = 8
	tuning.pounce_release_ms = 400
	body.pounce = 1.0
	await physics_frame
	_check("custom_pounce_push", absf(camera.position.distance_to(body.center) - 0.92 * radius) < TOLERANCE)
	body.pounce = 0.0
	await _run_for(0.2)
	_check("custom_pullback", absf(camera.position.distance_to(body.center) - 0.96 * radius) < TOLERANCE)
	tuning.pounce_zoom_percent = 0
	body.pounce = 1.0
	await physics_frame
	_check("pounce_zoom_off", absf(camera.position.distance_to(body.center) - radius) < TOLERANCE)
	body.pounce = 0.0
	camera.free()


func _downhill(body: FormTarget) -> void:
	# A large blind lift would hit the roof, even though a full-length
	# sightline fits between the roof and the rising ground behind the body.
	var slope := StaticBody3D.new()
	slope.collision_layer = PhysicsLayers.SOLID_WORLD
	slope.position = Vector3(0, 6, 0)
	slope.rotation.x = -atan(0.32)
	var crest := StaticBody3D.new()
	crest.collision_layer = PhysicsLayers.SOLID_WORLD
	crest.position = slope.position
	for at in [Vector3(0, -0.5, -6), Vector3(0, 1.85, 0), Vector3(0, -0.5, 6)]:
		var collider := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(8, 1, 12)
		collider.shape = box
		collider.position = at
		if at.z > 0:
			crest.add_child(collider)
		else:
			slope.add_child(collider)
	root.add_child(slope)
	root.add_child(crest)
	body.center = slope.position + Vector3(0, 0.36, 0.6)
	var camera := FollowCamera.new(FollowCamera.Settings.new())
	camera.shoulder_offset = 0.0
	camera.look_height = 0.0
	camera.follow_form(body, WATER_CAMERA)
	root.add_child(camera)
	camera.arrive(body.center, body.center + Vector3.FORWARD)
	camera._orbit_pitch = deg_to_rad(5.0) - camera._base_elevation()
	await _run_for(0.5)
	var heading := camera.movement_basis()
	var closest := INF
	var peak := 0.0
	var visible := true
	var sight := PhysicsRayQueryParameters3D.new()
	sight.collision_mask = PhysicsLayers.CAMERA_BLOCKER
	for tick in range(-20, 180):
		var previous := camera.global_basis.z
		var z := -tick * 0.03
		body.center = slope.position + Vector3(0, minf(0.0, z) * 0.32, z)
		body.center.y += 0.36 + 0.04 * sin(tick * TAU / 20.0)
		await physics_frame
		var eye := camera.global_position
		closest = minf(closest, eye.distance_to(body.center))
		peak = maxf(peak, rad_to_deg(previous.angle_to(camera.global_basis.z)))
		sight.from = eye
		for height in [-0.16, 0.0, 0.16]:
			sight.to = body.center + Vector3.UP * height
			visible = visible and camera.is_position_in_frustum(sight.to) \
					and root.world_3d.direct_space_state.intersect_ray(sight).is_empty()
	print("downhill closest=", closest, " peak_deg=", peak)
	_check("downhill_framing", visible and closest > 4.0)
	_check("downhill_steady", peak < 1.0 and heading.is_equal_approx(camera.movement_basis()))
	slope.rotation.x = 0.0
	body.center = slope.position + Vector3(0, 0.36, -3)
	await _run_for(0.8)
	_check("downhill_release", absf(camera.rotation_degrees.x + 5.0) < 0.1)
	slope.get_child(1).free()
	camera.critically_damped = true
	camera._orbit_pitch = deg_to_rad(28.8) - camera._base_elevation()
	await _run_for(0.8)
	var screen_y := camera.unproject_position(body.center).y / root.get_visible_rect().size.y
	_check("exploration_framing", screen_y > 0.58 and screen_y < 0.62)
	var rest := camera.global_position
	var bob := 0.0
	for tick in 120:
		body.center.y = slope.position.y + 0.36 + 0.06 * sin(tick * TAU / 20.0)
		await physics_frame
		bob = maxf(bob, absf(camera.global_position.y - rest.y))
	print("flat bob_m=", bob, " screen_y=", screen_y)
	_check("flat_bob", bob < 0.007)
	crest.free()
	slope.free()
	camera.free()


func _low_wall_view(body: FormTarget) -> void:
	var camera := FollowCamera.new(FollowCamera.Settings.new())
	camera.shoulder_offset = 0.0
	camera.look_height = 0.0
	camera.follow_form(body, WATER_CAMERA)
	root.add_child(camera)
	camera.arrive(body.center, body.center + Vector3.FORWARD)
	camera._orbit_pitch = deg_to_rad(5.0) - camera._base_elevation()
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.SOLID_WORLD
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 4, 0.12)
	collider.shape = box
	wall.add_child(collider)
	wall.position = body.center + Vector3.BACK * 1.48
	root.add_child(wall)
	await _run_for(0.6)
	var arm := camera.global_position - body.center
	var pitch := rad_to_deg(asin(arm.normalized().y))
	print("low wall pitch=", pitch, " distance=", arm.length())
	_check("low_wall_view", absf(pitch - 5.0) <= 5.0 + TOLERANCE
			and arm.length() >= camera.Obstruction.BODY_CLEARANCE
			and arm.length() < camera.CLOSE_DISTANCE and arm.z < 1.42
			and camera.is_position_in_frustum(body.center))
	# A single mouse movement exceeds both the angular and linear budgets.
	# The wall still allows this direction at the current distance.
	camera._orbit_yaw -= deg_to_rad(20.0)
	camera._orbit_pitch += deg_to_rad(12.0)
	await physics_frame
	var direction := camera.movement_basis().z.rotated(camera.movement_basis().x, deg_to_rad(-17.0))
	arm = camera.global_position - body.center
	_check("manual_wall_turn", arm.angle_to(direction) < TOLERANCE
			and camera.global_basis.z.angle_to(direction) < TOLERANCE and arm.z < 1.42)
	wall.free()
	camera.free()


func _landing(body: FormTarget) -> void:
	var camera := FollowCamera.new(FollowCamera.Settings.new())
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
	var pounce := 0.0

	func pounce_charge_fraction() -> float:
		return pounce

	func body_center() -> Vector3:
		return center

	func body_rid() -> RID:
		return RID()

	func body_collision_mask() -> int:
		return PhysicsLayers.WORLD
