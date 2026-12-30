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
var _fruit: Node3D
var _cooldown := 0.0
var _harvesting := false


func setup(colony: Node3D, camp: Node3D, origin: Vector3) -> void:
	_colony = colony
	_camp = camp
	_player = colony.player
	_bag = colony.resources
	_bag.resonance = self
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


func _glow(tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.emission_enabled = true
	material.emission = tint * 0.48
	return material


func _decorate(id: String, body: Node3D) -> void:
	if id != "resonance":
		return
	var radius: float = _player.body_radius(id, _player.volume_ratio)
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
	if _colony.preview:
		return
	var home: bool = _colony.at_den()
	if home:
		_deliver()
	if _player.accepts_actions() and Input.is_action_just_pressed("use_resonance"):
		interact(true)


func interact(explicit := false) -> bool:
	var home: bool = _colony.at_den()
	var center: Vector3 = _player.body.body_center()
	if not has_plans:
		var local := _camp.to_local(center)
		if absf(local.x) < _camp.HALF_WIDTH and local.z > _camp.BACK and local.z < 0 \
				and _camp.plans_available and center.distance_to(_hearth) <= 1.85:
			has_plans = true
			_replace_spent_clay()
			return true
	elif not unlocked:
		if home and (explicit or _bag.inventory_summary().counts.has("clay")):
			_craft()
			return true
	elif _player.form_id == "resonance" and _cooldown <= 0 and center.distance_to(pod.global_position) < 1.7:
		_harvest_pod()
		return true
	return false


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
	return arrived


func _replace_spent_clay() -> void:
	if _bag.inventory_summary().counts.has("clay"):
		return
	for item in _bag.loose + _colony.garden.storage:
		if item.kind == "clay":
			return
	var den: Dictionary = preload("res://data/gameplay/den.tres").to_row()
	var point: Array = den.clay[0]
	_bag.add_item("clay", get_parent().origin + Vector3(point[0], point[1], point[2]))


func _craft() -> void:
	if not _bag.consume_carried("clay", 1):
		_replace_spent_clay()
		_colony._notify("Lake clay needed")
		return
	_player.unlock_variant("resonance", "stone")
	unlocked = true


func _harvest_pod() -> void:
	if _harvesting or _cooldown > 0.0:
		return
	_harvesting = true
	var accepted: bool = _bag.harvest_pod(_fruit.global_position, _commit_harvest)
	_harvesting = false
	if not accepted:
		_colony._notify("Backpack full")


func _commit_harvest() -> void:
	_cooldown = _colony.settings.resonance.regrow_s
