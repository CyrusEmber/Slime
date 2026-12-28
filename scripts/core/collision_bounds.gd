extends Node

## Creation-time diagnostics only. Leave runtime collision and solver settings intact.
signal risk_found(message: String)

const LARGE := 8.0
const COMPLEX_FACES := 128
const GRID := 8

var _large_meshes := {}


func _ready() -> void:
	if OS.is_debug_build():
		get_tree().node_added.connect(_on_added)


func _on_added(node: Node) -> void:
	if node is CollisionShape3D:
		# Generators can set the resource and the parent's scale after add_child.
		_inspect.call_deferred(node.get_instance_id())


func _inspect(id: int) -> void:
	# Short-lived fixtures can already have been freed before this callback.
	var node := instance_from_id(id) as CollisionShape3D
	if not node or not node.is_inside_tree() or not node.shape:
		return
	var shape := node.shape
	var pose := node.global_transform
	if not shape is ConcavePolygonShape3D:
		# Use analytic dimensions without allocating debug meshes for pickups.
		var span := Vector3.ZERO
		if shape is BoxShape3D:
			span = shape.size
		elif shape is CapsuleShape3D or shape is CylinderShape3D:
			span = Vector3(shape.radius * 2, shape.height, shape.radius * 2)
		elif shape is SphereShape3D:
			span = Vector3.ONE * shape.radius * 2
		elif shape is HeightMapShape3D:
			span = Vector3(shape.map_width - 1, shape.get_max_height() - shape.get_min_height(), shape.map_depth - 1)
		elif not shape is WorldBoundaryShape3D:
			span = shape.get_debug_mesh().get_aabb().size
		_log_size(node, (pose * AABB(Vector3.ZERO, span)).size)
		return
	var faces: PackedVector3Array = pose * shape.get_faces()
	if faces.is_empty():
		return
	var box := AABB(faces[0], Vector3.ZERO)
	for point in faces:
		box = box.expand(point)
	if box.get_longest_axis_size() < LARGE:
		return
	_log_size(node, box.size)
	if sparse(faces, box):
		_report("Sparse collision mesh %s, world size %s" % [node.get_path(), box.size])
	if faces.size() < 3 * COMPLEX_FACES or node.disabled or _large_meshes.has(node):
		return
	# Planar meshes have zero thickness. Compare their soft point contact envelopes.
	box = box.grow(ProjectSettings.get_setting("physics/jolt_physics_3d/simulation/soft_body_point_radius"))
	var world := node.get_world_3d()
	var nearby := {}
	var reported := false
	for other: CollisionShape3D in _large_meshes:
		if other.disabled or other.get_world_3d() != world:
			continue
		var bounds: AABB = _large_meshes[other]
		if not bounds.intersects(box):
			continue
		var overlap := bounds.intersection(box)
		for peer: CollisionShape3D in nearby:
			if overlap.intersects(nearby[peer]):
				_report("Overlapping collision meshes %s, %s, %s at %s" % [
					node.get_path(), other.get_path(), peer.get_path(), overlap.intersection(nearby[peer])])
				reported = true
				break
		if reported:
			break
		nearby[other] = overlap
	_large_meshes[node] = box
	node.tree_exiting.connect(func(): _large_meshes.erase(node), CONNECT_ONE_SHOT)


func _log_size(node: CollisionShape3D, size: Vector3) -> void:
	if size[size.max_axis_index()] >= LARGE:
		print_verbose("Large collider ", node.get_path(), " world size ", size)


func _report(message: String) -> void:
	risk_found.emit(message)
	push_warning(message)


static func sparse(faces: PackedVector3Array, box: AABB) -> bool:
	# Conservative coverage in the largest projection. Mark whole triangle
	# bounds so holes smaller than a cell cannot cause false alarms.
	var thin := box.size.min_axis_index()
	var u := (thin + 1) % 3
	var v := (thin + 2) % 3
	var scale := Vector2(GRID / maxf(box.size[u], 0.001), GRID / maxf(box.size[v], 0.001))
	var rows := PackedInt32Array()
	rows.resize(GRID)
	var count := 0
	for i in range(0, faces.size(), 3):
		var low := faces[i].min(faces[i + 1]).min(faces[i + 2]) - box.position
		var high := faces[i].max(faces[i + 1]).max(faces[i + 2]) - box.position
		var left := clampi(int(low[u] * scale.x), 0, GRID - 1)
		var right := clampi(int(high[u] * scale.x), 0, GRID - 1)
		var mask := (2 << right) - (1 << left)
		for y in range(clampi(int(low[v] * scale.y), 0, GRID - 1), mini(int(high[v] * scale.y) + 1, GRID)):
			var added := mask & ~rows[y]
			rows[y] |= mask
			while added:
				added &= added - 1
				count += 1
			if count > GRID * GRID / 2:
				return false
	return true
