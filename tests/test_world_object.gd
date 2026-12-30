extends SceneTree

const Objects := preload("res://scripts/world/world_object.gd")
const Batch := preload("res://scripts/environment/prop_lod.gd").Batch
const Mushroom := preload("res://scripts/biomes/meadow/bounce_mushroom.gd")
const Models := preload("res://assets/models/biomes/meadow/creatures.gd")
var ok := true


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		push_error(label)
		ok = false


func _pickup(item: Node3D) -> bool:
	if not item.visible:
		return false
	item.hide()
	return true


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var other := Node3D.new()
	root.add_child(other)
	var probe := Node3D.new()
	for channel in [&"motion", &"action_clock", &"pickup"]:
		var providers := [{channel: "first"}, {channel: "second"}]
		_check(Objects.Capabilities.conflict(&"test", providers).contains(channel), "identify duplicate writer")
		_check(not Objects.bind(world, probe, &"test", 1, {}, null, providers), "reject conflicting writers")
	var feet := [{&"skeleton": true, &"ground": true}]
	var required := Objects.Capabilities.FOOT_IK
	_check(not Objects.bind(world, probe, &"test", 1, {}, null, feet, required), "missing solver")
	_check(Objects.lookup(probe) == null, "failed bindings leave no state")
	feet.append({&"foot_solver": true, &"motion": "walking"})
	_check(Objects.bind(world, probe, &"test", 1, {}, null, feet, required), "one active mode")
	world.add_child(probe)
	_check(not Objects.mount(other, probe, {"species": "test"}) and probe.get_parent() == world,
			"failed mount cannot steal an existing binding")
	probe.free()
	for id in [&"fruit", &"pebble"]:
		var item := Node3D.new()
		var record := {"id": "slot", "species": id}
		_check(not Objects.bind(world, item, id, "slot", {&"pickup": Callable()}), "bad callback")
		Objects.mount(world, item, record, -1, {&"pickup": _pickup.bind(item)})
		var old: Objects = Objects.lookup(item)
		_check(old.query(world).definition == id and old.query(other).is_empty(), "world scope")
		_check(not Objects.bind(other, item, id, "slot"), "unique owner")
		_check(old.invoke(world, &"pickup", []) and not old.invoke(world, &"pickup", []), "one pickup")
		_check(old.release(world) and not old.release(world), "release once")
		_check(Objects.bind(world, item, id, "slot"), "rebind")
		_check(not old.invoke(world, &"pickup", []) and not old.release(world), "stale binding")
		var current: Objects = Objects.lookup(item)
		item.free()
		_check(not current.valid(world), "destroyed")
	var batch := Batch.new()
	var runtime := preload("res://scripts/activity/runtime.gd").new()
	runtime.attach(world)
	var baseline := runtime.entities.stats()
	var children := world.get_child_count()
	batch.role = &"stone"
	for i in 4096:
		batch.transforms.append(Transform3D(Basis.IDENTITY, Vector3(i % 64, 0, i >> 6)))
	batch.node = preload("res://scripts/environment/mesh_batch.gd").build(BoxMesh.new(), null, batch.transforms)
	batch.multi = batch.node.multimesh
	world.add_child(batch.node)
	_check(batch.describe(0).definition == &"stone" and batch.describe(4095).transform.origin == Vector3(63, 0, 63)
			and batch.describe(4096).is_empty(), "batch query")
	var key: Array = batch.describe(0).key
	var lod := preload("res://scripts/environment/prop_lod.gd").new()
	lod.move_instance(batch, 0, Transform3D(Basis.IDENTITY, Vector3.RIGHT))
	_check(batch.describe(0).key == key and batch.describe(0).transform.origin == Vector3.RIGHT, "stable batch key")
	_check(batch.multi.instance_count == 4096 and world.get_child_count() == children + 1
			and batch.node.get_child_count() == 0 and runtime.schedulers().is_empty()
			and runtime.entities.stats().entities == baseline.entities, "no per-stone actor or scheduler")
	await physics_frame
	await process_frame
	_check(not batch.node.is_processing() and not batch.node.is_physics_processing()
			and runtime.schedulers().is_empty() and runtime.entities.stats().entities == baseline.entities,
			"idle batch stays unscheduled after deferred setup")
	lod.free()
	batch.node.free()
	_check(batch.describe(0).is_empty() and world.get_child_count() == children, "unloaded batch")
	_check_body()
	_check_turns()
	world.free()
	other.free()
	print("PASS_WORLD_OBJECT=", ok)
	quit(0 if ok else 1)


func _check_turns() -> void:
	for accumulate in [false, true]:
		var animal := preload("res://scripts/ai/meadow_animal.gd").new()
		animal._accumulate_turns = accumulate
		animal.position.x = 1.0
		animal.rotation.y = PI / 6
		animal._record_motion(Vector3.ZERO, 0.0)
		animal.position.x = 0.0
		animal.rotation.y = 0.0
		animal._record_motion(Vector3.RIGHT, PI / 6)
		_check(animal._pose_travel == 2.0, "distance on reversal")
		_check(absf(absf(animal._pose_turn) - (PI / 3 if accumulate else 0.0)) < 0.00001, "turn policy")
		animal.lod.free()
		animal.pose.free()
		animal.encounter.free()
		animal.free()


func _check_body() -> void:
	var meshes := Models.mushroom()
	var reference := []
	for mode in 4:
		var cap := Mushroom.new()
		cap.setup(meshes, true)
		cap.refresh_visuals = mode == 0
		for step in 210:
			var clear := step in [0, 30]
			var bottom := 1.41 if clear else Mushroom.HEIGHT - cap.depth
			var launch := cap.sample(1, bottom, 0, -4.0 if clear else 0.0, 1.0, 1.0 / 60)
			if mode == 1 and step % 6 == 0:
				cap.refresh_pose()
			if mode == 2:
				cap.refresh_pose()
				cap.refresh_pose()
			var state := [cap._solid.position.y, cap.depth, cap._cool, cap.action, launch]
			if mode == 0:
				reference.append(state)
			else:
				_check(state == reference[step], "contact divergence at %d" % step)
		_check(cap.releases == 2, "normal and warning impulses")
		cap.free()
