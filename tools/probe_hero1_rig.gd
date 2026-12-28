extends "res://tools/probe_hero1_cloth.gd"

## Exercise the submitted skin with the existing GPU cloth solver, outside both game scenes.
const Assembly := preload("res://scripts/hero1/hero1_assembly.gd")
const SKIN := "res://production/models/hero1/parts/rig/latest/"


func _run() -> void:
	var entry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SKIN + "preview.json")).files.center
	var path := SKIN + String(entry.file)
	if FileAccess.get_sha256(path) != entry.sha256:
		push_error("Rig preview changed while loading")
		quit(1)
		return
	var model := _load_glb(path)
	if not model:
		quit(1)
		return
	root.add_child(rig)
	rig.add_child(model)
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.size() != 1:
		push_error("Expected one Hero1 skeleton")
		quit(1)
		return
	var sk := skeletons[0] as Skeleton3D
	var bones := PackedStringArray()
	for i in sk.get_bone_count():
		bones.append(sk.get_bone_name(i).replace(".", "_"))
	for bone in ["Root", "Pelvis", "Spine", "Chest", "Neck", "Head", "Weapon", "Nape2", "Cape3_C"]:
		failed = failed or not bones.has(bone)
	var limbs := ["Clavicle", "Pauldron", "Sleeve", "UpperArm", "Forearm", "Hand", "Socket",
			"Bracer", "Thigh", "Shin", "Greave", "Foot", "Toe"]
	for side in ["_L", "_R"]:
		for part in limbs:
			failed = failed or not bones.has(part + side)
		for finger in ["Thumb", "Index", "Middle", "Ring", "Little"]:
			for j in range(1, 4):
				failed = failed or not bones.has(finger + "_" + str(j) + side)
	if failed:
		push_error("Missing Hero1 bones in " + str(bones))
		quit(1)
		return

	rig.start_cape()
	var dressing := Assembly.new()
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	var garments := 0
	for piece: MeshInstance3D in meshes:
		if not piece.skin or piece.get_node_or_null(piece.skeleton) != sk:
			push_error("Detached skin on " + piece.name)
			failed = true
			break
		var label := String(piece.name)
		if label in ["Hood", "Cape | Folded mantle", "Cape | Ashen Pilgrim"]:
			garments += 1
			var count := piece.mesh.get_surface_count()
			dressing._fabric(piece, rig, label)
			for surface in count:
				var data := piece.mesh.surface_get_arrays(surface)
				var fabric := piece.get_active_material(surface) as ShaderMaterial
				if data[Mesh.ARRAY_BONES] == null or data[Mesh.ARRAY_WEIGHTS] == null \
						or not fabric or fabric.get_shader_parameter("positions") != rig.cape._positions_tex:
					push_error("Lost skin or GPU cloth binding on " + label)
					failed = true
	dressing.free()
	if failed or garments != 3 or meshes.size() != int(entry.meshes):
		push_error("Rig binding failed. Meshes %d, cloth %d" % [meshes.size(), garments])
		quit(1)
		return

	for tick in 150:
		await RenderingServer.frame_post_draw
	_sample()
	var rest: float = _measure(0.20)[2]
	rig.wind(Vector3(1.4, 0.25, -0.8))
	var travel := 0.0
	for tick in 90:
		await RenderingServer.frame_post_draw
		_sample()
		travel = maxf(travel, absf(_measure(0.20)[2] - rest))
	print("Hero1 bones=", bones.size(), " skins=", meshes.size(), " garments=", garments,
			" cape particles=", points.size(), " wind travel=", travel)
	quit(1 if failed or travel < 0.005 else 0)
