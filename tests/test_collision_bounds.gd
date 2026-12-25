extends SceneTree

const Kingdom := preload("res://scripts/gen/kingdom.gd")
var _passed := true
var _warnings: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		_passed = false


func _run() -> void:
	var guard := root.get_node("CollisionBounds")
	guard.risk_found.connect(func(message: String): _warnings.append(message))
	var surface := Kingdom.Surface.new()
	surface.build(2167, true)
	var vault := Kingdom.Depths.new()
	vault.build(2167, true)
	_verify_parts(surface, Transform3D.IDENTITY)
	var pose := Transform3D(Basis(Vector3.UP, PI), Vector3.UP)
	pose.basis.y *= Kingdom.VAULT_SCALE
	_verify_parts(vault, pose)
	for flight in [surface.stairs, surface.ramps]:
		var joined := PackedVector3Array()
		for chunk in Kingdom.flight_chunks(flight):
			_check(chunk.size() == 6, "Keep both triangles of each flight")
			joined.append_array(chunk)
		_check(joined == flight, "Flight geometry changed")
	var body := StaticBody3D.new()
	root.add_child(body)
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(80, 1, 80)
	_add(body, floor_shape, "Floor")
	_add(body, floor_shape, "Transient").free()
	await process_frame
	_check(_warnings.is_empty(), "A solid floor is not sparse")
	var faces := BoxMesh.new().get_faces()
	var sparse := ConcavePolygonShape3D.new()
	sparse.set_faces(faces + Transform3D(Basis.IDENTITY, Vector3.RIGHT * 6) * faces)
	var pair := _add(body, sparse, "Separated")
	pair.scale = Vector3.ONE * 2
	await process_frame
	_check(_warnings.size() == 1 and _warnings[0].contains("Separated"), "Check deferred world scale")
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(10, 10)
	mesh.subdivide_width = 9
	mesh.subdivide_depth = 9
	var dense := ConcavePolygonShape3D.new()
	dense.set_faces(mesh.get_faces())
	for i in 3:
		_add(body, dense, "Sheet%d" % i)
	await process_frame
	_check(_warnings.size() == 2 and _warnings[-1].contains("Overlapping"), "Detect common overlap")
	body.free()
	_check(guard._large_meshes.is_empty(), "Release prior world bounds")
	_warnings.clear()
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	await process_frame
	await process_frame
	_check(not guard._large_meshes.is_empty(), "Inspect generated terrain")
	_check(_warnings.is_empty(), "Generated island has unexpected collision risks")
	unload_current_scene()
	await process_frame
	_check(guard._large_meshes.is_empty(), "Clean up generated bounds on restart")
	print("PASS_COLLISION_BOUNDS=", _passed)
	quit(0 if _passed else 1)


func _add(body: StaticBody3D, shape: Shape3D, label: String) -> CollisionShape3D:
	var node := CollisionShape3D.new()
	node.name = label
	body.add_child(node)
	node.shape = shape
	return node


func _verify_parts(kit: RefCounted, pose: Transform3D) -> void:
	var expected := {}
	for key: String in kit._groups:
		if not key.ends_with("_box") and not key.ends_with("_shaft"):
			continue
		var group: Dictionary = kit._groups[key]
		var proxy: PackedVector3Array = group.mesh.get_faces()
		for placement: Transform3D in group.poses:
			var size := placement.basis.get_scale().abs()
			if size.length() >= 1.0 and size[size.min_axis_index()] >= 0.08:
				_count(expected, pose * (placement * proxy))
	if kit is Kingdom.Surface:
		# Reconstruct the expected solids from the source pieces, before
		# grouping into physics chunks. Keep multiplicity and winding.
		if kit._shapes.has("carving"):
			var post: PackedVector3Array = kit._shapes.carving.get_faces()
			for placement: Transform3D in kit._groups[kit.TIMBER + "_carving"].poses:
				_count(expected, pose * (placement * post))
		for home in kit.houses:
			_count(expected, pose * (home.pose * home.contacts))
		for home in kit.buildings.models:
			_count(expected, pose * (home.pose * home.contacts))
		for faces: PackedVector3Array in kit.porch_contacts:
			_count(expected, pose * faces)
		for site in [kit, kit.buildings]:
			for item in site.samples:
				var faces: PackedVector3Array = site.pool.mesh(item.asset, item.seed).get_faces()
				_count(expected, pose * (item.transform * faces))
	var city := Kingdom.new()
	var layer := city._ground
	layer.transform = pose
	city.add_child(layer)
	var body := city._build_solids(layer, kit.solid_chunks())
	var actual := {}
	_check(body.get_child_count() > 1, "Separate distant structures")
	for node: CollisionShape3D in body.get_children():
		_check(node.shape.backface_collision, "Keep backface contacts")
		_count(actual, node.shape.get_faces())
	_check(actual == expected and not actual.is_empty(), "Keep all transformed triangles and winding")
	city.free()


func _count(counts: Dictionary, faces: PackedVector3Array) -> void:
	for i in range(0, faces.size(), 3):
		var triangle := faces.slice(i, i + 3)
		counts[triangle] = counts.get(triangle, 0) + 1
