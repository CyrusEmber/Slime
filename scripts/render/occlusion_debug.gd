extends RefCounted

## Only allocate overlay meshes while requested. The source owns their lifetime
## and transform, including any PCG rebuild or section visibility change.
static func show_proxies(island: Node3D, enabled: bool) -> void:
	var materials := {}
	for source: OccluderInstance3D in island.find_children("*", "OccluderInstance3D", true, false):
		if source.name not in [&"BuildingOcclusion", &"MountainOcclusion"]:
			continue
		var existing := source.get_node_or_null("OcclusionPreview")
		if existing:
			existing.free()
		if not enabled:
			continue
		var proxy := source.occluder as ArrayOccluder3D
		if not proxy:
			continue
		var terrain := source.name == &"MountainOcclusion"
		if not materials.has(terrain):
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.no_depth_test = true
			mat.disable_fog = true
			mat.albedo_color = Color("27e1edaa") if terrain else Color("ff952eaa")
			materials[terrain] = mat
		var indices := proxy.indices
		var lines := PackedInt32Array()
		for i in range(0, indices.size(), 3):
			lines.append_array(PackedInt32Array([indices[i], indices[i + 1],
					indices[i + 1], indices[i + 2], indices[i + 2], indices[i]]))
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = proxy.vertices
		data[Mesh.ARRAY_INDEX] = lines
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, data)
		var preview := MeshInstance3D.new()
		preview.name = "OcclusionPreview"
		preview.mesh = mesh
		preview.material_override = materials[terrain]
		preview.ignore_occlusion_culling = true
		preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		preview.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		source.add_child(preview)
