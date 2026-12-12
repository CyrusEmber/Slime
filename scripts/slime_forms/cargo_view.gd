extends RefCounted

# The shader has five uniform entries. Inventory capacity is configured separately.
const MAX_VISIBLE_ITEMS := 5


static func pickup_mesh(item: RigidBody3D) -> PrimitiveMesh:
	var material := StandardMaterial3D.new()
	material.albedo_color = item.color
	if item.kind == "fired_shell":
		var ring := TorusMesh.new()
		ring.outer_radius = item.radius
		ring.inner_radius = item.radius * 0.48
		ring.rings = 16
		ring.ring_segments = 8
		ring.material = material
		return ring
	var sphere := SphereMesh.new()
	sphere.radius = item.radius
	sphere.height = item.radius * (1.4 if item.kind == "clay" else 2.0)
	sphere.radial_segments = 7 if item.kind == "clay" else 16
	sphere.rings = 5 if item.kind == "clay" else 8
	sphere.material = material
	return sphere


static func draw(material: ShaderMaterial, body: Node3D, carried: Array,
		show_backpack: bool, volume_ratio: float) -> void:
	if show_backpack:
		material.set_shader_parameter("carried_count", 0)
		var scale := pow(volume_ratio, 1.0 / 3.0)
		var center: Vector3 = body.body_center() + Vector3.UP * (0.11 * scale)
		material.set_shader_parameter(
				"backpack", Vector4(center.x, center.y, center.z, 0.21 * scale))
		return
	var spheres := PackedVector4Array()
	var colors := PackedVector4Array()
	var count := mini(carried.size(), MAX_VISIBLE_ITEMS)
	for i in count:
		var item: RigidBody3D = carried[i]
		var at: Vector3 = item.motion.position
		spheres.append(Vector4(at.x, at.y, at.z, item.motion.visible_radius))
		var tint: Color = item.color.srgb_to_linear()
		colors.append(Vector4(tint.r, tint.g, tint.b, tint.a))
	spheres.resize(MAX_VISIBLE_ITEMS)
	colors.resize(MAX_VISIBLE_ITEMS)
	material.set_shader_parameter("carried_spheres", spheres)
	material.set_shader_parameter("carried_colors", colors)
	material.set_shader_parameter("carried_count", count)
