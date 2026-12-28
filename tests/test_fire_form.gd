extends "res://tests/test_phase_three.gd"


func _run() -> void:
	var entry := current_scene
	if entry:
		var course_state: Node3D = entry.get_node("Islet").course.player_state
		course_state.spawn("primitive", course_state.checkpoint)
	else:
		entry = _start_play()
	await _ticks(30)
	var course: Node3D = entry.get_node("Islet").course
	var player: Node3D = course.player_state
	await _gm_action("fire")
	var slider := course.find_child("BurnIntensity", true, false) as HSlider
	if player.form_id != "fire" or slider == null:
		_case_done(1)
		return
	var fire := player.body.get_node("Flames") as Node3D
	var gel: ShaderMaterial = player.body.body_surface_material()
	_check("fire_shader", gel.shader.resource_path == "res://assets/shaders/slime_fire.gdshader")
	var bake := gel.get_shader_parameter("fire_bake") as ImageTexture3D
	_check("fire_volume", bake != null and bake.get_width() == 64 and bake.get_height() == 88
			and bake.get_depth() == 32 * 48 and fire._plume.get_shader_parameter("fire_bake") == bake)
	await _key(KEY_F3)
	_check("burn_control", slider.is_visible_in_tree())
	for value: float in [0.1, 0.4, 0.7, 1.0]:
		slider.value = value
		await _ticks(2)
		_check("burn_target", is_equal_approx(fire.intensity, value))
	await _key(KEY_F3)
	await _ticks(45)
	_check("heat", is_equal_approx(gel.get_shader_parameter("burn"), 1.0))
	_check("attached", fire.global_position.distance_to(player.body.body_center()) < 0.2)
	var ground := course.get_parent().get_node("SandPoint") as GeometryInstance3D
	_check("warm_ground", ground.get_instance_shader_parameter("fire_light").w > 0.0)
	_check("single_view", fire.find_children("*", "SubViewport", true, false).is_empty())
	# Drive the water contact explicitly so the same transitions run without a GPU.
	var contacts := preload("res://scripts/environment/crest_contacts.gd").new()
	var ocean := ShaderMaterial.new()
	ocean.shader = preload("res://assets/shaders/environment/crest_surface.gdshader")
	fire.contacts = contacts
	fire.ocean = ocean
	var extent := Vector3.ONE * 0.5
	contacts.level = fire.global_position.y
	fire._boil(extent)
	_check("dry_below_level", contacts.boiling.is_empty() and fire._steam == null
			and ocean.get_shader_parameter("fire_foam").w == 0.0)
	contacts.wet = true
	fire._boil(extent)
	_check("boiling", contacts.boiling.size() == 5 and fire._steam.emitting
			and ocean.get_shader_parameter("fire_foam").w > 0.0)
	var budget: RefCounted = course.get_parent().activity.particles
	var steam: float = fire._steam.amount_ratio
	var heat: float = fire.intensity
	budget.configure(64)
	fire._boil(extent)
	_check("pressure_keeps_heat", fire._steam.amount_ratio < steam and contacts.boiling.size() == 5
			and fire.intensity == heat and budget.used <= budget.limit)
	budget.configure(course.get_parent().activity.profile.particle_limit)
	fire._boil(extent)
	_check("steam_restored", is_equal_approx(fire._steam.amount_ratio, steam))
	contacts.level += 2.0
	fire._boil(extent)
	_check("deep_bubbles", fire._boiling.emitting and not fire._steam.emitting
			and contacts.boiling.is_empty() and ocean.get_shader_parameter("fire_foam").w == 0.0
			and not fire.optical_field(Transform3D.IDENTITY).is_empty())
	contacts.level = fire.global_position.y - 1.0
	fire._boil(extent)
	_check("leave_water", not fire._boiling.emitting and fire.optical_field(Transform3D.IDENTITY).is_empty()
			and contacts.boiling.is_empty() and not fire._steam.emitting
			and ocean.get_shader_parameter("fire_foam").w == 0.0)
	contacts.level += 1.0
	fire._boil(extent)
	var bubbles: GPUParticles3D = fire._boiling
	player.water_learned = true
	player.water_amount = player.evolution.capacity
	var bag: Node3D = course.resources
	_check("rebuild_cost", bag.collect_item(bag.add_item("berry", player.checkpoint)))
	await _gm_action("water")
	_check("detached_bubbles", is_instance_valid(bubbles) and not bubbles.emitting)
	_check("clear_boiling", contacts.boiling.is_empty() and ocean.get_shader_parameter("fire_foam") == Vector4.ZERO)
	contacts.free()
	_check("clear_ground", ground.get_instance_shader_parameter("fire_light") == Vector4.ZERO)
	_check("remove_fire", player.form_id == "water" and not is_instance_valid(fire))
	await _gm_action("fire")
	_check("restore_burn", is_equal_approx(player.body.get_node("Flames").intensity, 1.0))
	await _ticks(ceili(2.4 * Engine.physics_ticks_per_second))
	_check("expired_bubbles", not is_instance_valid(bubbles))
	_case_done(0 if _passed else 1)
