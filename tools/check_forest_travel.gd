extends SceneTree

## Run on Forward+ with the production camera. The dummy renderer has no
## instance uniform allocation and does not retain MultiMesh transforms.
const Entry := preload("res://scenes/pcg_test.tscn")
const Forest := preload("res://scripts/pcg/forest_hlod.gd")
const ROUTE := [
	[Vector3(-42.1, 8.5, -27.1), Vector3(2.6, 3.6, 6.1)],
	[Vector3(-54.1, 8.6, -24.6), Vector3(6, 2.5, 2)],
	[Vector3(-99.3, 8.7, -13.4), Vector3(-1, 8, -0.3)],
	[Vector3(-95.2, 3.3, 291.1), Vector3(3, 1, 2.1)],
	[Vector3(-281, 5.8, 235.4), Vector3(-5.7, 2.1, 4.5)],
]

var _forests: Array[Forest] = []
var _population := 0
var _failed := false
var _local_draws := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not RenderingServer.get_rendering_device():
		push_error("Forest travel requires a rendering device")
		quit(1)
		return
	seed(2485)
	var entry := Entry.instantiate()
	entry.playable = true
	entry.weather_seed_override = 2485
	change_scene_to_node(entry)
	await scene_changed
	# Drive only the camera and forest controllers during this render test.
	paused = true
	var camera: Camera3D = entry.camera
	camera.set_process(false)
	camera.set_physics_process(false)
	for node in entry.find_children("*", "Node3D", true, false):
		if node is Forest:
			node.set_process(false)
			_forests.append(node)
			# Count the generator's trunk bodies before the first HLOD update.
			# The separate PCG test owns the per-district generation totals.
			var bodies: Array[Node] = node._local.find_children("*", "StaticBody3D", false, false)
			_population += bodies.size()
			if bodies.size() != node._poses.size():
				push_error("Forest and collision counts differ at %s" % node.get_path())
				_failed = true
	var travel := PackedInt64Array()
	var moving := PackedInt64Array()
	for lap in 2:
		for stop in ROUTE:
			for step in 6:
				camera.global_position = stop[0] + stop[1] + Vector3.RIGHT * (step - 3) * 0.19
				camera.look_at(stop[0])
				camera.fov = 50
				await process_frame
				var start := Time.get_ticks_usec()
				for forest in _forests:
					forest.update_detail()
				var elapsed := Time.get_ticks_usec() - start
				if step == 0:
					travel.append(elapsed)
				else:
					moving.append(elapsed)
				await RenderingServer.frame_post_draw
			_check_stop(lap)
	if _local_draws == 0:
		push_error("Route did not exercise the full-detail grove")
		_failed = true
	print("FOREST travel_us=", travel, " moving_us=", moving)
	print("PASS_FOREST_TRAVEL=", not _failed)
	quit(1 if _failed else 0)


func _check_stop(lap: int) -> void:
	var occupied := 0
	var idle := 0
	var hidden := 0
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		if RenderingServer.instance_geometry_get_shader_parameter_list(node.get_instance()).is_empty():
			continue
		occupied += 1
		if not node.is_visible_in_tree():
			hidden += 1
		if node.get_parent() is Forest and node.multimesh.visible_instance_count == 0:
			idle += 1
	var trees := 0
	var signature := []
	for forest in _forests:
		trees += forest._poses.size()
		signature.append(forest._levels)
		var parts := 0
		var host: Node3D = forest if forest.visible else forest._local
		if forest.get_child_count() > forest._batches.size() + 2 or forest.visible == forest._local.visible:
			push_error("Invalid forest batch lifecycle at %s" % forest.get_path())
			_failed = true
		for node in host.get_children():
			if node is MultiMeshInstance3D and node.visible:
				var mm: MultiMesh = node.multimesh
				if host == forest._local:
					_local_draws += 1
					if node.material_override not in [forest._bark, forest._foliage]:
						push_error("Full-detail material missing at %s" % node.get_path())
						_failed = true
				parts += mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
		if parts != 2 * forest._poses.size():
			push_error("Missing or duplicate tree parts at %s" % host.get_path())
			_failed = true
		for key in forest._batches:
			var batch: MultiMeshInstance3D = forest._batches[key]
			var owners: Array = forest._owners[key]
			if owners.is_empty() or not batch.visible \
					or batch.multimesh.visible_instance_count != owners.size():
				push_error("Stale forest batch at %s" % batch.get_path())
				_failed = true
				continue
			var level := forest._levels[owners.front()]
			var crown: bool = forest._parts[owners.front()][level][1] == key[0]
			var mesh: Mesh = key[0]
			var material := forest._foliage if crown else forest._bark
			# The batch key stays bound to the volume when a distant card is active.
			if crown and level >= 3 and forest._cards and forest._cards.cards.has(mesh):
				var card: Forest.Cards.Card = forest._cards.cards[mesh]
				if card.atlas and card.mesh and card.material \
						and card.material.get_shader_parameter(&"directions") == card.atlas:
					mesh = card.mesh
					material = card.material
			if batch.multimesh.mesh != mesh or batch.material_override != material \
					or (crown and material == forest._foliage \
					and batch.get_instance_shader_parameter(&"distant_crown") != (level >= 3)):
				push_error("Stale forest material at %s" % batch.get_path())
				_failed = true
		for i in forest._poses.size():
			for part in 2:
				var key := forest._key(i, forest._levels[i], part)
				var slot: int = forest._slots[part][i]
				var mm: MultiMesh = forest._batches[key].multimesh
				if forest._owners[key][slot] != i \
						or not mm.get_instance_transform(slot).is_equal_approx(forest._poses[i]):
					push_error("Incorrect placement for tree %d in %s" % [i, forest.get_path()])
					_failed = true
	print("STOP ", lap, " occupied=", occupied, " hidden=", hidden, " idle=", idle,
			" trees=", trees, " levels=", hash(signature))
	if not _population or trees != _population or occupied >= 4096 or idle > _forests.size() * 2:
		push_error("Unexpected tree count or shader instance usage")
		_failed = true
