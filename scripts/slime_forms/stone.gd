extends RigidBody3D

signal contacted(collider: Object, normal: Vector3, incoming_velocity: Vector3)
signal landed(impact_speed_mps: float)

const RigidWaterBody := preload("res://scripts/environment/rigid_water_body.gd")
const Sounds := preload("res://data/GameAudio.tres")
const StoneArmor := preload("res://scripts/slime_forms/stone_armor.gd")
const StoneCore := preload("res://scripts/slime_forms/stone_core.gd")
const RockSurface := preload("res://scripts/slime_forms/rock_surface.gd")
const MIN_SUPPORT_NORMAL_Y := 0.55
const MIN_IMPACT_SPEED := 0.2

var _collider: CollisionShape3D
var _control: Dictionary
var ground_motion: Dictionary
var _water: Dictionary
var _buoyancy: RefCounted
var _underwater := false
var _dry_mass: float
var _radius: float
var _relative_density: float
var _water_drag: float
var _support_normal := Vector3.ZERO
var _support_id := 0
var _support_point := Vector3.ZERO
var _support_shape := -1
## Valid during the existing contacted signal, including compound shape identity.
var contact_point := Vector3.INF
var contact_shape := -1
var _core: StoneCore
var _rock: RockSurface.Surface
var _rebound_min_speed: float
var _jump_sound: AudioStreamPlayer3D
var _land_sound: AudioStreamPlayer3D
var _jump_audio := preload("res://scripts/audio/primitive_jump_audio.gd").new()


static func occupancy_shape(profile: Dictionary, volume_ratio: float) -> Shape3D:
	var shape := SphereShape3D.new()
	shape.radius = float(profile.body.radius_m) * pow(volume_ratio, 1.0 / 3.0)
	return shape


func _ready() -> void:
	set_process(_rock != null)


func _process(_delta: float) -> void:
	var up := _support_normal if body_is_grounded() else Vector3.UP
	_rock.align_to_support(basis.transposed() * up)


func _physics_process(delta: float) -> void:
	_underwater = _buoyancy != null and _buoyancy.step(delta)
	if not body_is_grounded():
		return
	var jump_pressed := Input.is_action_just_pressed("jump")
	if jump_pressed and not _underwater and float(_control.jump_speed_mps) > 0.0:
		apply_central_impulse(Vector3.UP * float(_control.jump_speed_mps) * _dry_mass)
		_jump_sound.play()
		_jump_audio.play(_jump_sound, true, _support_point, support_surface(), 1.0, self)
		_support_normal = Vector3.ZERO
		return
	_roll(delta, _underwater)


func touches_water() -> bool:
	return _underwater


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var was_grounded := body_is_grounded()
	_support_normal = Vector3.ZERO
	var landing_speed := 0.0
	var rebound_speed := 0.0
	var rebound_axis := Vector3.ZERO
	for index in state.get_contact_count():
		var normal := state.get_contact_local_normal(index)
		var incoming := state.get_contact_local_velocity_at_position(index)
		var impact_speed := -normal.dot(incoming)
		if normal.y >= MIN_SUPPORT_NORMAL_Y and normal.y > _support_normal.y:
			_support_normal = normal
			_support_id = state.get_contact_collider_id(index)
			_support_point = state.get_contact_collider_position(index)
			_support_shape = state.get_contact_collider_shape(index)
			landing_speed = impact_speed
		if impact_speed >= MIN_IMPACT_SPEED:
			_emit_contact.call_deferred(state.get_contact_collider_id(index), normal, incoming,
					state.get_contact_collider_position(index), state.get_contact_collider_shape(index))
		if _core != null:
			var other_velocity := state.get_contact_collider_velocity_at_position(index)
			var closing_speed := -normal.dot(incoming - other_velocity)
			if closing_speed > rebound_speed and closing_speed >= _rebound_min_speed:
				rebound_speed = closing_speed
				rebound_axis = normal
	if rebound_speed > 0.0:
		var local_axis := state.transform.basis.inverse() * rebound_axis
		_core.rebound.call_deferred(local_axis, rebound_speed)
	if not was_grounded and landing_speed >= MIN_IMPACT_SPEED:
		_emit_landing.call_deferred(landing_speed)


func setup(profile: Dictionary, center: Vector3, velocity: Vector3,
		volume_ratio: float, water: Dictionary) -> void:
	var body_config: Dictionary = profile.body
	set_meta(&"surface_material", &"ice" if profile.id == "ice" else &"rock")
	collision_layer = int(body_config.collision_layer)
	_control = profile.control
	ground_motion = preload("res://scripts/slime_forms/profile.gd").ground_motion(profile, volume_ratio)
	_water = water
	_relative_density = body_config.relative_density
	_water_drag = body_config.water_drag
	_dry_mass = float(body_config.mass_kg) * volume_ratio
	top_level = true
	position = center
	mass = _dry_mass
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = body_config.linear_damp
	angular_damp = body_config.angular_damp
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 8
	can_sleep = false
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = body_config.friction
	physics_material_override.bounce = body_config.bounce

	var shape := occupancy_shape(profile, volume_ratio) as SphereShape3D
	_radius = shape.radius
	_collider = CollisionShape3D.new()
	_collider.shape = shape
	add_child(_collider)
	_add_visual(profile.visual)
	var impact := "stone_land"
	if profile.id == "ice":
		impact = "ice_land"
	elif profile.visual.has("solid"):
		impact = "rock_land"
	_land_sound = Sounds.voice(self, "LandSound", impact)
	_land_sound.unit_size = 8.0
	if float(_control.jump_speed_mps) > 0.0:
		_jump_sound = Sounds.voice(self, "JumpSound", "stone_jump")
		_jump_sound.unit_size = 8.0
	linear_velocity = velocity
	angular_velocity = Vector3.UP.cross(velocity) / _radius
	_configure_buoyancy()


func _add_visual(visual: Dictionary) -> void:
	if visual.has("solid"):
		_rock = RockSurface.build(visual.solid, _radius)
		add_child(_rock)
		return
	var armor := StoneArmor.build(visual.armor, _radius)
	armor.name = "StoneArmor"
	add_child(armor)
	_core = StoneCore.new()
	_core.name = "StoneCore"
	_core.setup(visual.core, visual.blink, visual.impact, _radius)
	_rebound_min_speed = visual.impact.threshold_mps
	add_child(_core)


func inherit_visual_from(previous: Node3D) -> void:
	quaternion = previous.quaternion
	if _core != null:
		_core.restore_state(previous.get_node("StoneCore").capture_state())


func weather_water_level() -> float:
	return _buoyancy.surface_level() if _buoyancy else -INF


func body_center() -> Vector3:
	return global_position


func body_velocity() -> Vector3:
	return linear_velocity


func body_extent(_direction: Vector3) -> float:
	return _radius


func body_is_grounded() -> bool:
	return _support_normal != Vector3.ZERO


func support_surface() -> Dictionary:
	if not body_is_grounded() or not is_instance_id_valid(_support_id):
		return {}
	return preload("res://scripts/environment/world_surface.gd").sample(
			instance_from_id(_support_id), _support_point, _support_shape)


func body_rid() -> RID:
	return get_rid()


func body_collision_mask() -> int:
	return collision_mask


func rider_charge() -> float:
	return 0.0


func rider_push_active() -> bool:
	return linear_velocity.y > 1.5


func support_rider(at: Vector3, _radius_m: float, reaction: Vector3) -> void:
	apply_force(reaction, at - global_position)


func set_cargo_load(mass_kg: float) -> void:
	# A rigid shell's displacement is fixed while cargo adds weight.
	mass = _dry_mass + mass_kg
	_configure_buoyancy()


func loaded_buoyancy_density() -> float:
	return _relative_density * mass / _dry_mass


func _configure_buoyancy() -> void:
	if _water.is_empty():
		return
	_buoyancy = RigidWaterBody.new()
	_buoyancy.configure(self, _collider, _water, loaded_buoyancy_density(), _water_drag, null)


func _roll(delta: float, underwater: bool) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if get_tree().get_first_node_in_group("crest_helm"):
		input = Vector2.ZERO
	var tangent_velocity := linear_velocity.slide(_support_normal)
	var braking := float(_control.braking_mps2) * delta
	var steering_rate := float(_control.steering_mps2)
	if not underwater:
		braking *= ground_motion.brake
		steering_rate *= ground_motion.turn
	if input.is_zero_approx():
		apply_central_impulse(-tangent_velocity.limit_length(braking) * _dry_mass)
		return

	var direction := Vector3(input.x, 0.0, input.y)
	var camera := get_viewport().get_camera_3d()
	if camera != null and camera.has_method("movement_basis"):
		direction = camera.movement_basis() * direction
	direction = direction.slide(_support_normal).normalized()
	var speed := float(_control.speed_mps) * input.length()
	var acceleration := float(_control.acceleration_mps2)
	if underwater:
		speed *= float(_control.underwater_speed_ratio)
		acceleration = float(_control.underwater_acceleration_mps2)
	else:
		speed *= ground_motion.speed
		acceleration *= ground_motion.start

	var along := tangent_velocity.dot(direction)
	var drive := direction * clampf(speed - along, -braking, acceleration * delta)
	var lateral_velocity := tangent_velocity - along * direction
	var steering := -lateral_velocity.limit_length(steering_rate * delta)
	apply_central_impulse((drive + steering) * _dry_mass)


func _emit_contact(collider_id: int, normal: Vector3, incoming: Vector3, point: Vector3, shape: int) -> void:
	var collider := instance_from_id(collider_id)
	if is_inside_tree() and is_instance_valid(collider):
		contact_point = point
		contact_shape = shape
		contacted.emit(collider, normal, incoming)
		contact_point = Vector3.INF
		contact_shape = -1


func _emit_landing(speed: float) -> void:
	if is_inside_tree():
		if speed > 1.0:
			_land_sound.volume_db = _land_sound.get_meta(&"mix_db") + linear_to_db(clampf(speed / 6.0, 0.25, 1.0))
			_land_sound.play()
			_jump_audio.play(_land_sound, false, _support_point, support_surface(), minf(speed / 6.0, 1.0), self)
		landed.emit(speed)
