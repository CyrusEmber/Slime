extends RefCounted

## One fixed camera, paired controls in reverse order. These are sensitivities,
## not additive costs. Removing opaque meshes exposes previously covered pixels.
const Room := preload("res://scripts/render/room_openings.gd")
const Stone := preload("res://scripts/render/lab_stone.gd")
const GLASS := preload("res://scripts/pcg/mainland/nest.gd").GLASS
const MODES := ["full", "no_samples", "flat_lit", "full", "no_bell", "no_props_glass",
		"no_glass", "no_skin", "full", "no_lab_opaque", "no_lab", "full", "no_meadow", "no_water", "full"]


func _read(vp: RID, kind: int, info: int) -> int:
	return RenderingServer.viewport_get_render_info(vp, kind, info)


func _sample(vp: RID, mode: String) -> bool:
	for i in 30:
		await RenderingServer.frame_post_draw
	var gpu := PackedFloat64Array()
	var cpu := PackedFloat64Array()
	for i in 72:
		await RenderingServer.frame_post_draw
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
	gpu.sort()
	cpu.sort()
	var visible := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
	var shadow := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
	var draws := RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
	var tris := RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME
	print("SPAWN_GPU ", JSON.stringify({"mode": mode, "gpu": gpu[36], "p95": gpu[68],
			"cpu": cpu[36], "draws": _read(vp, visible, draws), "primitives": _read(vp, visible, tris),
			"shadows": _read(vp, shadow, draws)}))
	return gpu[36] > 0.0 and cpu[36] > 0.0


func measure(tree: SceneTree, island: Node3D, body: Node3D) -> bool:
	var occluder := island.find_child("LaboratoryOcclusion", true, false)
	var skin := body.get_node_or_null("GelSkin") as MeshInstance3D
	if not occluder or not skin or tree.root.size != Vector2i(3840, 2160):
		return false
	var vp := tree.root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	RenderingServer.render_loop_enabled = true
	for i in 75:
		await RenderingServer.frame_post_draw
	var opaque: Array[Node3D] = []
	var bell: Array[Node3D] = []
	var props: Array[Node3D] = []
	var costs := {}
	var water := island.get_node_or_null("Water") as MeshInstance3D
	var meadow: Array[Node3D] = []
	for layer in island.find_children("Meadow", "Node3D", true, false):
		for batch in layer.get_children():
			if batch is MultiMeshInstance3D and batch.is_visible_in_tree():
				meadow.append(batch)
	if not water or not water.is_visible_in_tree() or meadow.is_empty():
		return false
	for node: MultiMeshInstance3D in occluder.get_parent().find_children("Lab_*", "MultiMeshInstance3D", false, false):
		if not node.visible:
			continue
		var id := String(node.name).trim_prefix("Lab_")
		if id in ["culture_bell", "rolled_lip"]:
			bell.append(node)
		elif id in GLASS:
			props.append(node)
		else:
			opaque.append(node)
		var mesh := node.multimesh.mesh
		var triangles := 0
		for i in mesh.get_surface_count():
			triangles += maxi(mesh.surface_get_array_index_len(i), mesh.surface_get_array_len(i)) / 3
		costs[id] = triangles * node.multimesh.instance_count
	if opaque.is_empty() or bell.is_empty() or props.is_empty() or not skin.visible:
		return false
	print("SPAWN_KIT ", JSON.stringify(costs))
	# The live fallback and dual-map mode own shader variants. Editing
	# the preloaded default would silently measure an unchanged frame.
	var room := Room.at(tree.root, island.camera.global_position) as Room
	if not room or not room._host.has_meta(Stone.KEY):
		return false
	var maps: Stone = room._host.get_meta(Stone.KEY)
	var shader := maps.stone.shader
	if not shader or shader != maps.plaster.shader or not is_equal_approx(tree.root.scaling_3d_scale, 1.0):
		return false
	print("SPAWN_MATERIAL ", Stone.Mode.keys()[maps.mode])
	var original := shader.code
	var neutral := "vec4 neutral(vec2 p) { return vec4(0.5); }\n"
	var constant := original.replace("float mineral(vec2 p)", neutral + "float mineral(vec2 p)")
	constant = constant.replace("live_minerals(tile)", "neutral(tile)")
	for source in ["stone_detail", "minerals", "stone_response"]:
		constant = constant.replace("texture(" + source + ",", "neutral(")
	if constant == original or "vec4 neutral" not in constant or "neutral(tile)" not in constant \
			or "texture(stone_" in constant or "texture(minerals" in constant:
		return false
	var flat := "void fragment() { ALBEDO = COLOR.rgb; ROUGHNESS = 0.82; }"
	var lit := original.get_slice("void fragment()", 0) + flat
	var variants := {"no_samples": constant, "flat_lit": lit}
	var order := MODES.duplicate()
	order.reverse()
	var ok := true
	for mode in MODES + order:
		var code: String = variants.get(mode, original)
		if shader.code != code:
			shader.code = code
		for node in opaque:
			node.visible = mode not in ["no_lab_opaque", "no_lab"]
		for node in bell:
			node.visible = mode not in ["no_bell", "no_glass", "no_lab"]
		for node in props:
			node.visible = mode not in ["no_props_glass", "no_glass", "no_lab"]
		skin.visible = mode != "no_skin"
		water.visible = mode != "no_water"
		for node in meadow:
			node.visible = mode != "no_meadow"
		if not await _sample(vp, mode):
			ok = false
	return ok and shader.code == original and maps.stone.shader == shader and maps.plaster.shader == shader
