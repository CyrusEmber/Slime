extends RefCounted

## Only a job with a deterministic world-space result may release its local
## presentation. Keep an extra margin around its region for a camera turn.
const Schedule := preload("res://scripts/activity/schedule.gd")
const MARGIN := 4.0
const LEAF_SIZE := 16
var members: Array = []
var points := PackedVector3Array()
var native: RefCounted
var _bounds: Array[AABB] = []
var _ends := PackedInt32Array()
var _leaves: Array[PackedInt32Array] = []


func _init() -> void:
	if ClassDB.class_exists(&"SlimeActivityQuery"):
		native = ClassDB.instantiate(&"SlimeActivityQuery")


## Positions stay local to the owner. Replace the roster on a membership
## change so a callback cannot mutate the ordered list currently in use.
func invalidate() -> void:
	members = []


func prepare(sites: Dictionary) -> Array:
	if members.is_empty():
		members = sites.values()
		points.resize(members.size())
		for i in members.size():
			points[i] = members[i].at
		_bounds.clear()
		_ends.clear()
		_leaves.clear()
		if points.size() > LEAF_SIZE:
			_split(range(points.size()))
	return members


## Preorder BVH over the immutable local roster. Skip an entire subtree
## only when neither observer nor the expanded frustum can reach it.
func _split(indices: Array) -> void:
	var box := AABB(points[indices[0]], Vector3.ZERO)
	for i in indices:
		box = box.expand(points[i])
	var node := _bounds.size()
	_bounds.append(box)
	_ends.append(node + 1)
	_leaves.append(PackedInt32Array())
	var axis := box.get_longest_axis_index()
	var mid := box.get_center()[axis]
	if indices.size() <= LEAF_SIZE or mid <= box.position[axis] or mid >= box.end[axis]:
		_leaves[node] = PackedInt32Array(indices)
		return
	var left := []
	var right := []
	for i in indices:
		if points[i][axis] < mid:
			left.append(i)
		else:
			right.append(i)
	_split(left)
	_split(right)
	_ends[node] = _bounds.size()


func waking(frame: Transform3D, center: Vector3, eye: Vector3, camera: Camera3D) -> PackedInt32Array:
	var planes: Array[Plane] = []
	if (not native or not _bounds.is_empty()) and camera and camera.is_inside_tree():
		planes = camera.get_frustum()
	if _bounds.is_empty():
		return _exact(points, frame, center, eye, camera, planes)
	var slots := PackedInt32Array()
	var node := 0
	while node < _bounds.size():
		var box := frame * _bounds[node]
		if outside(box.get_center(), center, eye, planes, box.size.length() * 0.5 + 0.001):
			node = _ends[node]
			continue
		slots.append_array(_leaves[node])
		node += 1
	if slots.is_empty():
		return slots
	var candidates := PackedVector3Array()
	for slot in slots:
		candidates.append(points[slot])
	var awake := _exact(candidates, frame, center, eye, camera, planes)
	for i in awake.size():
		awake[i] = slots[awake[i]]
	awake.sort()
	return awake


func _exact(candidates: PackedVector3Array, frame: Transform3D, center: Vector3,
		eye: Vector3, camera: Camera3D, planes: Array[Plane]) -> PackedInt32Array:
	if native:
		return native.waking_points(candidates, frame, center, eye, camera, Schedule.FAR_SQ, MARGIN)
	var result := PackedInt32Array()
	for i in candidates.size():
		if not outside(frame * candidates[i], center, eye, planes):
			result.append(i)
	return result


static func outside(point: Vector3, center: Vector3, eye: Vector3, planes: Array[Plane],
		extent := 0.0) -> bool:
	var distance := Schedule.FAR_M + extent
	if point.distance_squared_to(center) <= distance * distance \
			or point.distance_squared_to(eye) <= distance * distance:
		return false
	if not eye.is_finite():
		return true
	for plane in planes:
		if plane.distance_to(point) > extent + MARGIN:
			return true
	return false
