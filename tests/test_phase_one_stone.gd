extends SceneTree

const Stone := preload("res://scripts/slime_forms/stone.gd")
const Profiles := preload("res://scripts/slime_forms/profile.gd")

var _wall: StaticBody3D
var _wall_impact := 0.0
var _landed_speed := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var profile := Profiles.load_form("stone")
	_add_box(Vector3(0.0, -0.5, 0.0), Vector3(80.0, 1.0, 20.0))
	_wall = _add_box(Vector3(14.0, 1.0, 0.0), Vector3(0.5, 2.0, 4.0))
	var radius: float = profile.body.radius_m
	var stone := Stone.new()
	stone.setup(profile, Vector3(0.0, radius + 0.04, 0.0), Vector3.ZERO, 1.0, {})
	stone.contacted.connect(_on_contact)
	stone.landed.connect(_on_landing)
	root.add_child(stone)
	await _wait_ticks(18)

	var settled := stone.body_center()
	Input.action_press("crawl")
	await _wait_ticks(25)
	Input.action_release("crawl")
	var ignored_crawl := stone.body_center().distance_to(settled) < 0.01
	ignored_crawl = ignored_crawl and is_equal_approx(stone.body_extent(Vector3.RIGHT), radius)

	Input.action_press("jump")
	await _wait_ticks(3)
	var takeoff_speed := stone.body_velocity().y
	Input.action_release("jump")
	await _wait_ticks(55)
	var jump_ok := takeoff_speed > 2.3 and stone.body_is_grounded() and _landed_speed > 2.0

	var original_basis := stone.global_basis
	var speed := 0.0
	var time_to_speed := INF
	var rolling_spin := 0.0
	Input.action_press("move_right")
	for tick in range(1, 250):
		await physics_frame
		speed = maxf(speed, stone.body_velocity().x)
		if speed >= 4.4 and is_inf(time_to_speed):
			time_to_speed = float(tick) / Engine.physics_ticks_per_second
			rolling_spin = -stone.angular_velocity.z * radius
	Input.action_release("move_right")

	var visual := stone.get_node("StoneArmor/RockPlates") as MeshInstance3D
	var material := visual.mesh.surface_get_material(0) as ShaderMaterial
	var armor_material: Dictionary = profile.visual.armor.material
	var material_ok := material.shader.resource_path == String(armor_material.shader)
	material_ok = material_ok and is_equal_approx(
			material.get_shader_parameter("roughness"), armor_material.roughness)
	material_ok = material_ok and visual.global_basis.orthonormalized().is_equal_approx(stone.global_basis)
	var rolling := rolling_spin >= 4.0 and not original_basis.is_equal_approx(stone.global_basis)
	var impact_ok := _wall_impact >= 4.0 and stone.body_center().x < _wall.position.x
	var passed := (ignored_crawl and jump_ok and rolling and impact_ok and material_ok
			and time_to_speed > 1.0)
	print("stone_speed_mps=%.3f time_to_4_4_s=%.3f rolling_mps=%.3f jump_mps=%.3f impact_mps=%.3f" %
			[speed, time_to_speed, rolling_spin, takeoff_speed, _wall_impact])
	print("PASS_phase_one_stone=", passed)
	if not passed:
		print("crawl=%s jump=%s rolling=%s impact=%s material=%s" %
				[ignored_crawl, jump_ok, rolling, impact_ok, material_ok])
	quit(0 if passed else 1)


func _on_contact(collider: Object, normal: Vector3, incoming_velocity: Vector3) -> void:
	if collider == _wall and normal.x < -0.95:
		_wall_impact = maxf(_wall_impact, -normal.dot(incoming_velocity))


func _on_landing(impact_speed_mps: float) -> void:
	_landed_speed = maxf(_landed_speed, impact_speed_mps)


func _wait_ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _add_box(center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.SOLID_WORLD
	body.position = center
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	root.add_child(body)
	return body
