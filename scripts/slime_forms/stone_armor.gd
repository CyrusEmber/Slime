extends RefCounted

const GeometryRanges := {
	"seam_inset": [0.015, 0.25],
	"corner_cut": [0.02, 0.3],
	"bevel_inset": [0.03, 0.35],
	"bevel_depth": [0.015, 0.18],
	"thickness": [0.08, 0.48],
	"lower_inset": [0.0, 0.4],
	"face_irregularity": [0.0, 0.10],
	"crown_recess": [0.0, 0.08],
	"bevel_lightness": [0.7, 1.3],
	"edge_lightness": [0.3, 1.0],
}
const MaterialRanges := {
	"roughness": [0.0, 1.0],
	"texture_scale": [0.01, 25.0],
	"grain_scale": [1.0, 40.0],
	"contrast": [0.0, 1.0],
	"stone_specular": [0.0, 1.0],
}
const VertexLightnessScale := 2.0


static func build(config: Dictionary, radius_m: float) -> Node3D:
	var root := Node3D.new()
	root.name = "StoneArmor"
	root.scale = Vector3.ONE * radius_m
	var plates: Array = config.plates
	var sites: Array[Vector3] = []
	for plate: Dictionary in plates:
		sites.append(_direction(plate.direction))
	for opening: Array in config.openings:
		sites.append(_direction(opening))

	var geometry := SurfaceTool.new()
	geometry.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in plates.size():
		var outline := _plate_outline(sites, index)
		if outline.size() >= 3:
			_add_plate(geometry, config, plates[index], sites[index], outline)

	var appearance: Dictionary = config.material
	var material := ShaderMaterial.new()
	material.shader = load(appearance.shader) as Shader
	material.set_shader_parameter("stone_color", Color(appearance.color))
	material.set_shader_parameter("vertex_lightness_scale", VertexLightnessScale)
	for field: String in MaterialRanges:
		material.set_shader_parameter(field, float(appearance[field]))
	geometry.set_material(material)
	var mesh := MeshInstance3D.new()
	mesh.name = "RockPlates"
	mesh.mesh = geometry.commit()
	root.add_child(mesh)
	return root


static func invalid_field(config: Dictionary) -> String:
	for field: String in GeometryRanges:
		if not _number_in_range(config.get(field), GeometryRanges[field]):
			return field
	if config.thickness <= config.bevel_depth:
		return "thickness"
	var appearance: Variant = config.get("material")
	if not appearance is Dictionary:
		return "material"
	var shader_path: Variant = appearance.get("shader")
	if not shader_path is String or not shader_path.begins_with("res://") \
			or not ResourceLoader.exists(shader_path, "Shader"):
		return "material.shader"
	var shader := load(shader_path) as Shader
	if shader == null or shader.get_mode() != Shader.MODE_SPATIAL:
		return "material.shader"
	var uniforms := ["stone_color", "vertex_lightness_scale"]
	uniforms.append_array(MaterialRanges.keys())
	for parameter: Dictionary in shader.get_shader_uniform_list():
		uniforms.erase(String(parameter.name))
	if not uniforms.is_empty():
		return "material.shader"
	var color: Variant = appearance.get("color")
	if not color is String or not Color.html_is_valid(color):
		return "material.color"
	for field: String in MaterialRanges:
		if not _number_in_range(appearance.get(field), MaterialRanges[field]):
			return "material.%s" % field
	return _invalid_layout(config)


static func _invalid_layout(config: Dictionary) -> String:
	var plates: Variant = config.get("plates")
	var openings: Variant = config.get("openings")
	if not plates is Array or plates.size() < 6 or plates.size() > 32:
		return "plates"
	if not openings is Array or openings.is_empty() or openings.size() > 6:
		return "openings"

	var sites: Array[Vector3] = []
	for index in plates.size():
		var plate: Variant = plates[index]
		var path := "plates[%d]" % index
		if not plate is Dictionary:
			return path
		if not _add_direction(sites, plate.get("direction")):
			return "%s.direction" % path
		if not _number_in_range(plate.get("height"), [0.91, 1.0]):
			return "%s.height" % path
		if not _number_in_range(plate.get("lightness"), [0.65, 1.35]):
			return "%s.lightness" % path
	for index in openings.size():
		if not _add_direction(sites, openings[index]):
			return "openings[%d]" % index
	return ""


static func _number_in_range(value: Variant, bounds: Array) -> bool:
	return (value is float or value is int) and is_finite(value) \
			and value >= bounds[0] and value <= bounds[1]


static func _add_direction(sites: Array[Vector3], values: Variant) -> bool:
	if not values is Array or values.size() != 3:
		return false
	for value: Variant in values:
		if not _number_in_range(value, [-1.0, 1.0]):
			return false
	var direction := _direction(values)
	if direction.is_zero_approx():
		return false
	for site: Vector3 in sites:
		if direction.dot(site) > 0.998:
			return false
	sites.append(direction)
	return true


static func _direction(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2]).normalized()


static func _plate_outline(sites: Array[Vector3], owner: int) -> PackedVector3Array:
	var axis := sites[owner]
	var tangent := Vector3.UP.cross(axis).normalized()
	if tangent.is_zero_approx():
		tangent = Vector3.RIGHT
	var bitangent := axis.cross(tangent)
	# Clip on the tangent plane, then project the result onto the sphere.
	var polygon := PackedVector2Array([
		Vector2(-16.0, -16.0), Vector2(16.0, -16.0),
		Vector2(16.0, 16.0), Vector2(-16.0, 16.0),
	])
	for index in sites.size():
		if index == owner:
			continue
		var divider := axis - sites[index]
		var direction := Vector2(divider.dot(tangent), divider.dot(bitangent))
		polygon = _clip(polygon, direction, divider.dot(axis))
		if polygon.is_empty():
			break
	var outline := PackedVector3Array()
	for point: Vector2 in polygon:
		outline.append((axis + tangent * point.x + bitangent * point.y).normalized())
	return outline


static func _clip(polygon: PackedVector2Array, direction: Vector2,
		offset: float) -> PackedVector2Array:
	var clipped := PackedVector2Array()
	var previous := polygon[-1]
	var previous_distance := direction.dot(previous) + offset
	for point: Vector2 in polygon:
		var distance := direction.dot(point) + offset
		if (distance >= 0.0) != (previous_distance >= 0.0):
			clipped.append(previous.lerp(point, previous_distance / (previous_distance - distance)))
		if distance >= 0.0:
			clipped.append(point)
		previous = point
		previous_distance = distance
	return clipped


static func _add_plate(geometry: SurfaceTool, config: Dictionary, plate: Dictionary,
		axis: Vector3, outline: PackedVector3Array) -> void:
	var ring := PackedVector3Array()
	for index in outline.size():
		var point := outline[index]
		var previous := outline[(index - 1 + outline.size()) % outline.size()]
		var next := outline[(index + 1) % outline.size()]
		ring.append(point.lerp(previous, config.corner_cut).normalized())
		ring.append(point.lerp(next, config.corner_cut).normalized())

	var shoulder := PackedVector3Array()
	var face := PackedVector3Array()
	var inside := PackedVector3Array()
	var height: float = plate.height
	for point: Vector3 in ring:
		var outer := point.lerp(axis, config.seam_inset).normalized()
		var surface_radius := minf(height + _face_noise(point) * config.face_irregularity, 1.0)
		shoulder.append(outer * (surface_radius - float(config.bevel_depth)))
		var upper := outer.lerp(axis, config.bevel_inset).normalized()
		face.append(upper * surface_radius)
		var lower := outer.lerp(axis, config.lower_inset).normalized()
		inside.append(lower * (surface_radius - float(config.thickness)))

	for index in ring.size():
		var next := (index + 1) % ring.size()
		var cap_color: float = plate.lightness
		var bevel_color: float = cap_color * config.bevel_lightness
		var edge_color: float = cap_color * config.edge_lightness
		_triangle(geometry, axis * (height - float(config.crown_recess)), face[index], face[next], cap_color)
		_triangle(geometry, face[next], face[index], shoulder[index], bevel_color)
		_triangle(geometry, face[next], shoulder[index], shoulder[next], bevel_color)
		_triangle(geometry, shoulder[next], shoulder[index], inside[index], edge_color)
		_triangle(geometry, shoulder[next], inside[index], inside[next], edge_color)
		_triangle(geometry, axis * (height - config.thickness), inside[next], inside[index], 0.5)


static func _face_noise(direction: Vector3) -> float:
	return sin(direction.dot(Vector3(37.71, 23.19, 53.83)))


static func _triangle(geometry: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		lightness: float) -> void:
	var normal := (b - a).cross(c - a).normalized()
	if normal.is_zero_approx():
		return
	geometry.set_normal(normal)
	var encoded := lightness / VertexLightnessScale
	geometry.set_color(Color(encoded, encoded, encoded))
	# Godot uses clockwise winding when viewed from the exposed side.
	geometry.add_vertex(a)
	geometry.add_vertex(c)
	geometry.add_vertex(b)
