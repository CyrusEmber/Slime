extends RefCounted

## Only rigid, untextured armor. Keep each pivot, culling mode, weather
## response and polish separate. Never edit the shared imported resource.
const FRONT := preload("res://assets/shaders/environment/hero1_solid.gdshader")
const BOTH := preload("res://assets/shaders/environment/hero1_solid_two_sided.gdshader")
const CHANNELS := Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_INDEX
const FLAGS := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT \
		| Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
# Two float attributes cost 24 bytes per vertex. Keep large plates in
# their original compressed buffers even when their finishes match.
const FINISH_BYTES_PER_DRAW := 64 * 1024


static func combine(piece: MeshInstance3D, metal: Array[ShaderMaterial]) -> void:
	var mesh := piece.mesh as ArrayMesh
	if not mesh or mesh.get_surface_count() < 2 or piece.material_override or mesh.get_blend_shape_count() \
			or mesh.shadow_mesh or piece.skin or piece.name == &"Helm_Visor":
		return
	var groups := {}
	var materials: Array[ShaderMaterial] = []
	var vertices := 0
	for i in mesh.get_surface_count():
		var mat := piece.get_active_material(i) as ShaderMaterial
		if not mat or mat not in metal or (mat.shader != FRONT and mat.shader != BOTH):
			return
		if mesh.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES \
				or mesh.surface_get_format(i) & ((1 << Mesh.ARRAY_MAX) - 1) != CHANNELS:
			return
		var key := [mat.shader, mat.get_shader_parameter(&"plate_polish")]
		groups.get_or_add(key, []).append(i)
		materials.append(mat)
		vertices += mesh.surface_get_array_len(i)
	var saved := materials.size() - groups.size()
	if saved <= 0 or vertices * 24 > saved * FINISH_BYTES_PER_DRAW:
		return
	# Keep any imported LOD chain intact.
	var surfaces: Array = mesh.get("_surfaces")
	for surface: Dictionary in surfaces:
		if surface.has("lods") and not surface.lods.is_empty():
			return
	var result := ArrayMesh.new()
	var overrides: Array[ShaderMaterial] = []
	for group: Array in groups.values():
		var first: int = group[0]
		var arrays := mesh.surface_get_arrays(first)
		if group.size() > 1:
			_join(arrays, mesh, materials, group)
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, FLAGS if group.size() > 1 else 0)
		result.surface_set_material(overrides.size(), mesh.surface_get_material(first))
		overrides.append(materials[first])
	result.custom_aabb = mesh.get_aabb()
	piece.mesh = result
	for i in overrides.size():
		piece.set_surface_override_material(i, overrides[i])


static func _join(arrays: Array, mesh: ArrayMesh, materials: Array[ShaderMaterial], group: Array) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var finishes := PackedColorArray()
	var metals := PackedVector2Array()
	for i: int in group:
		var count := mesh.surface_get_array_len(i)
		var tint: Color = materials[i].get_shader_parameter(&"base_tint")
		tint = tint.srgb_to_linear()
		tint.a = materials[i].get_shader_parameter(&"roughness_dry")
		var colors := PackedColorArray()
		colors.resize(count)
		colors.fill(tint)
		finishes.append_array(colors)
		var values := PackedVector2Array()
		values.resize(count)
		# A negative second component distinguishes a packed finish from
		# the default vertex attributes on unbatched armor.
		values.fill(Vector2(materials[i].get_shader_parameter(&"metal"), -1.0))
		metals.append_array(values)
		if i == group[0]:
			continue
		var extra := mesh.surface_get_arrays(i)
		var offset := vertices.size()
		var next: PackedInt32Array = extra[Mesh.ARRAY_INDEX]
		for j in next.size():
			next[j] += offset
		indices.append_array(next)
		vertices.append_array(extra[Mesh.ARRAY_VERTEX])
		normals.append_array(extra[Mesh.ARRAY_NORMAL])
		tangents.append_array(extra[Mesh.ARRAY_TANGENT])
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_CUSTOM0] = finishes.to_byte_array().to_float32_array()
	arrays[Mesh.ARRAY_CUSTOM1] = metals.to_byte_array().to_float32_array()
