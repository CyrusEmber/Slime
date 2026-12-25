extends SceneTree
## Real imported meshes use the same worker budget as custom NPC readers.
const Scheduler := preload("res://scripts/gen/world_load.gd")
const MODEL := "res://data/ember/ember_halo.obj"
var scheduler := Scheduler.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(scheduler)
	scheduler.set_process(false)
	var passed: bool = await _exercise()
	scheduler.free()
	print("PASS_model_stream=", passed)
	quit(0 if passed else 1)


func _model(x: float) -> Scheduler.ModelStream.Ticket:
	var anchor := Node3D.new()
	anchor.position.x = x
	root.add_child(anchor)
	return scheduler.register_model(anchor, MODEL)


func _exercise() -> bool:
	var stream := scheduler.models
	var here := Vector3.ZERO
	var far := _model(42)
	var approaching := _model(35)
	var behind := _model(-35)
	var ahead := Vector3.RIGHT * 8
	stream.update(here, ahead)
	if far.reads or behind.reads or approaching.reads != 1:
		return false
	for i in 200:
		await process_frame
		stream.update(here, ahead)
		if not approaching.reading:
			break
	if approaching.visual or not (approaching.prepared.get("resource") is Mesh):
		return false
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.look_at_from_position(Vector3(7, 0, 0), approaching.anchor.global_position)
	stream.update(here, here, camera)
	if not (approaching.visual is MeshInstance3D) or approaching.detailed or far.reads:
		return false
	camera.free()
	var instance := approaching.visual
	for x in [19, 17, 14]:
		stream.update(Vector3.RIGHT * x, here)
		if approaching.detailed != (x >= 17) or instance != approaching.visual:
			return false
	stream.update(Vector3.LEFT * 4, here)
	if approaching.visual or not approaching.anchor.is_inside_tree():
		return false
	for ticket in [approaching, behind, far]:
		ticket.anchor.free()
	for i in 200:
		await process_frame
		stream.update(here, here)
		if stream.tickets.is_empty():
			break
	if not stream.tickets.is_empty():
		return false
	var nearest := _model(2)
	var next := _model(4)
	var third := _model(8)
	scheduler.landing = here
	if scheduler.entry_ready() or not nearest.reading or not next.reading or third.reads:
		return false
	var count := 0
	for i in 200:
		await process_frame
		var ready := scheduler.entry_ready()
		var mounted := int(nearest.visual != null) + int(next.visual != null) + int(third.visual != null)
		if mounted > count + 1 or ready != (mounted == 3):
			return false
		count = mounted
		if ready:
			break
	var removed := _model(5)
	stream.update(here, here)
	removed.anchor.free()
	# Exit with a pending read. The scheduler must join even if the anchor is gone.
	return count == 3 and removed.reading
