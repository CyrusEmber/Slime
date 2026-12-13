extends SceneTree

## Estimate LOD0 triangle counts in the main view, with batch vs instance culling.
## Run with the Forward+ renderer. No mesh, visibility or camera presets are saved.
const ISLET := preload("res://scenes/pcg_test.tscn")
const FRAME := Vector2i(1280, 720)
const PropLod = preload("res://scripts/environment/prop_lod.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Run without --headless to read MultiMesh instance transforms.")
		quit(1)
		return
	var viewport := SubViewport.new()
	viewport.size = FRAME
	viewport.own_world_3d = true
	root.add_child(viewport)
	var island := ISLET.instantiate()
	viewport.add_child(island)
	# This probe estimates the cost of the original near meshes.
	island.get_node("PropLod").set_process(false)
	var camera := viewport.get_camera_3d()
	var lights := island.find_children("*", "DirectionalLight3D", true, false)
	if camera == null or lights.size() != 1:
		push_error("Expected a PCG camera and one directional light")
		quit(1)
		return
	var light := lights[0] as DirectionalLight3D
	var reflection := island.get_node_or_null("WaterReflection")
	var floor_y := float(island.RINGS.back()[1]) - PropLod.SHADOW_MARGIN
	await RenderingServer.frame_post_draw
	var batches: Array[Dictionary] = []
	var total := 0
	var instances := 0
	for region in island.get_children():
		for node in region.get_children():
			if not node is MultiMeshInstance3D or not node.is_visible_in_tree():
				continue
			if (node.layers & camera.cull_mask) == 0:
				continue
			if node.multimesh == null or not node.multimesh.mesh is ArrayMesh:
				push_error("Missing PCG ArrayMesh in " + str(node.get_path()))
				quit(1)
				return
			var batch := _measure_batch(node)
			batches.append(batch)
			total += batch.triangles * batch.boxes.size()
			instances += batch.boxes.size()
	if total == 0:
		push_error("No PCG triangle batches found")
		quit(1)
		return
	print("PCG LOD0 batches=", batches.size(), " instances=", instances, " triangles=", total)
	for shot in island.camera_settings.shots:
		island.aim_camera(shot)
		await RenderingServer.frame_post_draw
		var planes := camera.get_frustum()
		var mirror: Array[Plane] = []
		if reflection != null and reflection.active:
			mirror = reflection.mirror.get_frustum()
		var sunlight := -light.global_basis.z
		var by_batch := 0
		var by_instance := 0
		var with_shadows := 0
		for batch in batches:
			if _intersects(batch.bounds, planes):
				by_batch += batch.triangles * batch.boxes.size()
			for box: AABB in batch.boxes:
				if _intersects(box, planes):
					by_instance += batch.triangles
				if (PropLod.Batch.could_contribute(box, planes, sunlight, floor_y)
						or (not mirror.is_empty() and PropLod.Batch.could_contribute(box, mirror, sunlight, floor_y))):
					with_shadows += batch.triangles
		if (by_instance > by_batch or by_batch > total
				or by_instance > with_shadows or with_shadows > total):
			push_error("Unexpected frustum counts for " + shot.name)
			quit(1)
			return
		print(shot.name, " batch=", by_batch, " instance=", by_instance,
				" including_shadows_and_reflections=", with_shadows)
	quit()


func _measure_batch(node: MultiMeshInstance3D) -> Dictionary:
	var multi := node.multimesh
	var mesh := multi.mesh as ArrayMesh
	var triangles := 0
	for i in mesh.get_surface_count():
		var indices := mesh.surface_get_array_index_len(i)
		triangles += (indices if indices > 0 else mesh.surface_get_array_len(i)) / 3
	var boxes: Array[AABB] = []
	var bounds := AABB()
	var count := multi.visible_instance_count
	if count < 0:
		count = multi.instance_count
	for i in count:
		var world := node.global_transform * multi.get_instance_transform(i)
		var box := world * mesh.get_aabb()
		boxes.append(box)
		bounds = box if i == 0 else bounds.merge(box)
	return {"triangles": triangles, "boxes": boxes, "bounds": bounds}


func _intersects(box: AABB, planes: Array[Plane]) -> bool:
	# Frustum planes point outwards. Keep boxes touching a plane.
	var center := box.get_center()
	var half_size := box.size * 0.5
	for plane in planes:
		if plane.distance_to(center) > plane.normal.abs().dot(half_size) + 0.0001:
			return false
	return true
