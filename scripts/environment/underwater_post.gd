extends MeshInstance3D

## Full-screen absorption pass for the submerged segment of every view ray.
## Pixels whose ray never enters the water are discarded, so the pass is a
## strict no-op above the surface.

var _settings: Dictionary = {}

func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	mesh = quad
	extra_cull_margin = 16384.0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/environment/underwater.gdshader")
	material_override = material
	configure({})

func configure(water: Dictionary) -> void:
	_settings = water
	var material := material_override as ShaderMaterial
	if material == null:
		return
	material.set_shader_parameter("water_level", float(water.get("level", 0.0)))
	material.set_shader_parameter("clarity_m", float(water.get("clarity_m", 0.885)))
	var ar: Array = water.get("absorption_ratio", [1.0, 0.33, 0.24])
	material.set_shader_parameter("absorption_ratio", Vector3(ar[0], ar[1], ar[2]))
	material.set_shader_parameter("deep_tint", Color(water.get("deep_tint", "#0b2f4a")))
	material.set_shader_parameter("underwater_fog_density", float(water.get("underwater_fog_density", 0.35)))
	material.set_shader_parameter("fog_tint", Color(water.get("underwater_fog_tint", "#0d384c")))

func water_level() -> float:
	return float(_settings.get("level", 0.0))
