extends Area3D

## Keep attack queries on the outer area. The slightly inset solid lets
## the soft skin register the incoming speed before contact slows it.
const RESTITUTION := 0.65
const BRAKE_MPS2 := 4.0
const JOULES_PER_HP := 3.5

var mass_kg: float
var walk_velocity := Vector3.ZERO
var recoil := Vector3.ZERO
var _solid := StaticBody3D.new()
var _collider := CollisionShape3D.new()
var _hurtbox: CollisionShape3D
var _standing: Transform3D
var _lying := false


func add_solid(hitbox: CollisionShape3D, mass: float, surface: StringName = &"hard") -> void:
	set_meta(&"impact_material", surface)
	_solid.set_meta(&"impact_material", surface)
	# Hit stop suspends animation and recoil, never contact queries.
	_hurtbox = hitbox
	_standing = hitbox.transform
	disable_mode = DISABLE_MODE_KEEP_ACTIVE
	_solid.disable_mode = DISABLE_MODE_KEEP_ACTIVE
	mass_kg = mass
	_solid.collision_layer = PhysicsLayers.IMPACT_SOLID
	_solid.collision_mask = PhysicsLayers.NONE
	_collider.shape = hitbox.shape
	_collider.transform = hitbox.transform
	_collider.scale *= 0.9
	_solid.add_child(_collider)
	add_child(_solid)
	set_physics_process(false)


## Only the attack area follows the visual onto the mattress. Keep the
## path anchor at the bedside for the return trip and leave the aisle clear.
func pose_hurtbox(asleep: bool, bed := Transform3D.IDENTITY) -> void:
	if _lying == asleep:
		return
	_lying = asleep
	_hurtbox.transform = transform.affine_inverse() * bed * _standing if asleep else _standing


func set_solid(active: bool) -> void:
	_solid.collision_layer = PhysicsLayers.IMPACT_SOLID if active else PhysicsLayers.NONE


func impact_velocity() -> Vector3:
	return walk_velocity + recoil


func closing_speed(velocity: Vector3, normal: Vector3) -> float:
	return maxf(0.0, (impact_velocity() - velocity).dot(normal))


func _effective_mass(player_mass: float, normal: Vector3) -> float:
	# The target stays grounded. Only the horizontal part of the impulse
	# changes its velocity, so use the same projection in the inverse mass.
	var horizontal := normal.slide(Vector3.UP)
	return 1.0 / (1.0 / player_mass + horizontal.length_squared() / mass_kg)


func impact_damage(player_mass: float, speed: float, normal: Vector3) -> float:
	if speed < 1.0:
		return 0.0
	return 0.5 * _effective_mass(player_mass, normal) * speed * speed / JOULES_PER_HP


func health_text(remaining: float, maximum: int, show_empty := false) -> String:
	if remaining != floorf(remaining):
		return "%.2f / %d" % [maxf(0.01, remaining), maximum]
	var dots := "●".repeat(int(remaining))
	return dots + "○".repeat(maximum - int(remaining)) if show_empty else dots


func exchange_impulse(player_mass: float, closing_speed: float, normal: Vector3) -> Vector3:
	var impulse := (1.0 + RESTITUTION) * closing_speed * _effective_mass(player_mass, normal)
	recoil = impact_velocity() - normal.slide(Vector3.UP) * (impulse / mass_kg)
	walk_velocity = Vector3.ZERO
	set_physics_process(true)
	return normal * impulse


func _physics_process(delta: float) -> void:
	var next := recoil.move_toward(Vector3.ZERO, BRAKE_MPS2 * delta)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _collider.shape
	query.transform = _collider.global_transform
	query.motion = (recoil + next) * (0.5 * delta)
	query.collision_mask = PhysicsLayers.WORLD
	var travel := get_world_3d().direct_space_state.cast_motion(query)
	global_position += query.motion * travel[0]
	recoil = next if travel[0] == 1.0 else Vector3.ZERO
	if recoil.is_zero_approx():
		set_physics_process(false)
