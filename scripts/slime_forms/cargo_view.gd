extends RefCounted

# Keep in sync with the carried arrays in slime_jelly.gdshaderinc.
const MAX_VISIBLE_ITEMS := 8


# Shared by every instance and tint. Keep the original vertex attributes,
# index buffer and cargo atlas tile for close views and physical bounds.
static func _with_lods(source: ArrayMesh) -> ArrayMesh:
	if source.has_meta(&"pickup_lods"):
		return source.get_meta(&"pickup_lods")
	var lods := _indices(ImporterMesh.from_mesh(source), source.surface_get_array_index_len(0))
	return publish_lods(source, lods)


static func prepare_lods(entries: Array) -> void:
	for entry in entries:
		entry[0] = _indices(entry[0], entry[1])


static func _indices(importer: ImporterMesh, count: int) -> Dictionary:
	importer.generate_lods(60.0, 0.0, [])
	# Dense piles have several accurate intermediate levels before the old
	# 4 mm switch. Use the importer's measured errors for these levels.
	var budgets := [8192, 1536, 192]
	var lods := {}
	if count >= 100000 * 3:
		for i in importer.get_surface_lod_count(0):
			var error := importer.get_surface_lod_size(0, i)
			if error >= 0.004:
				break
			var indices := importer.get_surface_lod_indices(0, i)
			if indices.size() < 8192 * 3:
				break
			lods[maxf(0.0015, error)] = indices
			count = indices.size()
	for tier in budgets.size():
		var best := PackedInt32Array()
		for i in importer.get_surface_lod_count(0):
			var indices := importer.get_surface_lod_indices(0, i)
			if indices.size() >= budgets[tier] * 3 and indices.size() < count:
				best = indices
				count = indices.size()
		if not best.is_empty():
			lods[[0.004, 0.012, 0.032][tier]] = best
	return lods


static func publish_lods(source: ArrayMesh, lods: Dictionary) -> ArrayMesh:
	if source.has_meta(&"pickup_lods"):
		return source.get_meta(&"pickup_lods")
	if lods.is_empty():
		return source
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(0), [], lods)
	mesh.surface_set_material(0, source.surface_get_material(0))
	mesh.resource_name = source.resource_name
	mesh.set_meta(&"cargo_tile", source.get_meta(&"cargo_tile"))
	source.set_meta(&"pickup_lods", mesh)
	return mesh


static func pickup_mesh(kind: String, spec: Dictionary) -> Mesh:
	if spec.has("pickup_mesh"):
		var mesh := _with_lods(spec.pickup_mesh)
		var surface := mesh.surface_get_material(0) as ShaderMaterial
		if surface.get_shader_parameter("catalog_color") != Color(spec.color):
			# Only the processed substrate needs a different tint from the raw clod.
			mesh = mesh.duplicate() as ArrayMesh
			surface = surface.duplicate() as ShaderMaterial
			surface.set_shader_parameter("catalog_color", Color(spec.color))
			mesh.surface_set_material(0, surface)
		return mesh
	var shape: String = spec.get("shape", kind)
	if shape == "branch":
		return preload("res://scripts/slime_forms/hearth_mesh.gd").new().kindling()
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
		show_backpack: bool, volume_ratio: float, sway: float, delta: float) -> void:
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
	var trails := PackedVector4Array()
	var origin: Vector3 = body.body_center()
	var scale_factor := pow(volume_ratio, 1.0 / 3.0)
	var settle := 1.0 - exp(-14.0 * delta)
	var follow := 1.0 - exp(-8.0 * delta)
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
		if item.kind == "berry" and item.crush > 0.0:
			at = at.lerp(pulp_center, item.crush)
		var trail := Vector3.ZERO
		if item.model_id != "":
			# Filter in body-relative space so travel alone never leaves a streak.
			var rest := Vector3(0.16, -0.145, 0.0).rotated(Vector3.UP, i * 2.4) * scale_factor
			if item.kind == "berry":
				rest.x *= 1.0 - item.crush
				rest.z *= 1.0 - item.crush
			var target := rest.lerp(at - origin, clampf(sway, 0.0, 1.0))
			item.gel_offset = item.gel_offset.lerp(target, settle)
			item.gel_tail = item.gel_tail.lerp(item.gel_offset, follow)
			at = origin + item.gel_offset
			radius = minf(item.radius * 0.47, 0.078)
			if item.kind == "stone":
				radius = 0.061
			elif item.kind == "berry":
				radius = lerpf(radius, 0.078, item.crush)
			trail = (item.gel_tail - item.gel_offset).limit_length(radius * 0.8)
		if item.crush > 0.0:
			tint = tint.lerp(item.crush_color.srgb_to_linear(), item.crush)
		spheres.append(Vector4(at.x, at.y, at.z, radius))
		colors.append(Vector4(tint.r, tint.g, tint.b, item.crush))
		tiles.append(-1 if item.kind == "stone" and item.model_id != "" else item.cargo_tile)
		trails.append(Vector4(trail.x, trail.y, trail.z, float(item.model_id != "")))
	spheres.resize(MAX_VISIBLE_ITEMS)
	colors.resize(MAX_VISIBLE_ITEMS)
	tiles.resize(MAX_VISIBLE_ITEMS)
	trails.resize(MAX_VISIBLE_ITEMS)
	material.set_shader_parameter("carried_trails", trails)
	material.set_shader_parameter("carried_tiles", tiles)
	material.set_shader_parameter("carried_spheres", spheres)
	material.set_shader_parameter("carried_colors", colors)
	material.set_shader_parameter("carried_count", count)
