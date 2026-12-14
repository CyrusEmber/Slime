extends SubViewport
## A visibility receiver for the island sun. No screen capture or CPU readback.
const MASK := 4
var camera := Camera3D.new()
var receiver := MeshInstance3D.new()


func follow(center: Vector2) -> void:
	camera.position.x = center.x
	camera.position.z = center.y
	receiver.position.x = center.x
	receiver.position.z = center.y


func setup(extent: float, level: float) -> void:
	size = Vector2i(512, 512)
	canvas_cull_mask = 0
	use_hdr_2d = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = extent
	camera.position.y = level + 12.0
	camera.rotation.x = -PI * 0.5
	# Include layer 1 for the sun and the island's shadow casters.
	camera.cull_mask = MASK | 1
	camera.environment = Environment.new()
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	camera.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	add_child(camera)
	camera.make_current()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * extent
	receiver.mesh = plane
	receiver.position.y = level
	receiver.layers = MASK
	receiver.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.render_priority = 127
	material.shader = preload("res://assets/shaders/environment/crest_visibility.gdshader")
	receiver.material_override = material
	add_child(receiver)
