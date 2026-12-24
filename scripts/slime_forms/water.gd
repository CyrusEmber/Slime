extends Node3D

signal landed(impact_speed_mps: float)

const Preset := preload("res://scripts/gen/preset.gd")
const Sounds := preload("res://data/GameAudio.tres")
static var _rest_points := PackedVector3Array()
static var _cells := PackedInt32Array()

var _slime: SoftBody3D
var _jump_audio: RefCounted
var _spawn_center := Vector3.ZERO
var _lens_strength := 0.0


func setup(
		profile: Dictionary, center: Vector3, velocity: Vector3, volume_ratio: float,
		water: Dictionary
) -> void:
	_spawn_center = center
	_slime = Preset.build("player_cage") as SoftBody3D
	_slime.set_meta(&"surface_material", &"water" if profile.id == "water" else &"gel")
	set_meta(&"surface_material", _slime.get_meta(&"surface_material"))
	_slime.set_drive(Vector3.RIGHT, 1.0, 1.0)
	var jump := _slime.get_node("JumpSound") as AudioStreamPlayer3D
	var land := _slime.get_node("SquishSound") as AudioStreamPlayer3D
	var elemental: bool = profile.id in ["water", "fire"]
	Sounds.bind_voice(jump, profile.id + "_jump" if elemental else "jump")
	Sounds.bind_voice(land, profile.id + "_land" if elemental else "squish")
	if profile.id == "primitive":
		_jump_audio = preload("res://scripts/audio/primitive_jump_audio.gd").new()
		_slime.support_sound.connect(_jump_audio.play.bind(self))
	var body: Dictionary = profile.body
	_slime.collision_layer = int(body.collision_layer)
	if not _set_volume(_slime, _radius(profile, volume_ratio)):
		push_error("Invalid player tetrahedral mesh")
		return
	_slime.resist_folds = true
	_slime.total_mass = float(body.mass_kg) * volume_ratio
	_slime.simulation_precision = int(body.simulation_precision)
	_slime.linear_stiffness = float(body.linear_stiffness)
	_slime.pressure_coefficient = float(body.pressure)
	_slime.damping_coefficient = float(body.damping)
	_slime.drag_coefficient = float(body.drag)
	_slime.relative_density = float(body.relative_density)
	_slime.landing_restitution = float(body.landing_restitution)
	_slime.landing_absorb_time = float(body.landing_absorb_s)
	var water_settings := water.duplicate()
	if not water_settings.is_empty():
		water_settings["pressure"] = float(body.pressure)
		water_settings["drag"] = float(body.water_drag)
		water_settings["buoyancy_gain"] = float(body.buoyancy_gain)
	if profile.id == "water" and water.has("width") and water.has("entry_z") and water.has("ramp_end_z"):
		var width := float(water.width)
		var near_edge := float(water.entry_z)
		var far_edge := float(water.ramp_end_z)
		water_settings["dive_area"] = water.get("valley_area", Rect2(-width * 0.5, far_edge, width, near_edge - far_edge))
		water_settings["dive_accel_mps2"] = float(profile.control.dive_accel_mps2)
	_slime.configure_water(water_settings)
	_slime.set_spawn_velocity(velocity)
	_configure_controls(profile.control)
	if profile.id == "fire":
		_slime.crawl_enabled = false
	var surface: Dictionary = profile.material
	var material := ShaderMaterial.new()
	material.shader = load(water.get("slime_shader", surface.shader)) as Shader
	if profile.id == "fire":
		material.shader = preload("res://assets/shaders/slime_fire.gdshader")
		var flames := preload("res://scripts/slime_forms/flames.gd").new()
		flames.name = "Flames"
		flames.setup(material, _radius(profile, volume_ratio))
		add_child(flames)
	material.set_shader_parameter("base_color", Color("e63812") if profile.id == "fire" else Color(surface.color))
	material.set_shader_parameter("roughness", float(surface.get("roughness", 0.09)))
	_slime.set_surface_override_material(0, material)
	# A clear lens is represented once in the camera's optical list. The
	# soft body still owns collision, simulation and the material state.
	if water.has("slime_shader") and surface.has("lens_strength"):
		_lens_strength = surface.lens_strength
		material.set_shader_parameter("clear_shell", true)
		add_to_group(preload("res://scripts/environment/optical_layers.gd").GROUP)
	_slime.landed.connect(landed.emit)
	add_child(_slime)


func optical_field(view: Transform3D) -> PackedVector4Array:
	# Fit the projected ellipse to the deformed skin each frame. Jolt
	# updates world vertices without changing the node transform.
	var points := body_surface_points()
	if points.is_empty():
		return PackedVector4Array()
	var origin := body_center()
	var bounds := AABB()
	for point in points:
		bounds = bounds.expand(view.basis * (point - origin))
	var axes := bounds.size * 0.5
	var radius := maxf(axes.x, axes.y)
	if radius <= 0.0:
		return PackedVector4Array()
	var at := view * origin + bounds.get_center()
	return PackedVector4Array([
		Vector4(at.x, at.y, at.z, radius),
		Vector4(axes.x, axes.y, axes.z, 0.0),
		Vector4.ZERO,
		Vector4(0, 0, -1, _lens_strength),
	])


func _enter_tree() -> void:
	_slime.position = to_local(_spawn_center)


func _ready() -> void:
	# Godot 4.7.2 Jolt copies the configured point radius when leaving a space.
	# Reattach before the first simulation step.
	if ProjectSettings.get_setting_with_override("physics/3d/physics_engine") == "Jolt Physics":
		var rid := _slime.get_physics_rid()
		var space := PhysicsServer3D.soft_body_get_space(rid)
		PhysicsServer3D.soft_body_set_space(rid, RID())
		PhysicsServer3D.soft_body_set_space(rid, space)
	if DisplayServer.get_name() != "headless":
		var skin := preload("res://scripts/slime_forms/gel_skin.gd").new()
		skin.name = "GelSkin"
		add_child(skin)
		skin.bind(_slime, body_surface_material())


func body_center() -> Vector3:
	# Jolt may still expose local vertices during a second rebuild in the same tick.
	if not _slime.is_inside_tree() or not _slime._initialized:
		return _spawn_center
	return _slime.body_center()


func body_velocity() -> Vector3:
	return _slime.body_velocity()


func body_extent(direction: Vector3) -> float:
	return _slime.body_extent(direction)


func body_is_grounded() -> bool:
	return _slime.is_grounded()


func support_surface() -> Dictionary:
	return _slime.support_surface()


func touches_water() -> bool:
	return _slime.touches_water()


func body_rid() -> RID:
	return _slime.get_physics_rid()


func body_collision_mask() -> int:
	return _slime.collision_mask


func set_cargo_load(mass_kg: float) -> void:
	# The inventory occupies space inside the existing envelope.
	_slime.set_cargo_load(mass_kg, 0.0, 0.0)


func loaded_buoyancy_density() -> float:
	return _slime.loaded_buoyancy_density()


func body_surface_points(previous: bool = false) -> PackedVector3Array:
	return _slime.body_surface_points(previous)


func body_surface_mesh() -> Mesh:
	return _slime.mesh


func body_surface_material() -> ShaderMaterial:
	return _slime.get_surface_override_material(0) as ShaderMaterial


func rider_charge() -> float:
	return _slime.jump_charge_fraction()


func rider_push_active() -> bool:
	var since: int = Engine.get_physics_frames() - _slime.last_jump_frame
	return since <= ceili(0.16 * Engine.physics_ticks_per_second)


func support_rider(at: Vector3, radius: float, reaction: Vector3) -> void:
	_slime.support_rider(at, radius, reaction)


func apply_cargo_impact(at: Vector3, reaction_velocity: Vector3) -> void:
	_slime.apply_cargo_impact(at, reaction_velocity)


func _configure_controls(control: Dictionary) -> void:
	_slime.target_speed = float(control.target_speed_mps)
	_slime.accel = float(control.accel_mps2)
	_slime.movement_brake_accel = float(control.brake_mps2)
	_slime.movement_turn_accel = float(control.turn_accel_mps2)
	_slime.crawl_enabled = bool(control.squeeze_enabled)
	_slime.squeeze_speed = float(control.squeeze_speed_mps)
	_slime.squeeze_ground_accel = float(control.squeeze_ground_accel_mps2)
	_slime.squeeze_blend_rate = float(control.squeeze_blend_rate)
	_slime.jump_charge_time = float(control.jump_charge_s)
	_slime.jump_charge_exponent = float(control.jump_charge_exponent)
	_slime.ground_contact_margin = float(control.ground_margin_m)
	_slime.jump_support_margin = float(control.jump_support_margin_m)
	_slime.jump_max_rising_speed = float(control.jump_max_rising_speed_mps)


static func occupancy_shape(profile: Dictionary, volume_ratio: float) -> Shape3D:
	var shape := SphereShape3D.new()
	shape.radius = _radius(profile, volume_ratio)
	return shape


static func _radius(profile: Dictionary, volume_ratio: float) -> float:
	return float(profile.body.radius_m) * pow(volume_ratio, 1.0 / 3.0)


static func _set_volume(cage: SoftBody3D, radius: float) -> bool:
	if _cells.is_empty():
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/player_tets.json"))
		_rest_points = PackedFloat32Array(data.points).to_byte_array().to_vector3_array()
		_cells = PackedInt32Array(data.cells)
	var scale_factor := radius * 2.0
	var points := _rest_points
	if not is_equal_approx(scale_factor, 1.0):
		points = Transform3D(Basis.from_scale(Vector3.ONE * scale_factor), Vector3.ZERO) * points
	return cage.set_tetrahedra(points, _cells)
