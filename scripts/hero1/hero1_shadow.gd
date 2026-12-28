extends RefCounted

# Experiment 2.3 adds a second set of buffers without a consistent GPU win.
# Keep both loaders on the original mesh for the normal shadow pass.
const ENABLED := false


## Supply only the rigid, opaque GLB meshes eligible for Forward+ shared shadows.
## Use the import arrays before position compression. Recompressing positions
## decoded from ArrayMesh would shift the shadow relative to the visible surface.
static func attach(state: GLTFState) -> void:
	if not ENABLED:
		return
	for item: GLTFMesh in state.get_meshes():
		var source := item.mesh
		if not source or source.get_blend_shape_count():
			continue
		var mesh := source.get_mesh()
		if mesh and not mesh.shadow_mesh and _eligible(mesh, source):
			mesh.shadow_mesh = _build(mesh, source)


static func _eligible(mesh: ArrayMesh, source: ImporterMesh) -> bool:
	var rigid := false
	for i in mesh.get_surface_count():
		if source.get_surface_lod_count(i) or mesh.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES \
				or mesh.surface_get_format(i) & (Mesh.ARRAY_FORMAT_BONES | Mesh.ARRAY_FORMAT_WEIGHTS):
			return false
		var mat := mesh.surface_get_material(i) as StandardMaterial3D
		if mat and mat.cull_mode == BaseMaterial3D.CULL_BACK \
				and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
			rigid = true
	return rigid


static func _build(mesh: ArrayMesh, source: ImporterMesh) -> ArrayMesh:
	var shadow := ArrayMesh.new()
	# Godot addresses a shadow surface by the corresponding visible slot.
	for i in mesh.get_surface_count():
		var data := source.get_surface_arrays(i)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = data[Mesh.ARRAY_VERTEX]
		arrays[Mesh.ARRAY_INDEX] = data[Mesh.ARRAY_INDEX]
		var mat := mesh.surface_get_material(i) as StandardMaterial3D
		if mat and mat.cull_mode == BaseMaterial3D.CULL_BACK:
			var tool := SurfaceTool.new()
			tool.create_from_arrays(arrays)
			tool.deindex()
			tool.index()
			arrays = tool.commit_to_arrays()
		var flags := mesh.surface_get_format(i) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
		shadow.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	return shadow
