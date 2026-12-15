extends Node3D

signal form_changed(form_id: String, body: Node3D)
signal switch_blocked(form_id: String)
signal spawned(center: Vector3)

const Profiles := preload("res://scripts/slime_forms/profile.gd")
const BodyScripts := {
	"soft": "res://scripts/slime_forms/water.gd",
	"rigid": "res://scripts/slime_forms/stone.gd",
}

var profiles: Dictionary = {}
var body: Node3D
var form_id := ""
var menu_forms := false
var pending_form := ""
var volume_ratio := 1.0
var burn_intensity := 0.4:
	set(value):
		burn_intensity = clampf(value, 0.0, 1.0)
		if form_id == "fire" and is_instance_valid(body):
			body.get_node("Flames").intensity = burn_intensity
var checkpoint := Vector3.ZERO
var _water: Dictionary
var _settings: Dictionary
var _body_scripts: Dictionary = {}
var _cargo_mass_kg := 0.0


func setup(ids: Array, water: Dictionary, settings: Dictionary) -> bool:
	_water = water
	_settings = settings
	for id: String in ids:
		var profile: Dictionary = Profiles.load_form(id)
		if profile.is_empty():
			return false
		var script := load(BodyScripts[profile.body_type]) as GDScript
		profiles[id] = profile
		_body_scripts[id] = script
	return profiles.size() > 1


func unlock_variant(id: String, source: String) -> void:
	var profile: Dictionary = profiles[source].duplicate(true)
	profile.id = id
	_body_scripts[id] = _body_scripts[source]
	profiles[id] = profile


func _ready() -> void:
	if body == null:
		set_physics_process(false)


func spawn(id: String, center: Vector3) -> void:
	_commit(id, center, Vector3.ZERO, volume_ratio)
	set_physics_process(true)
	spawned.emit(center)


func _physics_process(_delta: float) -> void:
	if not pending_form.is_empty():
		var target := pending_form
		pending_form = ""
		request_form(target)
	elif not menu_forms and Input.is_action_just_pressed("switch_form"):
		var ids := profiles.keys()
		request_form(ids[(ids.find(form_id) + 1) % ids.size()])


func request_form(id: String) -> bool:
	if id == form_id or not profiles.has(id):
		return false
	var center := _placement(id, volume_ratio)
	if not _fits(id, center, volume_ratio):
		switch_blocked.emit(id)
		return false
	var velocity: Vector3 = body.body_velocity()
	_commit(id, center, velocity, volume_ratio)
	return true


func resize(target_ratio: float) -> bool:
	if is_equal_approx(volume_ratio, target_ratio):
		return true
	var center := _placement(form_id, target_ratio)
	if not _fits(form_id, center, target_ratio):
		return false
	var velocity: Vector3 = body.body_velocity()
	_commit(form_id, center, velocity, target_ratio, true)
	return true


func apply_load(mass_kg: float) -> void:
	_cargo_mass_kg = mass_kg
	if is_instance_valid(body):
		body.set_cargo_load(mass_kg)


func _placement(id: String, ratio: float) -> Vector3:
	var center: Vector3 = body.body_center()
	if body.body_is_grounded():
		var radius := float(profiles[id].body.radius_m) * pow(ratio, 1.0 / 3.0)
		var clearance: float = _settings.support_clearance_m
		var reach: float = maxf(radius, body.body_extent(Vector3.DOWN)) + clearance * 4.0
		var support := PhysicsRayQueryParameters3D.create(center, center + Vector3.DOWN * reach,
				body.body_collision_mask(), [body.body_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(support)
		if not hit.is_empty():
			var position: Vector3 = hit.position
			var normal: Vector3 = hit.normal
			center.y = position.y + (radius + clearance) / maxf(normal.y, 0.5)
	return center


func _fits(id: String, center: Vector3, ratio: float) -> bool:
	var parameters := PhysicsShapeQueryParameters3D.new()
	parameters.shape = _body_scripts[id].occupancy_shape(profiles[id], ratio)
	parameters.transform.origin = center
	parameters.exclude = [body.body_rid()]
	parameters.collision_mask = body.body_collision_mask()
	return get_world_3d().direct_space_state.intersect_shape(parameters, 1).is_empty()


func _commit(id: String, center: Vector3, velocity: Vector3, ratio: float,
		keep_visual := false) -> void:
	var next: Node3D = _body_scripts[id].new()
	next.setup(profiles[id], center, velocity, ratio, _water)
	if keep_visual and next.has_method("inherit_visual_from"):
		next.inherit_visual_from(body)
	# Remove the old physics object before registering the replacement.
	if is_instance_valid(body):
		remove_child(body)
		body.queue_free()
	body = next
	form_id = id
	volume_ratio = ratio
	add_child(body)
	if id == "fire":
		body.get_node("Flames").intensity = burn_intensity
	body.set_cargo_load(_cargo_mass_kg)
	form_changed.emit(id, body)
