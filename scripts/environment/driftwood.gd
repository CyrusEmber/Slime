extends RigidBody3D

## Low-poly log. Five probe points along local Z supply buoyancy and drag.
## Spawned from environment.json driftwood_xz, gated behind playable.

const IsletAssets = preload("res://scripts/environment/islet_assets.gd")

const LENGTH := 0.7
const RADIUS := 0.09
const PROBE_OFFSETS := [-0.30, -0.15, 0.0, 0.15, 0.30]

var _water_level := 0.0
var _buoyancy_gain := 1.0
var _drag := 1.8
var _probe_area := 0.02           # unit-area approximation per probe
var _field: Node = null
var _wake_timer := 0.0
var _wake_interval := 0.1
var _wake_min_speed := 0.15
var _wake_radius := 0.08
var _wake_amplitude := 0.25

func setup(xz: Vector2, water: Dictionary, ripple_field, driftwood_cfg: Dictionary = {}) -> void:
	_water_level = float(water.get("level", 0.0))
	_buoyancy_gain = float(water.get("buoyancy_gain", 1.0))
	_drag = float(driftwood_cfg.get("drag", 6.0))
	_field = ripple_field
	var ripple_cfg: Dictionary = water.get("ripple", {})
	var wake: Dictionary = ripple_cfg.get("wake", {})
	_wake_interval = float(wake.get("interval_s", 0.1))
	_wake_min_speed = float(wake.get("min_speed_mps", 0.15))
	_wake_radius = float(wake.get("radius_m", 0.08))
	_wake_amplitude = float(wake.get("amplitude", 0.25))

	mass = 0.4
	gravity_scale = 1.0
	linear_damp = 0.0
	angular_damp = 0.5

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	var mi := MeshInstance3D.new()
	mi.mesh = IsletAssets.log_mesh()
	mi.material_override = mat
	add_child(mi)

	var shape := CylinderShape3D.new()
	shape.height = LENGTH
	shape.radius = RADIUS
	var col := CollisionShape3D.new()
	col.shape = shape
	col.rotation_degrees = Vector3(90, 0, 0)
	add_child(col)

	position = Vector3(xz.x, _water_level + RADIUS * 0.5, xz.y)
	rotation = Vector3(0, randf_range(0, TAU), 0)

func _physics_process(delta: float) -> void:
	var wet := 0
	for offset: float in PROBE_OFFSETS:
		var arm := global_basis * Vector3(0.0, 0.0, offset)
		var depth := clampf(_water_level - (global_position.y + arm.y), 0.0, RADIUS * 2.0)
		if depth <= 0.0:
			continue
		wet += 1
		# Per-probe velocity includes rotation. Applying drag at that point
		# damps pitch as each end enters the water.
		var velocity := linear_velocity + angular_velocity.cross(arm)
		var lift := Vector3.UP * (981.0 * _probe_area * depth * _buoyancy_gain)
		apply_force(lift - velocity * (_drag * mass / PROBE_OFFSETS.size()), arm)
	if wet > 0:
		_tick_wake(delta)


func _tick_wake(delta: float) -> void:
	if _field == null:
		return
	_wake_timer += delta
	if _wake_timer >= _wake_interval:
		_wake_timer = 0.0
		if linear_velocity.length() > _wake_min_speed:
			_field.call("add_source",
				Vector2(position.x, position.z),
				_wake_radius, _wake_amplitude)
