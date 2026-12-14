extends RigidBody3D

## Low-poly log built from a cylinder with reusable water forces.
## Spawned from environment.json driftwood_xz, gated behind playable.

const RigidWaterBody := preload("res://scripts/environment/rigid_water_body.gd")
const IsletAssets = preload("res://scripts/environment/islet_assets.gd")

const LENGTH := 0.7
const RADIUS := 0.09
var water_body := RigidWaterBody.new()
var _wake: RefCounted

func setup(xz: Vector2, water: Dictionary, ripple_field, driftwood_cfg: Dictionary = {}) -> void:
	var level := float(water.get("level", 0.0))
	if ripple_field != null and not ripple_field.has_method("submit_body"):
		var ripple: Dictionary = water.get("ripple", {})
		var wake_cfg: Dictionary = ripple.get("wake", {})
		_wake = preload("res://scripts/environment/ripple_wake.gd").new(ripple_field, wake_cfg)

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

	water_body.configure(
			self, col, water, float(driftwood_cfg.get("relative_density", 0.46)),
			float(driftwood_cfg.get("drag", 8.5)), ripple_field)
	position = Vector3(xz.x, level + RADIUS * 0.5, xz.y)
	rotation = Vector3(0, randf_range(0, TAU), 0)

func _physics_process(delta: float) -> void:
	emit_wake(delta, water_body.step(delta))


func emit_wake(delta: float, afloat: bool) -> void:
	if _wake == null:
		return
	var at := Vector2(global_position.x, global_position.z)
	var relative := linear_velocity - water_body.flow_velocity
	var motion := Vector2(relative.x, relative.z)
	_wake.step(delta, at, motion, afloat)
