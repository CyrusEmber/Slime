extends RefCounted

## Constructors run before or after the island's weather service is installed.
## Group membership and metadata also survive duplication of buildable props.
const GROUP := &"survival_finish"
const SERVICE := &"survival_weather"
const BATCH := &"weather_batch"


static func mark_batch(node: Node3D, profile := "outpost_wood") -> void:
	if node.has_meta(BATCH):
		if node.is_inside_tree():
			bind(node)
		return
	node.set_meta(BATCH, true)
	mark(node, profile)


static func mark(node: Node3D, profile: String) -> void:
	node.set_meta(GROUP, profile)
	node.add_to_group(GROUP)
	if node.is_inside_tree():
		bind(node)


static func bind(node: Node3D) -> void:
	var host := node.get_parent()
	while host:
		if host.has_meta(SERVICE):
			host.get_meta(SERVICE).bind_survival(node)
			return
		host = host.get_parent()


static func display(mesh: MeshInstance3D, food: Mesh) -> void:
	if mesh.mesh == food and mesh.has_meta(GROUP):
		return
	mesh.mesh = food
	if mesh.has_meta(GROUP):
		bind(mesh)
	else:
		mark(mesh, "pickup_body")


static func paint(mesh: MeshInstance3D, profile: String, color: Color) -> void:
	mesh.set_meta(&"finish_tint", color)
	mark(mesh, profile)


static func tint(mesh: MeshInstance3D, color: Color) -> void:
	if mesh.material_override is ShaderMaterial:
		mesh.set_instance_shader_parameter(&"weather_tint", color)
	else:
		mesh.material_override.albedo_color = color
