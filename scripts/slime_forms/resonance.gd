extends Node3D

var has_plans := false
var unlocked := false
var delivered := false
var pod: Node3D
var _colony: Node3D
var _camp: Node3D
var _player: Node3D
var _bag: Node3D
var _hearth: Vector3
var _hint := Label.new()
var _fruit: Node3D
var _cooldown := 0.0
var _message := ""
var _timer := 0.0


func setup(colony: Node3D, camp: Node3D, origin: Vector3) -> void:
	_colony = colony
	_camp = camp
	_player = colony.player
	_bag = colony.resources
	colony.garden.food_deposited.connect(_deliver)
	_hearth = camp.global_position + Vector3(0, 0.5, -2.9)
	var point: Array = colony.settings.resonance.pod
	pod = Node3D.new()
	add_child(pod)
	pod.global_position = origin + Vector3(point[0], point[1], point[2])
	for i in 7:
		var shard := MeshInstance3D.new()
		var crystal := CylinderMesh.new()
		crystal.radial_segments = 5
		crystal.bottom_radius = 0.17
		crystal.top_radius = 0.015
		crystal.height = 0.65 + 0.1 * (i % 3)
		shard.mesh = crystal
		shard.material_override = _glow(Color("527795"))
		pod.add_child(shard)
		shard.position = Vector3(0.29, 0.28, 0).rotated(Vector3.UP, i * TAU / 7)
		shard.rotation.z = -0.4
		shard.rotate_y(i * TAU / 7)
	var fruit := MeshInstance3D.new()
	fruit.mesh = _bag.pickup_mesh("berry")
	var skin := fruit.mesh.surface_get_material(0) as ShaderMaterial
	if skin != null:
		var glow := skin.duplicate() as ShaderMaterial
		glow.set_shader_parameter("extra_glow", 0.48)
		fruit.material_override = glow
	else:
		fruit.material_override = _glow(Color(_bag.settings.types.berry.color))
	fruit.scale = Vector3.ONE * (0.23 / _bag.settings.types.berry.radius_m)
	fruit.position.y = 0.55
	pod.add_child(fruit)
	_fruit = fruit
	_player.form_changed.connect(_decorate)
	_colony.hud.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.position.y -= 105
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("172f39ed")
	panel.set_corner_radius_all(10)
	panel.set_content_margin_all(10)
	_hint.add_theme_stylebox_override("normal", panel)
	_hint.add_theme_font_size_override("font_size", 20)
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.add_theme_color_override("font_color", Color("ffdc9d"))


func _glow(tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.emission_enabled = true
	material.emission = tint * 0.48
	return material


func _decorate(id: String, body: Node3D) -> void:
	if id != "resonance":
		return
	var radius: float = _player.profiles[id].body.radius_m * pow(_player.volume_ratio, 1.0 / 3.0)
	for tilt in [-0.7, 0.7]:
		var hoop := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = radius * 1.02
		ring.outer_radius = radius * 1.13
		hoop.mesh = ring
		hoop.rotation.z = tilt
		hoop.material_override = _glow(Color("ffb761"))
		body.add_child(hoop)


func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_fruit.visible = _cooldown == 0
	_timer = maxf(0.0, _timer - delta)
	_hint.visible = not _colony.preview
	if _colony.preview:
		return
	var use := Input.is_action_just_pressed("use_resonance")
	var center: Vector3 = _player.body.body_center()
	var prompt := ""
	if _colony.at_den():
		_deliver()
	var local := _camp.to_local(center)
	if not has_plans and absf(local.x) < _camp.HALF_WIDTH and local.z > _camp.BACK and local.z < 0:
		if not _camp.plans_available:
			prompt = "Outpost   ·   Stagger a resident to uncover the plans"
		elif center.distance_to(_hearth) > 1.85:
			prompt = "Resonance plans   ·   At the campfire"
		else:
			prompt = "J   Take resonance plans"
			if use:
				has_plans = true
				_replace_spent_clay()
				_note("Plans learned   ·   Craft at the den with 1 clay")
	elif has_plans and not unlocked:
		prompt = "Resonance   ·   1 clay at the den"
		if _colony.at_den():
			prompt = "J   Craft resonance form   ·   1 clay"
			if use:
				_craft()
	elif center.distance_to(pod.global_position) < 1.7:
		if not unlocked:
			prompt = "Sealed fruit   ·   Resonance needed"
		elif _player.form_id != "resonance":
			prompt = "F3   Select Resonance"
		elif _cooldown > 0:
			prompt = tr("Regrowing   ·   %d s") % ceili(_cooldown)
		else:
			prompt = "J   Resonate and harvest"
			if use:
				_harvest_pod()
	elif unlocked:
		prompt = "Resonance" if _player.form_id == "resonance" else "F3   GM Menu   ·   Resonance unlocked"
	_hint.text = _message if _timer > 0 else prompt
	_hint.visible = not _hint.text.is_empty()


func _deliver(deposit: RigidBody3D = null) -> bool:
	# The bowl can accept food beyond the den radius and before this physics tick.
	var arrivals: Array = [deposit] if deposit != null else _bag.carried
	var arrived := false
	for item in arrivals:
		if item.delivery_pending:
			item.delivery_pending = false
			arrived = true
	if arrived:
		delivered = true
		_note("Harvest home   ·   Sunberry delivered")
	return arrived


func _replace_spent_clay() -> void:
	if _bag.inventory_summary().counts.has("clay"):
		return
	for item in _bag.loose + _colony.garden.storage:
		if item.kind == "clay":
			return
	var den: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/phase_two.json"))
	var point: Array = den.clay[0]
	_bag.add_item("clay", get_parent().origin + Vector3(point[0], point[1], point[2]))


func _craft() -> void:
	if not _bag.consume_carried("clay", 1):
		_replace_spent_clay()
		_note("Need 1 clay   ·   Check the lake shore")
		return
	_player.unlock_variant("resonance", "stone")
	unlocked = true
	_note("Resonance unlocked   ·   F3 to change form")


func _harvest_pod() -> void:
	var berry: Node3D = _bag.add_item("berry", _fruit.global_position)
	if not _bag.collect_item(berry):
		_bag.loose.erase(berry)
		berry.queue_free()
		_note("Make room in your bag")
		return
	berry.delivery_pending = true
	_cooldown = _colony.settings.resonance.regrow_s
	_note("Sunberry collected")


func _note(message: String) -> void:
	_message = message
	_timer = 2.5
