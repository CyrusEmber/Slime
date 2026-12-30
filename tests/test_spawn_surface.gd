extends SceneTree
## Compare fresh, resized and returning soft bodies to the original attach
## path. Read the physics and render streams independently on every step.

const Course := preload("res://scripts/gen/phase_one.gd")
const STEPS := 110
const SIZES := [1.0, 0.8, 0.25, 0.08, 1.0]

var _passed := true
var _neighbors: Array[PackedInt32Array] = []
var _hinges: Array[Vector4i] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var course := Course.new()
	course.with_view = false
	course.slot_fixture = true
	root.add_child(course)
	var player: Node = course.player_state
	if not player.body.get_node("Slime").has_method(&"sample_surface"):
		push_error("This regression requires the project's rebuilt SlimeCage3D.")
		quit(1)
		return
	_check_topology()
	for ratio: float in SIZES:
		var reference := await _trajectory(player, ratio, false)
		var fast := await _trajectory(player, ratio, true)
		var matched := reference == fast and fast.size() == STEPS * 642 * 12
		_passed = _passed and matched
		print("ratio=", ratio, " positions_equal=", matched, " samples=", fast.size() / 12)
	if "--profile" in OS.get_cmdline_user_args():
		_profile(player.body.get_node("Slime"))
	course.free()
	for i in 3:
		await process_frame
	print("PASS_spawn_surface=", _passed)
	quit(0 if _passed else 1)


func _check_topology() -> void:
	# Replace a detached cage using equal-length inputs. Only identical data
	# may skip validation, and a failed replacement must keep the old mesh.
	var cage: SoftBody3D = ClassDB.instantiate("SlimeCage3D")
	cage.use_project_point_radius()
	var points := PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP, Vector3.BACK])
	var cells := PackedInt32Array([0, 2, 1, 3])
	var ok: bool = cage.set_tetrahedra(points, cells)
	var first := cage.mesh
	ok = ok and cage.set_tetrahedra(points.duplicate(), cells.duplicate()) and cage.mesh != first
	var second := cage.mesh
	cells[3] = 0
	ok = ok and not cage.set_tetrahedra(points, cells)
	cells[3] = 3
	points[3] = Vector3.ZERO
	ok = ok and not cage.set_tetrahedra(points, cells) and cage.mesh == second
	points[3] = Vector3.BACK * 2.0
	ok = ok and cage.set_tetrahedra(points, cells) and cage.mesh.get_aabb().size.z == 2.0
	ok = ok and first.get_aabb().size.z == 1.0 and second.get_aabb().size.z == 1.0
	cage.free()
	print("PASS_topology_replacement=", ok)
	_passed = _passed and ok


func _trajectory(player: Node, ratio: float, fast: bool) -> PackedByteArray:
	OS.set_environment("SLIME_REATTACH", "0" if fast else "1")
	OS.set_environment("SLIME_POINT_BATCH", "1" if fast else "0")
	var previous: SoftBody3D = player.body.get_node("Slime")
	player.volume_ratio = ratio
	player.spawn("water", player.checkpoint)
	var cage: SoftBody3D = player.body.get_node("Slime")
	_passed = _passed and cage.mesh != previous.mesh and cage._batch_surface == fast
	var ring: Dictionary = cage.get_rest_neighbors()
	_passed = _passed and ring.is_empty() != fast
	if fast and not ring.is_empty():
		_passed = _passed and ring.vertices == previous._crawl_vertices and ring.hinges == previous._hinges
		_passed = _passed and ring.neighbors == previous._crawl_neighbors and ring.hinges.size() == 1920
		# Resizing keeps the welded indices, but changes weights and volume.
		_passed = _passed and cage._areas == previous._areas and cage.volume() == previous.volume() \
				and cage._rest_diameter == previous._rest_diameter
		_passed = _passed and cage._crawl_neighbors.is_read_only() and cage._hinges.is_read_only()
		if not _hinges.is_empty():
			_passed = _passed and is_same(cage._hinges, _hinges) and is_same(cage._crawl_neighbors, _neighbors)
		_neighbors = cage._crawl_neighbors
		_hinges = cage._hinges
	var initial: Array = cage.get_rest_surface()
	_passed = _passed and initial.is_empty() != fast
	if not initial.is_empty():
		var uploaded := cage.mesh.surface_get_arrays(0)
		for stream in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_INDEX]:
			_passed = _passed and initial[stream] == uploaded[stream]
		# A caller changing its copy must not change the registered rest surface.
		var original: Vector3 = initial[Mesh.ARRAY_VERTEX][0]
		initial[Mesh.ARRAY_VERTEX][0] = Vector3.ZERO
		_passed = _passed and cage.get_rest_surface()[Mesh.ARRAY_VERTEX][0] == original
	var skin: Node = player.body.get_node_or_null("GelSkin")
	if skin != null:
		var old_skin := previous.get_parent().get_node("GelSkin")
		_passed = _passed and skin._stream != old_skin._stream and skin.material_override != old_skin.material_override
		_passed = _passed and skin.mesh == old_skin.mesh
		_passed = _passed and skin._binding.adjacency == old_skin._binding.adjacency
	var trace := PackedByteArray()
	var prior := PackedVector3Array()
	var count: int = cage.point_count()
	var image := Image.create(count, 1, false, Image.FORMAT_RGBF)
	for step in STEPS:
		match step:
			36: Input.action_press("move_forward")
			65: Input.action_release("move_forward")
			72: Input.action_press("crawl")
			91: Input.action_release("crawl")
		await physics_frame
		var points: PackedVector3Array = cage.body_surface_points()
		var positions := points.to_byte_array()
		trace.append_array(positions)
		if step > 0:
			_passed = _passed and cage.body_surface_points(true) == prior
		prior = points
		var box: AABB = cage.write_skin_positions(image)
		var expected := AABB(points[0], Vector3.ZERO)
		var total := Vector3.ZERO
		var lowest := Vector3.INF
		for i in count:
			var p := cage.get_point_transform(i)
			total += p
			if p.y < lowest.y:
				lowest = p
			expected = expected.expand(p)
			_passed = _passed and points[i] == p
		_passed = _passed and cage.body_center() == total / count and cage._lowest_point == lowest
		_passed = _passed and box == expected and image.get_data() == positions
		var axis := Vector3(1, -2, 3).normalized()
		var center: Vector3 = cage.body_center()
		var extent := 0.0
		for p in points:
			extent = maxf(extent, (p - center).dot(axis))
		_passed = _passed and cage.body_extent(axis) == extent
	return trace


func _profile(cage: SoftBody3D) -> void:
	const REPEATS := 300
	var count: int = cage.point_count()
	var image := Image.create(count, 1, false, Image.FORMAT_RGBF)
	for reuse in [false, true, true, false]:
		var begin := Time.get_ticks_usec()
		for i in REPEATS:
			cage._cache_surface_weights(reuse)
		print("REST reuse=", reuse, " setup_us=", (Time.get_ticks_usec() - begin) / float(REPEATS))
	for fast in [false, true, true, false]:
		cage._batch_surface = fast
		var start := Time.get_ticks_usec()
		for i in REPEATS:
			cage._sample_frame = -1
			cage.body_center()
			cage.body_extent(Vector3.DOWN)
			cage.body_extent(Vector3.RIGHT)
		var sampled := Time.get_ticks_usec()
		for i in REPEATS:
			if fast:
				cage.write_skin_positions(image)
			else:
				var bounds := AABB(cage.get_point_transform(0), Vector3.ZERO)
				for j in count:
					var p := cage.get_point_transform(j)
					bounds = bounds.expand(p)
					image.set_pixel(j, 0, Color(p.x, p.y, p.z))
		print("SURFACE batch=", fast, " physics_us=", (sampled - start) / float(REPEATS),
				" render_us=", (Time.get_ticks_usec() - sampled) / float(REPEATS))
	cage._batch_surface = true
