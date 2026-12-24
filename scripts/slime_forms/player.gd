extends Node3D

signal form_changed(form_id: String, body: Node3D)
## Only a successful transformation, excluding spawn, resize and rebuild.
signal transformed(form_id: String, at: Vector3)
## Same-form rebuilds keep appearance. New lives and transformations start clean.
signal rebuilding_body(previous: Node3D)
signal switch_blocked(form_id: String)
signal spawned(center: Vector3)
signal water_blocked(reason: String)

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
var evolution: Dictionary = {}
var water_amount := 0.0
var gel_time_left := 0.0
var water_learned := false
var water_pulse := 0.0
var _bag: Node3D
var _pending_water: Dictionary = {}
var _committing := false


func enable_evolution(settings: Dictionary, bag: Node3D) -> void:
	evolution = settings
	_bag = bag


func water_preview() -> Dictionary:
	var berries: Array = _bag.select_items({"berry": int(evolution.berry_cost)})
	return {"learned": water_learned, "berries": berries, "body_id": body.get_instance_id()}


func water_requirement(quote: Dictionary, core: bool) -> String:
	if quote.learned != water_learned or body.get_instance_id() != quote.body_id:
		return "Body changed. Inspect again."
	if form_id == "water":
		return "Water learned. Refill in the shallows."
	if not water_learned:
		if form_id != "primitive":
			return "Return to Primitive"
		if gel_time_left <= 0.0:
			return "Eat chia gel in Primitive"
		if not core:
			return "B  Inspect the life core"
	if quote.berries.size() != int(evolution.berry_cost) or not _bag.owns_items(quote.berries):
		return tr("Carry %d Sunberry") % int(evolution.berry_cost)
	for fruit in quote.berries:
		if fruit.kind != "berry" or _bag.carried.find(fruit) >= _bag.carry_slot_limit():
			return "Check carried Sunberry"
	if water_amount < evolution.reserve + evolution.water_cost:
		return "Refill in shallows"
	return ""


func water_cost_text() -> String:
	return tr("Water %.1f / %.1f required   ·   Spend %.1f water + %d Sunberry") % [water_amount,
			evolution.reserve + evolution.water_cost, evolution.water_cost, int(evolution.berry_cost)]


func queue_water(quote: Dictionary, core: bool) -> bool:
	if _committing or not _pending_water.is_empty() or not pending_form.is_empty():
		return false
	if not water_requirement(quote, core).is_empty():
		return false
	_pending_water = quote.duplicate(true)
	return true


func _retain_water(delta: float) -> void:
	var digest := minf(gel_time_left, delta)
	gel_time_left = maxf(0.0, gel_time_left - delta)
	water_pulse = maxf(0.0, water_pulse - delta)
	var immersed: bool = _bag.touches_water(body)
	if immersed:
		water_amount = minf(evolution.capacity, water_amount + evolution.absorb_per_s * delta)
	elif form_id == "water":
		water_amount = maxf(0.0, water_amount - evolution.water_loss_per_s * delta)
	else:
		water_amount = maxf(0.0, water_amount - evolution.gel_loss_per_s * digest - evolution.loss_per_s * (delta - digest))
	if form_id == "primitive":
		body.get_node("Slime").partial_squeeze = gel_time_left > 0.0 and water_amount > 0.0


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
	if not evolution.is_empty():
		if id == "water" and not water_learned:
			id = "primitive"
		water_amount = 0.0
		gel_time_left = 0.0
		water_pulse = 0.0
		_pending_water.clear()
		pending_form = ""
	_commit(id, center, Vector3.ZERO, volume_ratio)
	set_physics_process(true)
	spawned.emit(center)


func _physics_process(delta: float) -> void:
	if not _pending_water.is_empty():
		var quote := _pending_water
		_pending_water = {}
		pending_form = ""
		if _change_form("water", quote):
			return
	if not evolution.is_empty():
		_retain_water(delta)
	if not pending_form.is_empty():
		var target := pending_form
		pending_form = ""
		request_form(target)
	elif not menu_forms and Input.is_action_just_pressed("switch_form"):
		var ids := profiles.keys()
		request_form(ids[(ids.find(form_id) + 1) % ids.size()])


func request_form(id: String) -> bool:
	if not _pending_water.is_empty() or get_tree().paused:
		return false
	if id == "water" and not evolution.is_empty():
		return water_learned and _change_form(id, water_preview())
	return _change_form(id, {})


func _change_form(id: String, quote: Dictionary) -> bool:
	if _committing or id == form_id or not profiles.has(id):
		return false
	if not quote.is_empty():
		var reason := water_requirement(quote, true)
		if not reason.is_empty():
			water_blocked.emit(reason)
			return false
	var center := _placement(id, volume_ratio)
	if not _fits(id, center, volume_ratio):
		switch_blocked.emit(id)
		if not quote.is_empty():
			water_blocked.emit("Move to open space")
		return false
	_committing = true
	var velocity: Vector3 = body.body_velocity()
	gel_time_left = 0.0
	water_pulse = 0.0
	if not quote.is_empty():
		_bag._remove_inputs(quote.berries)
		_cargo_mass_kg = _bag.inventory_summary().mass_kg
		water_amount -= evolution.water_cost
		water_learned = true
		water_pulse = 1.0
	_commit(id, center, velocity, volume_ratio)
	transformed.emit(id, center)
	if not quote.is_empty():
		_bag.inventory_changed.emit(_bag.inventory_summary())
	_committing = false
	return true


func rebuild_body() -> void:
	_commit(form_id, body.body_center(), Vector3.ZERO, volume_ratio, true)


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
	if keep_visual:
		rebuilding_body.emit(body)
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
