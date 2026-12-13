extends RefCounted

# Keep in sync with the carried arrays in slime_jelly.gdshaderinc.
const MAX_VISIBLE_ITEMS := 8


static func pickup_mesh(kind: String, spec: Dictionary) -> Mesh:
	if spec.has("pickup_mesh"):
		var mesh: ArrayMesh = spec.pickup_mesh
		var surface := mesh.surface_get_material(0) as ShaderMaterial
		if surface.get_shader_parameter("catalog_color") != Color(spec.color):
			# Only the processed substrate needs a different tint from the raw clod.
			mesh = mesh.duplicate() as ArrayMesh
			surface = surface.duplicate() as ShaderMaterial
			surface.set_shader_parameter("catalog_color", Color(spec.color))
			mesh.surface_set_material(0, surface)
		return mesh
	var shape: String = spec.get("shape", kind)
	var radius: float = spec.radius_m
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(spec.color)
	if shape == "fired_shell":
		var ring := TorusMesh.new()
		ring.outer_radius = radius
		ring.inner_radius = radius * 0.48
		ring.rings = 16
		ring.ring_segments = 8
		ring.material = material
		return ring
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * (1.4 if shape == "clay" else 2.0)
	sphere.radial_segments = 7 if shape == "clay" else 16
	sphere.rings = 5 if shape == "clay" else 8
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
	var tiles := PackedInt32Array()
	var count := mini(carried.size(), MAX_VISIBLE_ITEMS)
	var pulp_center := Vector3.ZERO
	var pieces := 0
	for item in carried:
		if item.kind == "berry" and item.crush > 0.0:
			pulp_center += item.motion.position
			pieces += 1
	if pieces > 0:
		pulp_center /= float(pieces)
	for i in count:
		var item: RigidBody3D = carried[i]
		var at: Vector3 = item.motion.position
		var radius: float = item.motion.visible_radius
		var tint: Color = item.color.srgb_to_linear()
		if item.model_id != "":
			# Keep the projection readable when gravity presses a pickup into the bottom skin.
			at = at.lerp(body.body_center(), 0.22)
			radius = maxf(radius, item.radius * 0.84)
		if item.kind == "berry" and item.crush > 0.0:
			at = at.lerp(pulp_center.lerp(body.body_center(), 0.22), item.crush * 0.88)
			radius = lerpf(radius, 0.19, item.crush)
		if item.crush > 0.0:
			tint = tint.lerp(item.crush_color.srgb_to_linear(), item.crush)
		spheres.append(Vector4(at.x, at.y, at.z, radius))
		colors.append(Vector4(tint.r, tint.g, tint.b, item.crush))
		tiles.append(item.cargo_tile)
	spheres.resize(MAX_VISIBLE_ITEMS)
	colors.resize(MAX_VISIBLE_ITEMS)
	tiles.resize(MAX_VISIBLE_ITEMS)
	material.set_shader_parameter("carried_tiles", tiles)
	material.set_shader_parameter("carried_spheres", spheres)
	material.set_shader_parameter("carried_colors", colors)
	material.set_shader_parameter("carried_count", count)
