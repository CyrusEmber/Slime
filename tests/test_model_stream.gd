extends SceneTree
## Real imported meshes use the same worker budget as custom NPC readers.
const Scheduler := preload("res://scripts/gen/world_load.gd")
const MODEL := "res://data/ember/ember_halo.obj"
var scheduler := Scheduler.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	scheduler.name = "WorldLoad"
	root.add_child(scheduler)
	scheduler.set_process(false)
	var passed: bool = await _budget()
	if passed:
		passed = await _exercise()
	scheduler.free()
	print("PASS_model_stream=", passed)
	quit(0 if passed else 1)


func _model(x: float) -> Scheduler.ModelStream.Ticket:
	var anchor := Node3D.new()
	anchor.position.x = x
	root.add_child(anchor)
	return scheduler.register_model(anchor, MODEL)


## A slow, indivisible task must not start another queue with a fresh allowance.
func _budget() -> bool:
	scheduler.landing = Vector3.ZERO
	await process_frame
	var calls := []
	var actors := [Node3D.new(), Node3D.new()]
	var host := Node3D.new()
	root.add_child(host)
	for actor in actors:
		root.add_child(actor)
	actors[1].position.x = 500
	scheduler.queue_setup(func():
		calls.append("setup")
		OS.delay_usec(Scheduler.BATCH_USEC + 1000))
	scheduler.queue_actor(actors[0], calls.append.bind("actor"))
	scheduler.queue_actor(actors[1], calls.append.bind("far"))
	scheduler.queue_landmark(host, AABB(), func():
		calls.append("landmark")
		OS.delay_usec(Scheduler.BATCH_USEC + 1000))
	scheduler.queue_detail(Vector2.ZERO, calls.append.bind("detail"))
	if not calls.is_empty() or scheduler.entry_ready() or scheduler.entry_ready() or calls != ["setup"]:
		return false
	const Overhead := preload("res://scripts/ui/overhead_text.gd")
	var marker := Overhead.new()
	root.add_child(marker)
	if marker.label:
		return false
	root.set_meta(Overhead.ENABLED, true)
	marker.request_debug(root)
	if marker.label or scheduler.entry_ready() or marker.label:
		return false
	var ticket := _model(1)
	ticket.prepared = {"resource": BoxMesh.new()}
	if scheduler.entry_ready() or ticket.visual:
		return false
	# Even immediate neighbors and visible landmarks must wait.
	if scheduler._commit_nearby(Vector2.ZERO, Vector2.ZERO) or calls != ["setup"]:
		return false
	for i in 5:
		await process_frame
		if scheduler.entry_ready():
			break
		if calls.has("landmark") and calls.has("detail"):
			return false
	if not ticket.visual or calls != ["setup", "actor", "landmark", "detail"] or scheduler._actors.size() != 1:
		return false
	if not marker.label:
		return false
	root.remove_meta(Overhead.ENABLED)
	marker.request_debug(root)
	if marker.label:
		return false
	# Switching off while creation is pending must cancel the queued label.
	root.set_meta(Overhead.ENABLED, true)
	marker.request_debug(root)
	root.remove_meta(Overhead.ENABLED)
	marker.request_debug(root)
	await process_frame
	scheduler.landing = actors[1].position
	if not scheduler.entry_ready() or not scheduler.entry_ready() or calls.count("far") != 1 or marker.label:
		return false
	marker.free()
	ticket.anchor.free()
	scheduler.models.update(Vector3.ZERO, Vector3.ZERO)
	for actor in actors:
		actor.free()
	host.free()
	return true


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
