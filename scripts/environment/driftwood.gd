extends RigidBody3D

## Low-poly log built from a cylinder with reusable water forces.
## Spawned from environment.json driftwood_xz, gated behind playable.

const RigidWaterBody := preload("res://scripts/environment/rigid_water_body.gd")
const IsletAssets = preload("res://scripts/environment/islet_assets.gd")

const LENGTH := 0.7
const RADIUS := 0.09
var water_body := RigidWaterBody.new()

func _init() -> void:
	collision_layer = PhysicsLayers.SOLID_WORLD


func setup(xz: Vector2, water: Dictionary, ripple_field, driftwood_cfg: Dictionary = {}) -> void:
	var level := float(water.get("level", 0.0))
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

	water_body.passive = true
	water_body.configure(
			self, col, water, float(driftwood_cfg.get("relative_density", 0.46)),
			float(driftwood_cfg.get("drag", 8.5)), ripple_field)
	position = Vector3(xz.x, level + RADIUS * 0.5, xz.y)
	rotation = Vector3(0, randf_range(0, TAU), 0)

func weather_water_level() -> float:
	return water_body.surface_level()


func _physics_process(delta: float) -> void:
	water_body.step(delta)
