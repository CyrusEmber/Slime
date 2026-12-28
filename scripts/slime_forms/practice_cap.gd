extends "res://scripts/slime_forms/impact_target.gd"

## Upright caps block Primitive and receive both water and pounce hits.
const HEALTH := 4

var health: float = HEALTH
var _stem := Node3D.new()
var _cap: MeshInstance3D
var _status := preload("res://scripts/ui/overhead_text.gd").new()
var _spring: Tween
var _anchor: Vector3
var _return_delay := 0.0


func _ready() -> void:
	collision_layer = PhysicsLayers.TARGET
	collision_mask = PhysicsLayers.NONE
	monitoring = false
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.46
	shape.shape = sphere
	shape.position.y = 0.55
	add_child(shape)
	add_solid(shape, 4.0, &"soft")
	add_child(_stem)
	_oval(Vector3.UP * 0.31, Vector3(0.22, 0.38, 0.22), Color("ffdc9d"))
	_oval(Vector3.UP * 0.52, Vector3(0.47, 0.11, 0.47), Color("ffb761"))
	_cap = _oval(Vector3.UP * 0.64, Vector3(0.5, 0.31, 0.5), Color("d36c32"))
	for i in 7:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 7.0)
		var spot := axis * 0.345 + Vector3.UP * 0.847
		_oval(spot, Vector3.ONE * (0.055 if i % 2 else 0.075), Color("fff0c7"))
	_oval(Vector3.UP * 0.942, Vector3(0.11, 0.034, 0.11), Color("fff0c7"))
	_status.position.y = 1.21
	_status.font_size = 34
	_status.pixel_size = 0.003
	_status.visibility_range_end = 12.0
	add_child(_status)


func _oval(at: Vector3, radii: Vector3, tint: Color) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 24
	mesh.rings = 12
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.scale = radii
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.46
	part.material_override = material
	preload("res://scripts/environment/survival_finish.gd").paint(part, "herb", tint)
	_stem.add_child(part)
	return part


func exchange_impulse(player_mass: float, closing_speed: float, normal: Vector3) -> Vector3:
	if not is_physics_processing():
		_anchor = global_position
	_return_delay = 1.0
	return super.exchange_impulse(player_mass, closing_speed, normal)


func _physics_process(delta: float) -> void:
	_return_delay = maxf(0.0, _return_delay - delta)
	if not recoil.is_zero_approx():
		super._physics_process(delta)
		set_physics_process(true)
	elif _return_delay <= 0.0:
		var before := global_position
		global_position = global_position.move_toward(_anchor, delta)
		walk_velocity = (global_position - before) / delta
		if global_position.is_equal_approx(_anchor):
			walk_velocity = Vector3.ZERO
			set_physics_process(false)


func water_hit(amount: int, direction: Vector3) -> void:
	impact_hit(amount, direction)


func impact_hit(amount: float, direction: Vector3) -> void:
	if health == 0:
		return
	health = maxf(0.0, health - amount)
	_status.text = health_text(health, HEALTH, true)
	_status.modulate = Color("ffdc9d")
	_tint_cap(Color("fff0c7"))
	if _spring:
		_spring.kill()
	_spring = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	var bend := Vector3(direction.z, 0, -direction.x) * (0.28 * minf(amount, HEALTH))
	_spring.tween_property(_stem, "rotation", bend, 0.07)
	_spring.parallel().tween_method(_tint_cap, Color("fff0c7"), Color("d36c32"), 0.23)
	if health == 0:
		collision_layer = PhysicsLayers.NONE
		set_solid(false)
		_spring.parallel().tween_property(_stem, "scale", Vector3(1.1, 0.1, 1.1), 0.14)
		_spring.tween_interval(1.6)
		_spring.tween_callback(_recover)
	_spring.tween_property(_stem, "rotation", Vector3.ZERO, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_spring.parallel().tween_property(_stem, "scale", Vector3.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_spring.tween_interval(1.2)
	_spring.tween_property(_status, "modulate:a", 0.0, 0.3)


func _tint_cap(color: Color) -> void:
	preload("res://scripts/environment/survival_finish.gd").tint(_cap, color)


func _recover() -> void:
	health = HEALTH
	collision_layer = PhysicsLayers.TARGET
	set_solid(true)
	_status.text = ""
