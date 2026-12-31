extends Node3D

## Only the input destination changes. Body and save identity stay here.
signal control_changed
signal form_changed(form_id: String, body: Node3D)
## Only a successful transformation, excluding spawn, resize and rebuild.
signal transformed(form_id: String, at: Vector3)
## Same-form rebuilds keep appearance. New lives and transformations start clean.
signal rebuilding_body(previous: Node3D)
signal switch_blocked(form_id: String)
signal spawned(center: Vector3)

const Objects := preload("res://scripts/world/world_object.gd")
const Runtime := preload("res://scripts/activity/runtime.gd")
const Profiles := preload("res://scripts/slime_forms/profile.gd")
const EditorDraft := preload("res://scripts/slime_forms/slime_editor_draft.gd")
## Keep a finite physics body at the end of the health bar.
const MIN_BODY_RATIO := 0.05
const EYE_MIN := Vector2(-0.12, -0.09)
const EYE_MAX := Vector2(0.15, 0.24)
const GRASS_SAMPLES := [&"grass_contact", &"grass_trail_1", &"grass_trail_2", &"grass_trail_3"]
const BodyScripts := {
	"soft": "res://scripts/slime_forms/water.gd",
	"rigid": "res://scripts/slime_forms/stone.gd",
}

var controlled_resident: Node3D
var control_tick := -1
var action_epoch := 0
var profiles: Dictionary = {}
var body: Node3D
var entity := 0
var _entities: SlimeECS
var form_id := ""
var menu_forms := false
var pending_form := ""
var volume_ratio := 1.0
## The size floor never adds health or inventory capacity.
var body_volume_scale := 1.0
var soft_stiffness_change_per_volume := 0.0
var volume_motion: Dictionary = {}
var body_volume_ratio: float:
	get:
		return maxf(volume_ratio, MIN_BODY_RATIO) * body_volume_scale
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
var _grass_history := PackedVector4Array()
var _grass_cursor := 0
# Sample the last quarter second at equal intervals, independent of render FPS.
var _grass_stride := maxi(1, roundi(Engine.physics_ticks_per_second / 12.0))
var evolution: Dictionary = {}
var water_amount := 0.0
var gel_time_left := 0.0
var learned_forms: Array[String] = []
var water_learned: bool:
	get:
		return "water" in learned_forms
	set(value):
		if value and "water" not in learned_forms:
			learned_forms.append("water")
		elif not value:
			learned_forms.erase("water")
var water_pulse := 0.0
var _bag: Node3D
var station: Node3D
var eye_offset := Vector2.ZERO
var _committing := false


## Commit only confirmed station edits. The editor never writes appearance directly.
func commit_editor_draft(body_candidate: Node3D, draft: RefCounted) -> String:
	if not draft is EditorDraft:
		return "Invalid editor draft"
	if _committing or get_tree().paused or not station or not station.can_confirm():
		return "Return to the form station"
	if form_id != "primitive" or body_candidate != body or not is_instance_valid(body):
		return "Body changed. Reopen the editor."
	if draft.body_instance_id != body.get_instance_id() or draft.body_generation != action_epoch:
		return "Body changed. Reopen the editor."
	if draft.entity != entity or entity == 0 or _entities == null or not _entities.alive(entity):
		return "Body identity changed. Reopen the editor."
	var value: Vector2 = draft.eye_offset
	if value.x < EYE_MIN.x or value.y < EYE_MIN.y or value.x > EYE_MAX.x or value.y > EYE_MAX.y:
		return "Eye placement is outside the editing range"
	eye_offset = value
	body.body_surface_material().set_shader_parameter("eye_offset", eye_offset)
	return ""


func accepts_actions() -> bool:
	return not controlled_resident and control_tick != Engine.get_physics_frames()


func enable_evolution(settings: Dictionary, bag: Node3D) -> void:
	evolution = settings
	_bag = bag


func form_quote(id: String) -> Dictionary:
	var first := id not in learned_forms and id not in ["primitive", "resonance"]
	var rules: Dictionary = station.rules
	var cost := 0 if id == "primitive" else int(rules.rebuild)
	var item := ""
	var inputs := []
	var reason := ""
	if first:
		var recipe: Dictionary = rules.recipes[id]
		cost = int(recipe.volume)
		item = recipe.item
		inputs = _bag.select_items({item: 1})
		if recipe.has("requires") and recipe.requires not in learned_forms:
			reason = "Learn Armored Stone first"
		elif inputs.is_empty():
			reason = "Bring the required material"
	var after := volume_ratio - cost / 100.0
	if id == form_id:
		cost = 0
		after = volume_ratio
		reason = "Current form"
	elif after <= float(_bag.settings.minimum_volume) + 0.0000001:
		reason = "Not enough gel"
	return {"id": id, "body": body.get_instance_id(), "first": first, "cost": cost,
			"after": after, "item": item, "inputs": inputs, "reason": reason}


## Called during the E physics step. Revalidate the exact body and carried item shown.
func change_at_station(quote: Dictionary) -> String:
	if _committing or get_tree().paused or not station or not station.can_confirm() \
			or not profiles.has(quote.get("id")) or not pending_form.is_empty():
		return "Return to the form station"
	var current := form_quote(quote.id)
	if not current.reason.is_empty():
		return current.reason
	if current != quote:
		return "Body or cargo changed. Check again."
	if not _change_form(current.id, current.after, current.inputs, current.first):
		return "Move to open space"
	return ""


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


func setup(ids: Array, water: Dictionary, settings: Dictionary, cache: Variant = null) -> bool:
	_water = water
	_settings = settings
	for id: String in ids:
		var prepared: Dictionary = cache.get(id, {}) if cache != null else {}
		var profile: Dictionary = Profiles.load_form(id) if prepared.is_empty() else prepared.profile.duplicate(true)
		if profile.is_empty():
			return false
		var script: GDScript = load(BodyScripts[profile.body_type]) if prepared.is_empty() else prepared.script
		if cache != null and prepared.is_empty():
			cache[id] = {"profile": profile.duplicate(true), "script": script}
		profile.body.radius_m *= pow(body_volume_scale, 1.0 / 3.0)
		profile.volume_motion = volume_motion
		if profile.body_type == "soft":
			profile.body.soft_stiffness_change_per_volume = soft_stiffness_change_per_volume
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
	_clear_grass()
	if not evolution.is_empty():
		if id == "water" and not water_learned:
			id = "primitive"
		water_amount = 0.0
		gel_time_left = 0.0
		water_pulse = 0.0
		pending_form = ""
	_commit(id, center, Vector3.ZERO, volume_ratio)
	set_physics_process(true)
	spawned.emit(center)


func _physics_process(delta: float) -> void:
	_update_grass()
	if not evolution.is_empty():
		_retain_water(delta)
	if not pending_form.is_empty():
		var target := pending_form
		pending_form = ""
		debug_form(target)
	elif evolution.is_empty() and not menu_forms and Input.is_action_just_pressed("switch_form"):
		var ids := profiles.keys()
		request_form(ids[(ids.find(form_id) + 1) % ids.size()])


func _update_grass() -> void:
	if not is_instance_valid(body) or not body.is_visible_in_tree():
		_clear_grass()
		return
	var contact := surface_contact()
	# Let old footprints fade through a bounce without recording new ones in midair.
	var footprint := contact if body.body_is_grounded() else Vector4.ZERO
	if _grass_history.is_empty():
		_grass_history.resize(1 + _grass_stride * (GRASS_SAMPLES.size() - 1))
		_grass_history.fill(footprint)
	_grass_history[_grass_cursor] = footprint
	RenderingServer.global_shader_parameter_set(GRASS_SAMPLES[0], contact)
	for i in range(1, GRASS_SAMPLES.size()):
		var sample_index := posmod(_grass_cursor - i * _grass_stride, _grass_history.size())
		RenderingServer.global_shader_parameter_set(GRASS_SAMPLES[i], _grass_history[sample_index])
	_grass_cursor = (_grass_cursor + 1) % _grass_history.size()


## World-space bottom and effective radius shared by grass and pooled water.
func surface_contact() -> Vector4:
	var center: Vector3 = body.body_center()
	var down: float = body.body_extent(Vector3.DOWN)
	var radius := body_radius(form_id, volume_ratio)
	var spread := clampf(radius - down, 0.0, radius * 0.35)
	return Vector4(center.x, center.y - down, center.z, radius + spread)


func _clear_grass() -> void:
	if _grass_history.is_empty():
		return
	_grass_history.clear()
	_grass_cursor = 0
	for key in GRASS_SAMPLES:
		RenderingServer.global_shader_parameter_set(key, Vector4.ZERO)


func _enter_tree() -> void:
	if is_instance_valid(body):
		_bind_body()


func _exit_tree() -> void:
	_clear_grass()
	if _entities:
		_entities.destroy(entity)
		_entities = null
		entity = 0
	var binding: Objects = Objects.lookup(body)
	if binding:
		binding.release(self)


func _bind_body() -> void:
	if not Objects.lookup(body) and not Objects.bind(self, body, form_id, &"player"):
		push_error("Cannot bind player view")
		return
	var runtime := Runtime.find(self)
	if not runtime:
		return
	_entities = runtime.entities
	if _entities.alive(entity):
		_entities.write(entity, &"view", body.get_instance_id())
	else:
		entity = _entities.spawn({&"player": null, &"view": body.get_instance_id()}, "player")
		if not entity:
			push_error("Cannot register a second player in this world")
			return
	Objects.lookup(body).entity = entity


func request_form(id: String) -> bool:
	return evolution.is_empty() and _change_form(id, volume_ratio)


## F3 previews never teach a form or spend resources.
func debug_form(id: String) -> bool:
	if id == "water" and not evolution.is_empty() and not water_learned:
		return false
	return _change_form(id, volume_ratio)


func _change_form(id: String, ratio: float, inputs := [], learn := false) -> bool:
	if _committing or get_tree().paused or id == form_id or not profiles.has(id):
		return false
	var center := _placement(id, ratio)
	if not _fits(id, center, ratio):
		switch_blocked.emit(id)
		return false
	_committing = true
	var velocity: Vector3 = body.body_velocity()
	gel_time_left = 0.0
	water_pulse = 1.0 if id == "water" else 0.0
	if learn:
		_bag._remove_inputs(inputs)
		_cargo_mass_kg = _bag.inventory_summary().mass_kg
		learned_forms.append(id)
	_commit(id, center, velocity, ratio)
	transformed.emit(id, center)
	if learn:
		_bag._update_load()
	_committing = false
	return true


func refresh_motion() -> void:
	if not is_instance_valid(body):
		return
	var motion := Profiles.ground_motion(profiles[form_id], volume_ratio)
	if profiles[form_id].body_type == "soft":
		body.get_node("Slime").ground_motion = motion
	else:
		body.ground_motion = motion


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


func body_radius(id: String, ratio: float) -> float:
	return float(profiles[id].body.radius_m) * pow(maxf(ratio, MIN_BODY_RATIO), 1.0 / 3.0)


func _placement(id: String, ratio: float) -> Vector3:
	var center: Vector3 = body.body_center()
	if body.body_is_grounded():
		var radius := body_radius(id, ratio)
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
	parameters.shape = _body_scripts[id].occupancy_shape(profiles[id], maxf(ratio, MIN_BODY_RATIO))
	parameters.transform.origin = center
	parameters.exclude = [body.body_rid()]
	parameters.collision_mask = body.body_collision_mask()
	return get_world_3d().direct_space_state.intersect_shape(parameters, 1).is_empty()


func _commit(id: String, center: Vector3, velocity: Vector3, ratio: float,
		keep_visual := false) -> void:
	if controlled_resident:
		controlled_resident.get_parent().return_control()
	var next: Node3D = _body_scripts[id].new()
	next.setup(profiles[id], center, velocity, maxf(ratio, MIN_BODY_RATIO), _water)
	if keep_visual and next.has_method("inherit_visual_from"):
		next.inherit_visual_from(body)
	if keep_visual:
		rebuilding_body.emit(body)
	# Remove the old physics object before registering the replacement.
	if is_instance_valid(body):
		remove_child(body)
		body.queue_free()
	action_epoch += 1
	body = next
	form_id = id
	volume_ratio = ratio
	_bind_body()
	add_child(body)
	if id == "primitive":
		body.body_surface_material().set_shader_parameter("eye_offset", eye_offset)
	if id == "fire":
		body.get_node("Flames").intensity = burn_intensity
	body.set_cargo_load(_cargo_mass_kg)
	form_changed.emit(id, body)
