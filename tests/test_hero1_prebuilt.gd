extends "res://tests/batch_case.gd"
## Exercise the editor preflight and compare the mounted fit to live import.
const Hero := preload("res://scripts/hero1/hero1.gd")
const Loader := preload("res://scripts/gen/pilgrim_load.gd")
const Files := preload("res://addons/hero1_export/files.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not Files.prepare_for_play():
		_case_done(1)
		return
	var loader := Loader.new()
	loader.begin()
	while loader.busy():
		await process_frame
	var data := loader.take()
	if not loader.preassembled:
		_case_done(1)
		return
	var parts := {}
	for id in Files.SOURCES:
		parts[id] = Files.resolve(id)
	parts.vespers.runtime_digest = "stale"
	var valid := Files.prebuilt_path(parts, true).is_empty()
	var baked := Hero.new()
	baked.prepared = data
	root.add_child(baked)
	var original := Hero.new()
	root.add_child(original)
	valid = valid and baked.version == original.version and baked.digest == original.digest \
			and baked.wearable.rest == original.wearable.rest and baked.sword != null
	for path in ["Torso", "Visor"] + Hero.LIMBS:
		if path in ["Upper", "Forearm"]:
			continue
		valid = valid and _match(original.get_node(path), baked.get_node(path), original.wearable)
		if path in Hero.LIMBS:
			valid = valid and _match(original.get_node(path + "R"), baked.get_node(path + "R"), original.wearable)
	var other := Hero.new()
	other.prepared = data
	root.add_child(other)
	var cloak := "Torso/Cape | Ashen Pilgrim"
	valid = valid and other.get_node(cloak).get_active_material(0) != baked.get_node(cloak).get_active_material(0) \
			and other.wearable.bones != baked.wearable.bones and other.sword != baked.sword
	other.free()
	baked.free()
	original.free()
	print("PASS_hero1_prebuilt=", valid)
	_case_done(0 if valid else 1)


func _match(source: Node3D, fitted: Node3D, skip: Node) -> bool:
	if not fitted or source.get_class() != fitted.get_class() or not source.transform.is_equal_approx(fitted.transform):
		push_error("Hero1 transform mismatch at " + str(source.get_path()))
		return false
	if source is MeshInstance3D:
		if source.mesh.get_surface_count() != fitted.mesh.get_surface_count() or source.layers != fitted.layers:
			return false
		for i in source.mesh.get_surface_count():
			var a: Array = source.mesh.surface_get_arrays(i)
			var b: Array = fitted.mesh.surface_get_arrays(i)
			if a[Mesh.ARRAY_VERTEX] != b[Mesh.ARRAY_VERTEX] or a[Mesh.ARRAY_INDEX] != b[Mesh.ARRAY_INDEX]:
				push_error("Hero1 geometry mismatch at " + str(source.get_path()))
				return false
	for child in source.get_children():
		if child == skip or not child is Node3D or String(child.name).begins_with("@"):
			continue
		if not _match(child, fitted.get_node_or_null(NodePath(child.name)), skip):
			return false
	return true
