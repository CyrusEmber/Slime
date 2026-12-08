extends Node

@onready var slime: SoftBody3D = get_parent()
var material: ShaderMaterial
var radius := 0.001
var compression := 0.0

func _ready() -> void:
	material = slime.get_surface_override_material(0) as ShaderMaterial
	if material == null or slime.mesh == null or slime.mesh.get_surface_count() == 0:
		set_physics_process(false)
		return
	var vertices: PackedVector3Array = slime.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for position in vertices:
		radius = maxf(radius, position.length())
	material.set_shader_parameter("body_radius", radius)

	# Soft-body vertices move each frame. Keep their original coordinates for the face and bubbles.
	var rest_positions := PackedFloat32Array()
	for position in vertices:
		var normalized_position := position / radius
		rest_positions.append(normalized_position.x)
		rest_positions.append(normalized_position.y)
		rest_positions.append(normalized_position.z)
	var image := Image.create_from_data(vertices.size(), 1, false, Image.FORMAT_RGBF,
		rest_positions.to_byte_array())
	material.set_shader_parameter("rest_positions", ImageTexture.create_from_image(image))

func _physics_process(delta: float) -> void:
	var target := 0.0
	if slime.is_grounded():
		var plane: Plane = slime.ground_plane()
		var center_height := plane.distance_to(slime.body_center())
		target = smoothstep(0.02, 0.34, 1.0 - center_height / radius)
		material.set_shader_parameter("support_plane", Vector4(plane.normal.x, plane.normal.y, plane.normal.z, plane.d))
	# Retain the last plane briefly at lift-off. The moving surface also leaves
	# its narrow contact band, so the tint recedes with the physical separation.
	compression = move_toward(compression, target, delta * 14.0)
	material.set_shader_parameter("contact_compression", compression)
