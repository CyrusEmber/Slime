extends "res://tests/test_phase_three.gd"

const Cap := preload("res://scripts/slime_forms/practice_cap.gd")
const Target := preload("res://scripts/slime_forms/impact_target.gd")


func _pounce_button(pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = &"water_marble"
	event.pressed = pressed
	root.push_input(event, true)


func _check_damage(cap: Target, guard: Target) -> void:
	var n := Vector3.BACK
	var base := guard.impact_damage(1.0, 4.0, n)
	_check("damage_energy", is_equal_approx(base, 40.0 / 21.0))
	_check("damage_mass", guard.impact_damage(2.0, 4.0, n) > base and cap.impact_damage(1.0, 4.0, n) < base)
	_check("damage_speed_squared", is_equal_approx(guard.impact_damage(1.0, 8.0, n), 4.0 * base))
	var below := guard.impact_damage(1.0, 3.99, n)
	var above := guard.impact_damage(1.0, 4.01, n)
	_check("no_damage_tier", below < base and base < above and above - below < 0.03)
	_check("slow_contact", guard.impact_damage(1.0, 0.99, n) == 0.0)
	var incoming := Vector3.FORWARD * 4.0
	guard.walk_velocity = n
	var head_on := guard.impact_damage(1.0, guard.closing_speed(incoming, n), n)
	guard.walk_velocity = -n
	var chase := guard.impact_damage(1.0, guard.closing_speed(incoming, n), n)
	guard.walk_velocity = Vector3.ZERO
	_check("damage_relative", is_equal_approx(head_on / chase, 25.0 / 9.0))
	_check("damage_glancing", guard.closing_speed(Vector3.RIGHT * 6.0, n) == 0.0)


func _slide(guard: Target, mass: float, speed: float, walking: float) -> float:
	var origin := guard.global_position
	guard.walk_velocity = Vector3.BACK * walking
	var closing := guard.closing_speed(Vector3.FORWARD * speed, Vector3.BACK)
	var impulse := guard.exchange_impulse(mass, closing, Vector3.BACK)
	var after := -speed + impulse.z / mass
	var momentum := mass * after + guard.mass_kg * guard.recoil.z
	_check("momentum", is_equal_approx(momentum, guard.mass_kg * walking - mass * speed))
	_check("separation_speed", is_equal_approx(after - guard.recoil.z, 0.65 * closing))
	await _ticks(55)
	var distance := origin.z - guard.global_position.z
	_check("slide_stops", guard.recoil.is_zero_approx())
	guard.global_position = origin
	return distance


func _run() -> void:
	var tuning := preload("res://data/SlimeCamera.tres")
	var saved_zoom := tuning.pounce_zoom_percent
	var saved_release := tuning.pounce_release_ms
	tuning.pounce_zoom_percent = 15
	tuning.pounce_release_ms = 250
	var entry := _start_at_den()
	await _ticks(5)
	var route: Node3D = entry.get_node("Islet").course
	route.camera.set_process_input(false)
	var state: Node3D = route.player_state
	var launches := []
	var record := func(node: Node):
		if node.get_meta(&"cue", "") == "pounce":
			launches.append(node)
	route.get_node("WaterCombat").child_entered_tree.connect(record)
	var camp := route.get_node("Outpost")
	# Hold the patrol at its route start to isolate player contact from club attacks.
	camp.set_physics_process(false)
	var targets := route.get_node("WaterCombat").get_children().filter(func(n): return n is Cap)
	var cap: Area3D = targets.front()
	var anchor := cap.global_position
	route.camera.reset_orbit()
	var start := cap.global_position + Vector3(0, 0.54, 2.4)
	state.spawn("primitive", start)
	await _ticks(55)
	var origin: Vector3 = state.body.body_center()
	await _key(KEY_TAB)
	_pounce_button(true)
	_pounce_button(false)
	await _key(KEY_TAB)
	await _ticks(25)
	_check("pounce_menu_blocked", absf(state.body.body_center().z - origin.z) < 0.05)
	_check("blocked_silent", launches.is_empty())
	_pounce_button(true)
	await _ticks(2)
	_pounce_button(false)
	await _ticks(60)
	var tap: float = origin.z - state.body.body_center().z
	_check("pounce_tap", tap > 0.5 and tap < 1.5 and cap.health == 4)
	_check("tap_sound", launches.size() == 1)

	state.spawn("primitive", start)
	await _ticks(55)
	var rest_distance: float = route.camera.global_position.distance_to(route.camera._follow_center)
	_pounce_button(true)
	await _ticks(42)
	_check("pounce_loaded", state.body.body_center().y < origin.y - 0.06 and cap.health == 4)
	var radius: float = route.camera.offset.length()
	var loaded_distance: float = route.camera.global_position.distance_to(route.camera._follow_center)
	_check("pounce_camera_clearance", is_equal_approx(state.body.pounce_charge_fraction(), 1.0)
			and absf(loaded_distance - minf(rest_distance, radius * 0.85)) < 0.03)
	_check("no_early_launch", launches.size() == 1)
	var loaded_body: SoftBody3D = state.body.get_node("Slime")
	var standing_yield: float = loaded_body._ground_yield
	_pounce_button(false)
	await _ticks(4)
	_check("charged_keeps_stance", standing_yield > 0.0 and loaded_body._push_time >= 0.0
			and is_equal_approx(loaded_body._ground_yield, standing_yield))
	await _ticks(14)
	_check("pounce_low_arc", state.body.body_center().y > origin.y and state.body.body_velocity().z < -3.0)
	_check("pounce_camera_released", is_zero_approx(state.body.pounce_charge_fraction())
			and is_zero_approx(route.camera.action.focus))
	tuning.pounce_zoom_percent = saved_zoom
	tuning.pounce_release_ms = saved_release
	_check("launch_once", launches.size() == 2)
	_pounce_button(true)
	_pounce_button(false)
	# Compare reversal at the same simulated time, excluding the four held ticks.
	await _ticks(10)
	_check("pounce_reverse", state.body.body_velocity().z > 1.0)
	_check("pounce_rebound_clearance", state.body.body_center().y > origin.y)
	var gel: ShaderMaterial = state.body.body_surface_material()
	var profile: Vector4 = gel.get_shader_parameter("impact_profile")
	_check("pounce_wave", is_equal_approx(gel.get_shader_parameter("impact_wave"), loaded_body.ground_motion.pounce_wave))
	var axis: Vector3 = gel.get_shader_parameter("impact_axis")
	_check("pounce_squash_toward_cap", profile.x > 0.0 and axis.z < -0.8)
	var charged_drops: int = route.resources.feedback.get_child(0)._drops.visible_instance_count
	var response: Vector3 = gel.get_shader_parameter("impact_response")
	var normal: Vector3 = route.resources.feedback.get_child(0).global_basis.z
	_check("pounce_recoil_from_cage", response.z > 0.0
			and is_equal_approx(response.z, clampf(normal.dot(state.body.body_velocity()), 0.0, 4.0)))
	await _ticks(11)
	_check("pounce_visible_follow_through", gel.get_shader_parameter("impact_profile") == profile
			and gel.get_shader_parameter("impact_age") > 0.30)
	await _ticks(31)
	_check("pounce_surface_recovers", gel.get_shader_parameter("impact_profile") == Vector4.ZERO)
	var separation: float = state.body.body_center().z - cap.global_position.z
	var charged: float = Cap.HEALTH - cap.health
	_check("pounce_once", charged > 2.0 and charged < 2.4 and separation > 1.4)
	_check("fractional_status", cap._status.text == "%.2f / 4" % cap.health)
	_check("cap_moves", anchor.z - cap.global_position.z > 0.15)

	state.spawn("primitive", start)
	await _ticks(55)
	_pounce_button(true)
	await _ticks(20)
	Input.action_press("move_right")
	_pounce_button(false)
	await _ticks(2)
	Input.action_release("move_right")
	await _ticks(10)
	var offset: Vector3 = state.body.body_center() - origin
	_check("pounce_release_direction", offset.x > 0.35 and absf(offset.z) < 0.15)
	_check("cap_returns", cap.global_position.is_equal_approx(anchor))

	state.spawn("primitive", cap.global_position + Vector3(0, 0.54, 1.42))
	await _ticks(55)
	var tap_body: SoftBody3D = state.body.get_node("Slime")
	standing_yield = tap_body._ground_yield
	_pounce_button(true)
	_pounce_button(false)
	await _ticks(4)
	_check("tap_keeps_stance", standing_yield > 0.0 and tap_body._push_time >= 0.0
			and is_equal_approx(tap_body._ground_yield, standing_yield))
	await _ticks(10)
	var tap_gel: ShaderMaterial = state.body.body_surface_material()
	var tap_profile: Vector4 = tap_gel.get_shader_parameter("impact_profile")
	_check("light_pounce_short_stroke", tap_profile.x > 0.0 and tap_profile.x * 2.0 < profile.x)
	_check("light_pounce_tight_spray", route.resources.feedback.get_child_count() > 0
			and route.resources.feedback.get_child(0)._drops.visible_instance_count < charged_drops)
	await _ticks(12)
	_check("light_pounce_recovers_early", tap_gel.get_shader_parameter("impact_profile") == Vector4.ZERO)
	await _ticks(19)
	var light: float = Cap.HEALTH - charged - cap.health
	print("POUNCE charged_damage=", charged, " light_damage=", light, " remaining=", cap.health)
	_check("pounce_light_contact", light > 1.1 and light < 1.3 and cap.health > 0.0)
	_check("pounce_light_rebound", state.body.body_center().z > cap.global_position.z + 1.0)

	state.spawn("primitive", start + Vector3(-0.45, 0, 0))
	await _ticks(55)
	_pounce_button(true)
	await _ticks(42)
	_pounce_button(false)
	await _ticks(28)
	var glance: Vector3 = state.body.body_velocity()
	print("POUNCE separation=", separation, " glance=", glance)
	_check("pounce_glance", cap.health == 0 and glance.x < -1.0)

	# Repeat the original unobstructed travel check while the cap is down.
	state.spawn("primitive", start)
	await _ticks(26)
	_pounce_button(true)
	await _ticks(42)
	_pounce_button(false)
	await _ticks(66)
	var travel: float = origin.z - state.body.body_center().z
	_check("pounce_clear_lane", travel > tap + 1.0 and travel < 3.6)

	var guard: Target = camp.people[3].body
	guard.walk_velocity = Vector3.ZERO
	_check_damage(cap, guard)
	var initial := guard.global_position
	var approach := guard.global_position + Vector3(0, 0.54, 2.4)
	guard.collision_layer = PhysicsLayers.TARGET
	state.spawn("primitive", approach)
	await _ticks(55)
	_pounce_button(true)
	await _ticks(42)
	_pounce_button(false)
	var held := 0
	for i in 32:
		await _ticks(1)
		if route.resources.feedback.is_stopped(guard):
			held += 1
			_check("guard_collision_active", guard.collision_layer == PhysicsLayers.TARGET and guard._solid.collision_layer == PhysicsLayers.IMPACT_SOLID)
	_check("pounce_hold", held == 4)
	print("GUARD ", guard.health, " ", state.body.body_center() - guard.global_position, " ", state.body.body_velocity())
	var remaining: float = guard.health
	_check("pounce_guard", remaining > 4.4 and remaining < 5.0 and state.body.body_velocity().z > 1.0)
	_check("guard_moves", guard.global_position.z < initial.z - 0.06)
	state.spawn("primitive", approach)
	await _ticks(55)
	Input.action_press("move_forward")
	var nearest := INF
	for i in 90:
		await physics_frame
		nearest = minf(nearest, state.body.body_center().z - guard.global_position.z)
	Input.action_release("move_forward")
	print("GUARD nearest=", nearest)
	_check("guard_solid", nearest > 0.3 and guard.health == remaining)
	state.spawn("primitive", start)
	var baseline := await _slide(guard, 1.0, 4.0, 0.0)
	var heavy := await _slide(guard, 2.0, 4.0, 0.0)
	var fast := await _slide(guard, 1.0, 6.0, 0.0)
	var approaching := await _slide(guard, 1.0, 4.0, 0.6)
	var retreating := await _slide(guard, 1.0, 4.0, -0.6)
	print("GUARD slide=", [baseline, heavy, fast, approaching, retreating])
	_check("mass_and_speed", baseline > 0.1 and heavy > baseline and fast > baseline)
	_check("moving_guard", approaching < baseline and retreating > baseline)
	var wall := route.add_box("RecoilWall", guard.global_position + Vector3(0, 0.75, -0.65),
			Vector3(2.0, 1.5, 0.2), Color.WHITE) as StaticBody3D
	await _ticks(3)
	var blocked := await _slide(guard, 2.0, 4.0, 0.0)
	_check("recoil_wall", blocked > 0.0 and blocked < 0.25 and blocked < heavy)
	wall.queue_free()
	guard.walk_velocity = Vector3.FORWARD * 5.0
	_check("separating", guard.closing_speed(Vector3.FORWARD * 4.0, Vector3.BACK) == 0.0)
	guard.impact_hit(0.25, Vector3.FORWARD)
	guard.water_hit(1, Vector3.FORWARD)
	_check("mixed_damage", is_equal_approx(guard.health, remaining - 1.25))
	guard.impact_hit(guard.health + 0.1, Vector3.FORWARD)
	_check("fractional_stagger", guard.health == 0.0 and guard.rest > 0.0)

	state.spawn("primitive", start)
	await _ticks(55)
	_pounce_button(true)
	await _ticks(14)
	Input.action_press("move_right")
	await _ticks(36)
	var halfway: Vector3 = state.body.body_center()
	await _ticks(60)
	var shifted: Vector3 = state.body.body_center()
	print("POUNCE loaded travel=", shifted - origin, " cruise=", shifted.x - halfway.x)
	_check("pounce_creeps_loaded", shifted.x > halfway.x + 0.15
			and shifted.x < origin.x + 1.0 and absf(shifted.z - origin.z) < 0.05
			and shifted.y < origin.y - 0.06 and state.body.get_node("Slime").jump_charge_fraction() == 1.0)
	Input.action_release("move_right")
	await _ticks(24)
	_check("pounce_creep_stops", absf(state.body.body_center().x - shifted.x) < 0.12)
	_pounce_button(false)
	await _ticks(12)
	_check("pounce_after_creep", state.body.body_velocity().z < -3.0)

	state.spawn("primitive", start)
	await _ticks(55)
	var runner: SoftBody3D = state.body.get_node("Slime")
	Input.action_press("move_right")
	Input.action_press("roll")
	for tick in 90:
		await _ticks(1)
		if runner._stride > 0.0 and not runner._has_jump_support():
			break
	_check("running_contact_gap", runner._stride > 0.0 and not runner._has_jump_support())
	_pounce_button(true)
	await _ticks(90)
	_check("running_pounce_charges", runner.jump_charge_fraction() == 1.0)
	_pounce_button(false)
	await _ticks(12)
	_check("running_pounce_launches", state.body.body_velocity().x > 3.0)
	Input.action_release("roll")
	Input.action_release("move_right")
	route.get_node("WaterCombat").child_entered_tree.disconnect(record)
	camp.set_physics_process(true)
	route.camera.set_process_input(true)
	_case_done(0 if _passed else 1)
