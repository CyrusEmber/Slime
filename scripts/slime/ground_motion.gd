extends RefCounted

## Ground movement for one group. The caller owns goals and
## the stride clock. Full bodies publish solved centers into the same index.
const Spatial := preload("res://scripts/activity/spatial_index.gd")
const Water := preload("res://scripts/slime_forms/water.gd")
const SKIN := 0.002
const MIN_SUPPORT_Y := 0.55

## Maintain a conservative search bound without a second occupancy index.
## Recompute after membership or size changes, never after an ordinary move.
class Occupants extends Spatial:
	var largest_radius := 0.0:
		get:
			if largest_radius < 0.0:
				largest_radius = 0.0
				for size in radii:
					largest_radius = maxf(largest_radius, size)
			return largest_radius

	func insert(node: Node3D, at: Vector3, size: float, entity := 0) -> int:
		if not is_finite(size) or size <= 0.0 or not at.is_finite():
			return 0
		var id := super.insert(node, at, size, entity)
		if id:
			largest_radius = -1.0
		return id

	func remove(handle: int) -> void:
		super.remove(handle)
		largest_radius = -1.0

	# Removal still needs the physical row after the logical entity retires.
	func current_slot(handle: int) -> int:
		return slot(handle) if not _entities or _entities.alive(handle) else -1

	func relocate(handle: int, at: Vector3) -> void:
		if at.is_finite() and (not _entities or _entities.alive(handle)):
			super.relocate(handle, at)

	func resize(handle: int, size: float) -> void:
		var row := current_slot(handle)
		if row >= 0 and is_finite(size) and size > 0.0 and radii[row] != size:
			radii[row] = size
			largest_radius = -1.0
			revision += 1

var radius: float
var occupants: Occupants
var _near := PackedInt64Array()
var _neighbors := PackedVector3Array()
var _clearance_squared := PackedFloat64Array()
var _space: PhysicsDirectSpaceState3D
var _ray := PhysicsRayQueryParameters3D.new()
var _sweep := PhysicsShapeQueryParameters3D.new()
var _sphere: SphereShape3D
var sweeps := 0
var over_water: Callable
var swim_height := -INF


func _init(space: PhysicsDirectSpaceState3D, profile: Dictionary, volume: float, store: SlimeECS = null) -> void:
	_space = space
	_sphere = Water.occupancy_shape(profile, volume)
	_sweep.shape = _sphere
	radius = _sphere.radius
	occupants = Occupants.new(2.0 * radius, store)
	_ray.collision_mask = PhysicsLayers.WORLD
	_sweep.collision_mask = PhysicsLayers.WORLD


## Only switch on clear support. Project a compressed belly onto its resting
## sphere, preserving horizontal position. Reject gaps and occupied landings.
func supported_center(id: int, exclude := RID()) -> Vector3:
	var row := occupants.current_slot(id)
	if row < 0:
		return Vector3.INF
	var size := occupants.radii[row]
	var at := occupants.positions[row]
	if over_water.is_valid() and over_water.call(at):
		return Vector3.INF
	_ray.from = at
	_ray.to = at - Vector3.UP * (size / MIN_SUPPORT_Y + SKIN)
	var hit := _space.intersect_ray(_ray)
	if hit.is_empty() or hit.normal.y <= MIN_SUPPORT_Y:
		return Vector3.INF
	var center := at
	center.y = hit.position.y + size / hit.normal.y
	occupants.collect(center, Vector3.ONE * (size + occupants.largest_radius), _near)
	for other in _near:
		if other == id:
			continue
		var slot := occupants.current_slot(other)
		if slot >= 0 and center.distance_to(occupants.positions[slot]) < size + occupants.radii[slot]:
			return Vector3.INF
	if _sphere.radius != size:
		_sphere.radius = size
	_sweep.transform = Transform3D(Basis.IDENTITY, center + Vector3.UP * SKIN)
	_sweep.motion = Vector3.ZERO
	if exclude.is_valid():
		_sweep.exclude = [exclude]
	var free := _space.intersect_shape(_sweep, 1).is_empty()
	_sweep.exclude = []
	return center if free else Vector3.INF


## The group submits each lightweight actor once in decision order. Reuse
## the same scratch buffers across steps. A rejection affects only its mover.
class Moves:
	var ids := PackedInt64Array()
	var steps := PackedVector3Array()
	var goals := PackedVector3Array()
	var accepted := PackedByteArray()

	func append(id: int, displacement: Vector3, goal: Vector3) -> void:
		ids.append(id)
		steps.append(displacement)
		goals.append(goal)

	func clear() -> void:
		ids.clear()
		steps.clear()
		goals.clear()
		accepted.clear()


func move_batch(moves: Moves) -> void:
	moves.accepted.resize(moves.ids.size())
	for i in moves.ids.size():
		moves.accepted[i] = int(move(moves.ids[i], moves.steps[i], moves.goals[i]))


func move(id: int, displacement: Vector3, goal := Vector3.INF) -> bool:
	var row := occupants.current_slot(id)
	if row < 0 or not displacement.is_finite():
		return false
	var at := occupants.positions[row]
	var step := displacement.slide(Vector3.UP)
	if step.is_zero_approx():
		return false
	# One query for the whole stride, including the final height check.
	var size := occupants.radii[row]
	_collect_neighbors(id, at, size, step.length())
	var steering := not _neighbors.is_empty() and goal.is_finite()
	if steering:
		step = _steer(at, step, goal)
		if step.is_zero_approx():
			return false
	var next := at + step
	# Keep outing support reach and slope. A sphere needs extra height on a slope.
	_ray.from = next + Vector3.UP * 0.35
	_ray.to = next + Vector3.DOWN * 1.25
	var floor_hit := _space.intersect_ray(_ray)
	var swimming := is_finite(swim_height) and over_water.is_valid() and bool(over_water.call(next))
	if floor_hit.is_empty():
		if not swimming:
			return false
		next.y = swim_height
	elif floor_hit.normal.y <= MIN_SUPPORT_Y:
		return false
	else:
		next.y = floor_hit.position.y + size / floor_hit.normal.y
		if swimming:
			next.y = maxf(next.y, swim_height)
	var travel := next - at
	if travel.is_zero_approx() or travel.slide(Vector3.UP).length() + SKIN < travel.length() * MIN_SUPPORT_Y:
		return false
	var start := at + Vector3.UP * SKIN
	if _sphere.radius != size:
		_sphere.radius = size
	_sweep.transform = Transform3D(Basis.IDENTITY, start)
	_sweep.motion = Vector3.ZERO
	# cast_motion skips initial overlaps.
	if not _space.intersect_shape(_sweep, 1).is_empty():
		return false
	_sweep.motion = travel
	sweeps += 1
	if _space.cast_motion(_sweep)[0] < 1.0:
		return false
	# Steering already tested this exact segment on level ground. A height
	# change or forced displacement still needs the final 3D clearance test.
	if not _neighbors.is_empty() and (not steering or travel.y != 0.0) and not _clear(at, next):
		return false
	occupants.relocate(id, next)
	return true


## A full body's solver owns displacement. Give its driver the same local
## passing choice without changing the committed center or the stride clock.
func steering_goal(id: int, goal: Vector3, distance: float) -> Vector3:
	var row := occupants.current_slot(id)
	if row < 0 or not goal.is_finite() or not is_finite(distance) or distance <= 0.0:
		return Vector3.INF
	var at := occupants.positions[row]
	var step := (goal - at).slide(Vector3.UP).limit_length(distance)
	if step.is_zero_approx():
		return Vector3.INF
	_collect_neighbors(id, at, occupants.radii[row], step.length())
	if _neighbors.is_empty():
		return goal
	# A freely solved cage can coast into a neighbor after releasing
	# input. Steer out of existing penetration without granting a ground
	# landing. A checked lightweight move still has to clear the full segment.
	var escape := Vector3.ZERO
	for i in _neighbors.size():
		var away := at - _neighbors[i]
		if away.length_squared() < _clearance_squared[i]:
			escape += away.slide(Vector3.UP).normalized()
	if not escape.is_zero_approx():
		return at + escape.normalized() * distance
	var next := _steer(at, step, goal)
	return at + next if not next.is_zero_approx() else Vector3.INF


func _collect_neighbors(id: int, at: Vector3, size: float, distance: float) -> void:
	var reach := size + occupants.largest_radius + distance
	occupants.collect(at, Vector3.ONE * reach, _near)
	_neighbors.clear()
	_clearance_squared.clear()
	for other in _near:
		if other == id:
			continue
		var slot := occupants.current_slot(other)
		if slot < 0:
			continue
		var center := occupants.positions[slot]
		var clearance := size + occupants.radii[slot]
		var bound := clearance + distance
		if (center - at).slide(Vector3.UP).length_squared() <= bound * bound:
			_neighbors.append(center)
			_clearance_squared.append(clearance * clearance)


func _steer(at: Vector3, step: Vector3, goal: Vector3) -> Vector3:
	if _clear(at, at + step):
		return step
	# A common passing side breaks head-on ties. Keep the original stride
	# budget and make forward progress even on the last step to the goal.
	var right := step.cross(Vector3.UP)
	for side in [1.0, -1.0]:
		var candidate: Vector3 = (step + right * side) * sqrt(0.5)
		if _clear(at, at + candidate):
			return candidate
	for side in [1.0, -1.0]:
		var candidate: Vector3 = step * 0.25 + right * (0.5 * side)
		if _clear(at, at + candidate):
			return candidate
	# A touching pair needs a tangent before either forward diagonal is free.
	# Don't orbit a shared target or sidestep blindly into a packed group.
	if _neighbors.size() == 1:
		var offset := (_neighbors[0] - at).slide(Vector3.UP)
		if (goal - _neighbors[0]).dot(offset) > 0.0:
			var tangent := offset.cross(Vector3.UP).normalized() * step.length()
			if tangent.dot(step) < 0.0:
				tangent = -tangent
			if _clear(at, at + tangent):
				return tangent
	return Vector3.ZERO


func _clear(at: Vector3, next: Vector3) -> bool:
	for i in _neighbors.size():
		var center := _neighbors[i]
		var closest := Geometry3D.get_closest_point_to_segment(center, at, next)
		if closest.distance_squared_to(center) < _clearance_squared[i]:
			return false
	return true
