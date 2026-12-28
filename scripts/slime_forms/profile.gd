extends RefCounted

const TABLE := preload("res://data/SlimeFormTable.tres")
const StoneArmor := preload("res://scripts/slime_forms/stone_armor.gd")
const StoneCore := preload("res://scripts/slime_forms/stone_core.gd")
const RockSurface := preload("res://scripts/slime_forms/rock_surface.gd")
const BODY_RANGES := {
	"collision_layer": [1, PhysicsLayers.ALL],
	"radius_m": [0.01, 10.0],
	"mass_kg": [0.01, 10000.0],
}
const CAMERA_RANGES := {
	"distance_m": [0.1, 100.0],
	"pitch_deg": [10.0, 80.0],
	"fov_deg": [1.0, 179.0],
	"follow_rate": [0.01, 100.0],
	"transition_s": [0.0, 10.0],
}
const SOFT_BODY := {
	"simulation_precision": [1, 100], "linear_stiffness": [0.0, 1.0],
	"pressure": [0.0, 100.0], "damping": [0.0, 1.0], "drag": [0.0, 1.0],
	"relative_density": [0.01, 10.0], "water_drag": [0.0, 100.0], "buoyancy_gain": [0.0, 10.0],
	"landing_restitution": [0.0, 1.0], "landing_absorb_s": [0.0, 10.0],
}
const SOFT_CONTROL := {
	"target_speed_mps": [0.01, 100.0], "accel_mps2": [0.01, 300.0], "brake_mps2": [0.0, 300.0],
	"turn_accel_mps2": [0.01, 300.0], "squeeze_speed_mps": [0.01, 20.0],
	"squeeze_ground_accel_mps2": [0.0, 300.0], "squeeze_blend_rate": [0.01, 100.0],
	"dive_accel_mps2": [0.01, 300.0],
	"jump_charge_s": [0.05, 10.0], "jump_charge_exponent": [0.01, 10.0],
	"ground_margin_m": [0.0, 1.0], "jump_support_margin_m": [0.0, 1.0],
	"jump_max_rising_speed_mps": [0.0, 10.0],
}
const RIGID_BODY := {
	"friction": [0.0, 1.0], "bounce": [0.0, 1.0], "linear_damp": [0.0, 100.0],
	"angular_damp": [0.0, 100.0], "relative_density": [0.01, 30.0], "water_drag": [0.0, 100.0],
}
const RIGID_CONTROL := {
	"speed_mps": [0.01, 100.0], "acceleration_mps2": [0.01, 300.0], "braking_mps2": [0.01, 300.0],
	"steering_mps2": [0.01, 300.0], "jump_speed_mps": [0.0, 100.0],
	"underwater_speed_ratio": [0.01, 1.0], "underwater_acceleration_mps2": [0.01, 300.0],
}


static func ground_motion(profile: Dictionary, ratio: float) -> Dictionary:
	var result := {"start": 1.0, "turn": 1.0, "brake": 1.0, "speed": 1.0}
	var limits: Dictionary = profile.get("volume_motion", {})
	if not limits.is_empty():
		var endpoint: Dictionary = limits.small if ratio < 1.0 else limits.large
		var weight := minf(absf(ratio - 1.0) / 0.8, 1.0)
		for key in limits.standard:
			result[key] = lerpf(limits.standard[key], endpoint[key], weight)
	return result


static func load_form(id: String) -> Dictionary:
	var form := TABLE.find_form(id)
	if form == null:
		return _invalid(id, "$", "expected a SlimeFormData resource")
	var row := form.to_row()
	if id == "primitive" and row.get("material") is Dictionary and row.get("control") is Dictionary:
		row.material.color = "#dce4e6"
		row.control.squeeze_enabled = false
	return validate(id, row)


static func validate(id: String, profile: Dictionary) -> Dictionary:
	if profile.get("id") != id:
		return _invalid(id, "id", "expected the requested form id")
	if not profile.get("inventory_slots") is int or profile.inventory_slots not in range(1, 9):
		return _invalid(id, "inventory_slots", "expected 1 to 8 slots")
	if profile.get("body_type") not in ["soft", "rigid"]:
		return _invalid(id, "body_type", "expected soft or rigid")
	if profile.has("food_kind") and (not profile.food_kind is String or profile.food_kind.is_empty()):
		return _invalid(id, "food_kind", "expected a growth item ID")
	for section in ["body", "control", "camera"]:
		if typeof(profile.get(section)) != TYPE_DICTIONARY:
			return _invalid(id, section, "expected an object")
	var bad_field := invalid_number(profile.body, BODY_RANGES)
	if not bad_field.is_empty():
		return _invalid(id, "body." + bad_field, "missing number or out of range")
	bad_field = invalid_number(profile.camera, CAMERA_RANGES)
	if not bad_field.is_empty():
		return _invalid(id, "camera." + bad_field, "missing number or out of range")
	var soft := String(profile.body_type) == "soft"
	if id in ["stone", "rock"] and not invalid_number(profile.body, {"relative_density": [1.001, 30.0]}).is_empty():
		return _invalid(id, "body.relative_density", "stone must sink in water")
	var checks := {"body": SOFT_BODY if soft else RIGID_BODY, "control": SOFT_CONTROL if soft else RIGID_CONTROL}
	for section: String in checks:
		bad_field = invalid_number(profile[section], checks[section])
		if not bad_field.is_empty():
			return _invalid(id, section + "." + bad_field, "missing number or out of range")
	if soft:
		if typeof(profile.control.get("squeeze_enabled")) != TYPE_BOOL:
			return _invalid(id, "control.squeeze_enabled", "expected true or false")
		if typeof(profile.get("material")) != TYPE_DICTIONARY:
			return _invalid(id, "material", "expected an object")
		var shader: Variant = profile.material.get("shader")
		if typeof(shader) != TYPE_STRING or not ResourceLoader.exists(shader, "Shader"):
			return _invalid(id, "material.shader", "expected a shader resource path")
		if profile.material.has("lens_strength"):
			if not invalid_number(profile.material, {"lens_strength": [0.01, 1.0]}).is_empty():
				return _invalid(id, "material.lens_strength", "expected a refraction strength in [0.01, 1]")
		var color: Variant = profile.material.get("color")
		if typeof(color) != TYPE_STRING or not Color.html_is_valid(color):
			return _invalid(id, "material.color", "expected an HTML color")
		if not invalid_number(profile.material, {"roughness": [0.0, 1.0]}).is_empty():
			return _invalid(id, "material.roughness", "missing number or out of range")
	else:
		if typeof(profile.get("visual")) != TYPE_DICTIONARY:
			return _invalid(id, "visual", "expected an object")
		if profile.visual.has("solid"):
			if typeof(profile.visual.solid) != TYPE_DICTIONARY:
				return _invalid(id, "visual.solid", "expected an object")
			bad_field = RockSurface.invalid_field(profile.visual.solid)
			if not bad_field.is_empty():
				return _invalid(id, "visual.solid." + bad_field, "invalid rock surface configuration")
			return profile
		for section in ["armor", "core", "blink", "impact"]:
			if typeof(profile.visual.get(section)) != TYPE_DICTIONARY:
				return _invalid(id, "visual." + section, "expected an object")
		bad_field = StoneArmor.invalid_field(profile.visual.armor)
		if not bad_field.is_empty():
			return _invalid(id, "visual.armor." + bad_field, "invalid armor configuration")
		bad_field = StoneCore.invalid_field(profile.visual.core, profile.visual.blink, profile.visual.impact)
		if not bad_field.is_empty():
			return _invalid(id, "visual." + bad_field, "invalid core configuration")
	return profile


static func invalid_number(section: Dictionary, ranges: Dictionary) -> String:
	for field: String in ranges:
		var value: Variant = section.get(field)
		var limits: Array = ranges[field]
		if typeof(value) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(value) \
				or value < limits[0] or value > limits[1]:
			return field
	return ""


static func _invalid(id: String, field: String, detail: String) -> Dictionary:
	push_error("Slime form %s at %s: %s" % [id, field, detail])
	return {}
