extends Node3D

const CargoMotion := preload("res://scripts/slime_cargo_motion.gd")
const RigidWater := preload("res://scripts/environment/rigid_water_body.gd")
const SettingsPath := "res://data/slime_resources.json"
const MaxVisibleItems := 5

class Pickup extends RigidBody3D:
	var kind: String
	var radius: float
	var displaced: float
	var color: Color
	var motion: RefCounted
	var water_motion: RefCounted

var player: Node3D
var settings: Dictionary
var carried: Array[Pickup] = []
var loose: Array[Pickup] = []
var water: Dictionary
var _fall_speed := 0.0
var _pending_damage := 0.0
var _cargo_material: ShaderMaterial


func setup(owner_player: Node3D, water_config: Dictionary) -> void:
	player = owner_player
	water = water_config
	settings = JSON.parse_string(FileAccess.get_file_as_string(SettingsPath))
	player.form_changed.connect(_switch_body)
	_switch_body(player.form_id, player.body)


func add_item(kind: String, at: Vector3) -> void:
	var spec: Dictionary = settings.types[kind]
	var item := Pickup.new()
	item.kind = kind
	item.mass = spec.mass_kg
	item.radius = spec.radius_m
	item.displaced = 4.0 / 3.0 * PI * pow(item.radius, 3.0)
	item.color = Color(spec.color)
	item.position = at
	item.collision_layer = 2
	item.collision_mask = 1
	var collider := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = item.radius
	collider.shape = shape
	item.add_child(collider)
	var visual := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = item.radius
	mesh.height = item.radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	var material := StandardMaterial3D.new()
	material.albedo_color = item.color
	mesh.material = material
	visual.mesh = mesh
	item.add_child(visual)
	add_child(item)
	if not water.is_empty():
		item.water_motion = RigidWater.new()
		item.water_motion.configure(item, collider, water, spec.buoyancy_density, 3.0, null)
	loose.append(item)


func _physics_process(delta: float) -> void:
	if _fall_speed > float(settings.fall_threshold_mps):
		_pending_damage += (_fall_speed - float(settings.fall_threshold_mps)) * float(settings.fall_damage_per_mps)
	_fall_speed = 0.0
	if _pending_damage > 0.0:
		var after: float = player.volume_ratio - _pending_damage
		if after <= float(settings.minimum_volume):
			respawn()
		elif player.resize(after):
			_pending_damage = 0.0
	if Input.is_action_just_pressed("cargo_collect"):
		collect_nearest()
	if Input.is_action_just_pressed("cargo_release") and not carried.is_empty():
		release_last()
	if Input.is_action_just_pressed("cargo_eat"):
		eat_resource()
	for item in loose:
		if item.water_motion != null:
			item.water_motion.step(delta)
	if _cargo_material != null:
		_update_carried_visuals(delta)


func collect_nearest() -> bool:
	var item := _nearby("")
	if item == null or carried.size() >= mini(int(settings.carry_slots), MaxVisibleItems):
		return false
	var total := item.displaced
	for previous in carried:
		total += previous.displaced
	var volume: float = settings.base_capacity_m3 * player.volume_ratio
	if total > volume * float(settings.capacity_ratio):
		return false
	loose.erase(item)
	item.freeze = true
	item.collision_layer = 0
	item.collision_mask = 0
	item.visible = false
	carried.append(item)
	_configure_motion(item, player.body)
	_update_load()
	return true


func eat_resource() -> bool:
	var kind: String = player.profiles[player.form_id].get("food_kind", player.form_id)
	var item := _nearby(kind)
	if item == null:
		for index in range(carried.size() - 1, -1, -1):
			if carried[index].kind == kind:
				item = carried[index]
				break
	if item == null or player.volume_ratio >= float(settings.maximum_volume):
		return false
	var target := minf(player.volume_ratio + float(settings.growth_per_item), float(settings.maximum_volume))
	if not player.resize(target):
		return false
	carried.erase(item)
	loose.erase(item)
	item.queue_free()
	_update_load()
	return true


func release_last() -> bool:
	if carried.is_empty():
		return false
	var item: Pickup = carried.back()
	var camera := get_viewport().get_camera_3d()
	var forward := -camera.global_basis.z if camera != null else Vector3.FORWARD
	forward.y = 0.28
	forward = forward.normalized()
	var center: Vector3 = player.body.body_center()
	var distance: float = player.body.body_extent(forward) + item.radius + settings.release_clearance_m
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = item.get_child(0).shape
	query.transform.origin = center + forward * distance
	query.collision_mask = 1
	query.exclude = [player.body.body_rid()]
	var space := get_world_3d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		return false
	query.transform.origin = center
	query.motion = forward * distance
	if space.cast_motion(query)[0] < 1.0:
		return false
	carried.pop_back()
	_release(item, center + forward * distance, player.body.body_velocity() + forward * float(settings.spit_speed_mps))
	_update_load()
	return true


func _nearby(kind: String) -> Pickup:
	var nearest: Pickup
	var distance := pow(float(settings.reach_m), 2.0)
	var center: Vector3 = player.body.body_center()
	var space := get_world_3d().direct_space_state
	for item in loose:
		if not kind.is_empty() and item.kind != kind:
			continue
		var d := center.distance_squared_to(item.global_position)
		if d > distance:
			continue
		var query := PhysicsRayQueryParameters3D.create(center, item.global_position, 1, [player.body.body_rid()])
		if space.intersect_ray(query).is_empty():
			distance = d
			nearest = item
	return nearest


func _switch_body(_id: String, body: Node3D) -> void:
	body.connect("landed", _record_landing)
	_cargo_material = null
	if body.has_method("body_surface_mesh"):
		_cargo_material = body.body_surface_material()
	for item in carried:
		_configure_motion(item, body)


func _configure_motion(item: Pickup, body: Node3D) -> void:
	item.motion = null
	if body.has_method("body_surface_mesh"):
		item.motion = CargoMotion.new()
		item.motion.configure(body.body_surface_mesh())
		var index := carried.find(item)
		var angle := index * TAU / float(settings.carry_slots)
		var offset := Vector3(cos(angle), 0.0, sin(angle)) * item.radius * 1.6
		item.motion.reset(body.body_center() + offset, body.body_velocity(), item.radius)


func _update_carried_visuals(delta: float) -> void:
	if carried.size() > 1:
		_separate_items()
	var spheres := PackedVector4Array()
	var colors := PackedVector4Array()
	var body: Node3D = player.body
	var points: PackedVector3Array = body.body_surface_points(false)
	var previous: PackedVector3Array = body.body_surface_points(true)
	var strongest: Pickup
	for item in carried:
		item.motion.step(points, previous, body.body_center(), body.body_velocity(), item.radius, 0.35, delta)
		if strongest == null or item.motion.reaction_velocity.length_squared() > strongest.motion.reaction_velocity.length_squared():
			strongest = item
	_reduce_overlapping_visuals()
	for item in carried:
		var at: Vector3 = item.motion.position
		spheres.append(Vector4(at.x, at.y, at.z, item.motion.visible_radius))
		var tint := item.color.srgb_to_linear()
		colors.append(Vector4(tint.r, tint.g, tint.b, tint.a))
	spheres.resize(MaxVisibleItems)
	colors.resize(MaxVisibleItems)
	_cargo_material.set_shader_parameter("carried_spheres", spheres)
	_cargo_material.set_shader_parameter("carried_colors", colors)
	_cargo_material.set_shader_parameter("carried_count", carried.size())
	if strongest != null and not strongest.motion.reaction_velocity.is_zero_approx():
		body.apply_cargo_impact(strongest.motion.impact_point, strongest.motion.reaction_velocity)


func _separate_items() -> void:
	for i in carried.size():
		var first := carried[i]
		for j in range(i + 1, carried.size()):
			var second := carried[j]
			var offset: Vector3 = first.motion.position - second.motion.position
			var separation: float = first.motion.visible_radius + second.motion.visible_radius
			var distance := offset.length()
			if distance >= separation:
				continue
			var direction := offset / distance if distance > 0.0001 else Vector3.RIGHT
			var overlap := direction * (separation - distance)
			var share := second.mass / (first.mass + second.mass)
			first.motion.position += overlap * share
			second.motion.position -= overlap * (1.0 - share)


func _reduce_overlapping_visuals() -> void:
	for i in carried.size():
		var first := carried[i]
		for j in range(i + 1, carried.size()):
			var second := carried[j]
			var distance: float = first.motion.position.distance_to(second.motion.position)
			var diameter: float = first.motion.visible_radius + second.motion.visible_radius
			var scale := minf(1.0, distance / maxf(diameter, 0.0001))
			first.motion.visible_radius *= scale
			second.motion.visible_radius *= scale


func _update_load() -> void:
	var mass := 0.0
	var displaced := 0.0
	for item in carried:
		mass += item.mass
		displaced += item.displaced
	player.apply_load(mass, displaced)


func _record_landing(speed: float) -> void:
	_fall_speed = maxf(_fall_speed, speed)


func respawn() -> void:
	var spot: Vector3 = player.body.body_center()
	var count := carried.size()
	while not carried.is_empty():
		var item: Pickup = carried.pop_back()
		var angle := TAU * float(carried.size()) / float(count)
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		_release(item, spot, Vector3.UP + direction)
	_pending_damage = 0.0
	_update_load()
	player.volume_ratio = settings.default_volume
	player.spawn(player.form_id, player.checkpoint)


func _release(item: Pickup, at: Vector3, velocity: Vector3) -> void:
	item.global_position = at
	item.visible = true
	item.collision_layer = 2
	item.collision_mask = 1
	item.freeze = false
	item.linear_velocity = velocity
	loose.append(item)
