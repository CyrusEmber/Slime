extends Node3D

signal inventory_changed(summary: Dictionary)
signal capacity_changed

const CargoPhysics := preload("res://scripts/slime_forms/cargo_physics.gd")
const CargoView := preload("res://scripts/slime_forms/cargo_view.gd")
const FallDamage := preload("res://scripts/slime_forms/fall_damage.gd")
const RigidWater := preload("res://scripts/environment/rigid_water_body.gd")
const SettingsPath := "res://data/slime_resources.json"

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
var show_backpack := false
var food_override := ""
var _damage := FallDamage.new()
var _cargo_material: ShaderMaterial


func setup(owner_player: Node3D, water_config: Dictionary) -> void:
	player = owner_player
	water = water_config
	settings = JSON.parse_string(FileAccess.get_file_as_string(SettingsPath))
	player.form_changed.connect(_switch_body)
	_switch_body(player.form_id, player.body)


func item_label(kind: String) -> String:
	return settings.types[kind].get("label", kind.capitalize())


func add_item(kind: String, at: Vector3) -> Pickup:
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
	visual.mesh = CargoView.pickup_mesh(item)
	item.add_child(visual)
	add_child(item)
	if not water.is_empty():
		item.water_motion = RigidWater.new()
		item.water_motion.configure(item, collider, water, spec.buoyancy_density, 3.0, null)
	loose.append(item)
	return item


func _physics_process(delta: float) -> void:
	if _damage.needs_respawn(player, settings):
		respawn()
	if Input.is_action_just_pressed("cargo_collect"):
		collect_nearest()
	if Input.is_action_just_pressed("cargo_release") and not carried.is_empty():
		release_last()
	if Input.is_action_just_pressed("cargo_eat"):
		eat_resource()
	for item in loose:
		if item.water_motion != null:
			item.water_motion.step(delta)
	if player.body.has_method("body_surface_mesh"):
		CargoPhysics.step(player.body, carried, delta)
	if _cargo_material != null:
		CargoView.draw(_cargo_material, player.body, carried, show_backpack, player.volume_ratio)


func carry_slot_limit() -> int:
	return int(settings.carry_slots)


func inventory_summary() -> Dictionary:
	var counts := {}
	var mass := 0.0
	var displaced := 0.0
	for item in carried:
		counts[item.kind] = counts.get(item.kind, 0) + 1
		mass += item.mass
		displaced += item.displaced
	counts.make_read_only()
	var summary := {
		"counts": counts, "used": carried.size(), "slots": carry_slot_limit(),
		"mass_kg": mass, "displaced_m3": displaced,
	}
	summary.make_read_only()
	return summary


func consume_carried(kind: String, count: int) -> bool:
	var ingredients: Array[Pickup] = []
	for item in carried:
		if item.kind == kind:
			ingredients.append(item)
			if ingredients.size() == count:
				break
	if count < 1 or ingredients.size() != count:
		return false
	for item in ingredients:
		carried.erase(item)
		item.queue_free()
	_update_load()
	return true


func collect_nearest() -> bool:
	var item := _nearby("")
	if item == null or carried.size() >= carry_slot_limit():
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
	CargoPhysics.attach(item, player.body, carried.size() - 1, carry_slot_limit())
	_update_load()
	return true


func eat_resource() -> bool:
	var kind := food_override
	if kind.is_empty():
		kind = player.profiles[player.form_id].get("food_kind", player.form_id)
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
	body.connect("landed", _damage.record_landing)
	_cargo_material = null
	if body.has_method("body_surface_mesh"):
		_cargo_material = body.body_surface_material()
	for i in carried.size():
		CargoPhysics.attach(carried[i], body, i, carry_slot_limit())


func _update_load() -> void:
	var load_summary := inventory_summary()
	player.apply_load(load_summary.mass_kg, load_summary.displaced_m3)
	inventory_changed.emit(load_summary)


func respawn() -> void:
	var spot: Vector3 = player.body.body_center()
	var count := carried.size()
	while not carried.is_empty():
		var item: Pickup = carried.pop_back()
		var angle := TAU * float(carried.size()) / float(count)
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		_release(item, spot, Vector3.UP + direction)
	_damage.reset()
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
