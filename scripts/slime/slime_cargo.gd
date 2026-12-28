extends Node3D

## Owns the shoreline balls and transfers their load while one is carried.
const RigidWaterBody := preload("res://scripts/environment/rigid_water_body.gd")
const CargoMotion := preload("res://scripts/slime/slime_cargo_motion.gd")
const Sounds := preload("res://data/GameAudio.tres")
const REACH := 1.12
const ENTRY_DURATION := 0.22
const RELEASE_CLEARANCE := 0.06
const SPIT_SPEED := 3.3

class CargoBall extends RigidBody3D:
	var material_name: String
	var color: Color
	var water_body: RefCounted

var balls: Array[CargoBall] = []
var carried_ball: CargoBall
var release_blocked := false
var _player: SoftBody3D
var _shape: SphereShape3D
var _volume: float
var _shell: ShaderMaterial
var _swallow_requested := false
var _spit_requested := false
var _previous_center := Vector3.ZERO
var _entry_offset := Vector3.ZERO
var _entry_left := 0.0
var _motion := CargoMotion.new()
var _swallow_sound: AudioStreamPlayer3D


func configure(island: Node3D, config: Dictionary, water: Dictionary) -> void:
	_swallow_sound = Sounds.voice(self, "Swallow", "swallow")
	_shape = SphereShape3D.new()
	_shape.radius = float(config["radius_m"])
	_volume = 4.0 / 3.0 * PI * pow(_shape.radius, 3.0)
	var water_density: float = _player.total_mass / (float(water["density"]) * _player.volume())
	var level := float(water["level"])
	var sphere := SphereMesh.new()
	sphere.radius = _shape.radius
	sphere.height = 2.0 * _shape.radius
	sphere.radial_segments = 24
	sphere.rings = 12
	for preset: Dictionary in config["balls"]:
		var ball := CargoBall.new()
		ball.collision_layer = PhysicsLayers.SOLID_WORLD
		ball.material_name = preset["material"]
		ball.name = ball.material_name + "Ball"
		ball.color = Color(preset["color"])
		var density := float(preset["density"])
		ball.mass = density * water_density * _volume
		ball.linear_damp = 0.65
		ball.angular_damp = 1.6
		ball.physics_material_override = PhysicsMaterial.new()
		ball.physics_material_override.bounce = float(preset["bounce"])
		ball.continuous_cd = true
		var collider := CollisionShape3D.new()
		collider.shape = _shape
		ball.add_child(collider)
		var marker := MeshInstance3D.new()
		marker.mesh = sphere
		var surface := StandardMaterial3D.new()
		surface.albedo_color = ball.color
		surface.roughness = lerpf(0.85, 0.34, float(preset["bounce"]))
		marker.material_override = surface
		ball.add_child(marker)
		var xz: Array = preset["xz"]
		var floor_height: float = island.height_at(xz[0], xz[1])
		ball.position = Vector3(xz[0], maxf(floor_height, level) + _shape.radius + 0.035, xz[1])
		ball.water_body = RigidWaterBody.new()
		ball.water_body.configure(ball, collider, water, density, 5.0, island.get_node_or_null("Ripples"))
		add_child(ball)
		balls.append(ball)


func attach_player(player: SoftBody3D, spawn: Vector3) -> void:
	_player = player
	_shell = player.get_surface_override_material(0)
	_motion.configure(player.mesh)
	_previous_center = spawn
	release_blocked = false
	if carried_ball != null:
		carried_ball.global_position = spawn
		_entry_left = 0.0
		_motion.reset(spawn, Vector3.ZERO, _shape.radius)
		_apply_load()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.is_action_pressed("cargo_collect"):
		_swallow_requested = true
	elif event.is_action_pressed("cargo_release"):
		_spit_requested = true
	else:
		return
	get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	var center: Vector3 = _player.body_center()
	var velocity := (center - _previous_center) / delta
	_previous_center = center
	if _swallow_requested and carried_ball == null:
		_swallow(center)
	if _spit_requested and carried_ball != null:
		_spit(center, velocity)
	_swallow_requested = false
	_spit_requested = false
	for ball in balls:
		if ball != carried_ball:
			ball.water_body.step(delta)
	if carried_ball != null:
		_move_carried_ball(center, velocity, delta)


func _move_carried_ball(center: Vector3, body_velocity: Vector3, delta: float) -> void:
	if _entry_left > 0.0:
		_entry_left = maxf(0.0, _entry_left - delta)
		_motion.reset(center + _entry_offset * pow(_entry_left / ENTRY_DURATION, 2.0),
				body_velocity, _shape.radius)
	else:
		var bounce := clampf(carried_ball.physics_material_override.bounce, 0.28, 0.70)
		_motion.step(_player.body_surface_points(), _player.body_surface_points(true),
				center, body_velocity, _shape.radius, bounce, delta)
		if not _motion.reaction_velocity.is_zero_approx():
			_player.apply_cargo_impact(_motion.impact_point, _motion.reaction_velocity)
	var at := _motion.position
	carried_ball.global_position = at
	carried_ball.visible = _entry_left > 0.0 and at.distance_squared_to(center) > 0.10
	_shell.set_shader_parameter("cargo_sphere", Vector4(at.x, at.y, at.z, _motion.visible_radius))


func _swallow(center: Vector3) -> void:
	var nearest := REACH * REACH
	for ball in balls:
		var distance := center.distance_squared_to(ball.global_position)
		if distance > nearest:
			continue
		var ray := PhysicsRayQueryParameters3D.create(center, ball.global_position, PhysicsLayers.WORLD)
		ray.exclude = [_player.get_physics_rid(), ball.get_rid()]
		if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			carried_ball = ball
			nearest = distance
	if carried_ball == null:
		return
	carried_ball.freeze = true
	carried_ball.collision_layer = PhysicsLayers.NONE
	carried_ball.collision_mask = PhysicsLayers.NONE
	carried_ball.linear_velocity = Vector3.ZERO
	carried_ball.angular_velocity = Vector3.ZERO
	_entry_offset = carried_ball.global_position - center
	_entry_left = ENTRY_DURATION
	_apply_load()
	_swallow_sound.global_position = center
	_swallow_sound.play()


func _apply_load() -> void:
	var restitution := 0.0
	if carried_ball.material_name == "Elastic":
		restitution = carried_ball.physics_material_override.bounce
	_player.set_cargo_load(carried_ball.mass, _volume, restitution)
	_shell.set_shader_parameter("cargo_color", carried_ball.color)


func _spit(center: Vector3, velocity: Vector3) -> void:
	var camera := get_viewport().get_camera_3d()
	var forward := -camera.global_basis.z
	forward.y = 0.0
	var direction := (forward.normalized() + Vector3.UP * 0.28).normalized()
	var distance: float = _player.body_extent(direction) + _shape.radius + RELEASE_CLEARANCE
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _shape
	query.collision_mask = PhysicsLayers.WORLD
	query.exclude = [_player.get_physics_rid(), carried_ball.get_rid()]
	query.transform.origin = center + direction * distance
	var space := get_world_3d().direct_space_state
	release_blocked = not space.intersect_shape(query, 1).is_empty()
	if not release_blocked:
		query.transform.origin = center
		query.motion = direction * distance
		release_blocked = space.cast_motion(query)[0] < 1.0
	if release_blocked:
		return
	carried_ball.global_position = center + direction * distance
	carried_ball.visible = true
	carried_ball.collision_layer = PhysicsLayers.SOLID_WORLD
	carried_ball.collision_mask = PhysicsLayers.WORLD
	carried_ball.freeze = false
	carried_ball.linear_velocity = velocity + direction * SPIT_SPEED
	carried_ball = null
	_player.set_cargo_load(0.0, 0.0, 0.0)
	_shell.set_shader_parameter("cargo_sphere", Vector4.ZERO)
