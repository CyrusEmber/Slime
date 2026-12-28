extends SceneTree
## Offline assembly for the playable pilgrim. No scene or source asset is written.
const Assembly := preload("res://scripts/hero1/hero1_assembly.gd")
const Vespers := preload("res://scripts/hero1/hero1_vespers.gd")
const Files := preload("res://addons/hero1_export/files.gd")


func _initialize() -> void:
	_build.call_deferred()


func _build() -> void:
	var parts := {}
	for id in Files.SOURCES:
		parts[id] = Files.resolve(id)
		if parts[id].is_empty():
			quit(1)
			return
	if not Files.prebuilt_path(parts, true).is_empty():
		print("PASS_prebuilt_hero1=current")
		quit(0)
		return
	var hero := Assembly.new()
	root.add_child(hero)
	if not hero.load_latest(false, null):
		quit(1)
		return
	var sword := Vespers.load_latest({}, true)
	if not sword:
		quit(1)
		return
	Vespers.rest_pose(hero, sword)
	var result := Resource.new()
	var key := Files.build_key(parts)
	result.set_meta("key", key)
	result.set_meta("version", hero.version)
	result.set_meta("digest", hero.digest)
	result.set_meta("ao", hero.has_baked_ao)
	result.set_meta("emission_scale", sword.get_meta("emission_scale", 0.0))
	result.set_meta("body", _children(hero, hero.wearable))
	var chain := []
	# Preserve the already skinned strands and the authored pendant pieces.
	# Flame material overrides and lights belong to the live simulation.
	for group in [hero.wearable.get_child(0), hero.wearable.pendant]:
		for piece in group.get_children():
			if piece is MeshInstance3D and not piece.get_script():
				chain.append(_row(piece, null, true))
	result.set_meta("chain", chain)
	result.set_meta("rest", hero.wearable.rest)
	hero.free()
	if chain.size() != 42 or not _save(result, key):
		push_error("Failed to save Hero1 rest fit, chain pieces=%d" % chain.size())
		quit(1)
		return
	print("PASS_prebuilt_hero1=", key)
	quit(0)


func _children(node: Node3D, skip: Node) -> Array:
	var rows := []
	for child in node.get_children():
		if child != skip:
			rows.append(_row(child, skip))
	return rows


func _row(node: Node3D, skip: Node, necklace := false) -> Dictionary:
	var row := {"label": node.name, "pose": node.transform, "visible": node.visible,
			"children": _children(node, skip)}
	if node is MeshInstance3D:
		row.mesh = node.mesh
		row.material = node.material_override
		row.shadow = node.cast_shadow
		row.fabric = node.name == &"Hood" or String(node.name).begins_with("Cape | ")
		row.overrides = {}
		if not necklace:
			for i in node.mesh.get_surface_count():
				var material: Material = node.get_surface_override_material(i)
				if material:
					row.overrides[i] = material
		var joint := String(node.get_parent().name).trim_suffix("R")
		if Assembly.LOWER_PATINA.has(joint):
			var shade: float = Assembly.LOWER_PATINA[joint]
			row.tint = Color(shade, shade, shade)
	return row


func _save(resource: Resource, key: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(Files.PREBUILT) != OK:
		return false
	var temp := Files.PREBUILT + "pending-%d" % OS.get_process_id()
	if ResourceSaver.save(resource, temp + ".res") != OK:
		return false
	var checksum := FileAccess.get_sha256(temp + ".res")
	var index := FileAccess.open(temp + ".json", FileAccess.WRITE)
	if not index or checksum.is_empty():
		return false
	index.store_string(JSON.stringify({"key": key, "recipe": Files.recipe_key(), "sha256": checksum}))
	index.flush()
	var ok := index.get_error() == OK
	index.close()
	return ok and DirAccess.rename_absolute(temp + ".res", Files.PREBUILT + "pilgrim.res") == OK \
			and DirAccess.rename_absolute(temp + ".json", Files.PREBUILT + "pilgrim.json") == OK
