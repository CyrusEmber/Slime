extends RefCounted

## Shared building data in the generator's coordinates. Membership is sampled
## independently by each camera and probe. Only the main color list may use a PVS.
signal topology_changed

const GROUP := &"light_rooms"
const PVS_GRID := &"_room_pvs_grid"
const CELL := 16.0
var cull_exterior := true
var _cells: Array[Vector2i] = []
# Precomputed closed-room candidate volume, including doorway trim and
# straddling batches. An invalid or overlapping cell always sees the exterior.
var _interior_set: AABB
var _apertures: Array[AABB] = []
var _compiled_pose := Transform3D.IDENTITY
var _compiled := false
var build_usec := 0
var bounds: AABB
var passages: Array[AABB] = []
var closed := PackedByteArray()
var revision := 0
var _host: Node3D
var _pose: Transform3D
var _inverse: Transform3D


func attach(host: Node3D, pose: Transform3D, volume: AABB) -> void:
	_host = host
	_pose = pose
	_inverse = pose.affine_inverse()
	bounds = volume
	closed.resize(passages.size())
	host.tree_exiting.connect(_invalidate)
	host.tree_entered.connect(_compile)
	if host.is_inside_tree():
		_compile()
	var extent := pose * bounds
	if not host.has_meta(GROUP):
		host.add_to_group(GROUP)
		host.set_meta(GROUP, [self])
		host.set_meta(&"light_room_bounds", extent)
	else:
		var rooms: Array = host.get_meta(GROUP)
		rooms.append(self)
		var previous: AABB = host.get_meta(&"light_room_bounds")
		host.set_meta(&"light_room_bounds", previous.merge(extent))


static func _key(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / CELL), floori(point.z / CELL))


static func candidates(view: Viewport, point: Vector3) -> RefCounted:
	var grid: Dictionary = view.get_meta(PVS_GRID, {})
	var bucket: Array = grid.get(_key(point), [])
	for room in bucket:
		if room._interior_set.has_point(point):
			# Confirm exact membership, overlap and visibility against the live
			# transforms. An absent or newly moved site cannot exclude geometry.
			var found: RefCounted = at(view, point)
			return found if found and found.cull_exterior else null
	return null


func _invalidate() -> void:
	var grid: Dictionary = _host.get_viewport().get_meta(PVS_GRID, {})
	for cell in _cells:
		grid[cell].erase(self)
		if grid[cell].is_empty():
			grid.erase(cell)
	_cells.clear()
	_compiled = false
	topology_changed.emit()


func _compile() -> void:
	var start := Time.get_ticks_usec()
	_compiled_pose = _host.global_transform
	var transform := _compiled_pose * _pose
	_interior_set = (transform * bounds).grow(1.0)
	_apertures.clear()
	for passage in passages:
		var entry := transform * passage
		_apertures.append(entry)
		_interior_set = _interior_set.merge(entry.grow(0.5))
	if cull_exterior:
		var view := _host.get_viewport()
		var grid: Dictionary = view.get_meta(PVS_GRID, {})
		var first := _key(_interior_set.position)
		var last := _key(_interior_set.end)
		for x in range(first.x, last.x + 1):
			for z in range(first.y, last.y + 1):
				var cell := Vector2i(x, z)
				_cells.append(cell)
				grid.get_or_add(cell, []).append(self)
		view.set_meta(PVS_GRID, grid)
	_compiled = true
	build_usec = Time.get_ticks_usec() - start


## The other precomputed set contains the exterior and has no clipping bound.
func closed_set(camera: Camera3D) -> AABB:
	if not _compiled or not is_instance_valid(_host) or _compiled_pose != _host.global_transform \
			or camera.get_viewport() != _host.get_viewport() or camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
		return AABB()
	var local := (_compiled_pose * _pose).affine_inverse() * camera.get_camera_transform().origin
	if not bounds.grow(-camera.near).has_point(local) or sees_opening(camera):
		return AABB()
	return _interior_set


## Only opaque shutters and doors seal an aperture. Glass and grilles stay open.
func set_open(index: int, opened: bool) -> void:
	if closed[index] != int(not opened):
		closed[index] = int(not opened)
		revision += 1
		topology_changed.emit()


static func at(view: Viewport, point: Vector3) -> RefCounted:
	var found: RefCounted
	for host: Node3D in view.get_tree().get_nodes_in_group(GROUP):
		if host.get_viewport() != view or not host.is_visible_in_tree():
			continue
		var local := host.to_local(point)
		var extent: AABB = host.get_meta(&"light_room_bounds")
		if not extent.has_point(local):
			continue
		for room in host.get_meta(GROUP):
			if room.bounds.has_point(room._inverse * local):
				# An overlap may be a shared doorway or a second storey.
				if found:
					return null
				found = room
	return found


func world_bounds() -> AABB:
	return (_host.global_transform * _pose) * bounds


func sees_opening(camera: Camera3D) -> bool:
	if camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
		return true
	if passages.is_empty():
		return false
	var planes := camera.get_frustum()
	var prepared := _compiled and _compiled_pose == _host.global_transform and _apertures.size() == passages.size()
	var transform := _host.global_transform * _pose
	for i in passages.size():
		if closed[i]:
			continue
		# Use a conservative world box even on rotated lots. Ignore the near
		# plane so a window between the eye and near clip never seals a view.
		var box := (_apertures[i] if prepared else transform * passages[i]).grow(camera.near)
		var visible := true
		for side in range(1, planes.size()):
			var plane := planes[side]
			if plane.is_point_over(box.get_support(-plane.normal)):
				visible = false
				break
		if visible:
			return true
	return false
