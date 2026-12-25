extends RefCounted

## Resolve the hinge and landing once, when the palm runs out of fuel.
const DROP_SECONDS := 1.05
const SETTLE_SECONDS := 0.18
const DURATION := DROP_SECONDS + SETTLE_SECONDS

var _standing: Transform3D
var _axis: Vector3
var _angle := 0.0
var _lift: float


func _init(standing: Transform3D, spine: PackedVector3Array, radius: float,
		space: PhysicsDirectSpaceState3D) -> void:
	_standing = standing
	_lift = radius
	var top := spine[-1] - standing.origin
	var lean := Vector3(top.x, 0.0, top.z).normalized()
	if lean.is_zero_approx():
		lean = standing.basis.x.normalized()
	# Prefer the natural lean. If a boulder would prop the tree upright,
	# check the neighbouring directions for a clearer way down.
	for turn: float in [0.0, PI / 4.0, -PI / 4.0, PI / 2.0, -PI / 2.0]:
		var direction := lean.rotated(Vector3.UP, turn)
		var angle := _landing_angle(space, spine, direction)
		if angle > _angle:
			_axis = Vector3.UP.cross(direction)
			_angle = angle
		if _angle >= 1.25:
			break


func _landing_angle(space: PhysicsDirectSpaceState3D, spine: PackedVector3Array,
		direction: Vector3) -> float:
	var flat := Basis(Vector3.UP.cross(direction), PI / 2.0)
	var angle := PI * 0.60
	for point in spine:
		# Each curved section can touch down before the tip. Sample solid
		# surfaces at its projected landing point, including rocks on slopes.
		var offset := point - _standing.origin
		var at := _standing.origin + flat * offset
		at.y = _standing.origin.y
		var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 2.0, PhysicsLayers.WORLD)
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			continue
		var along := offset.dot(direction)
		var reach := Vector2(along, offset.y).length()
		var height: float = hit.position.y - at.y
		angle = minf(angle, atan2(offset.y, along) - asin(clampf(height / reach, -0.95, 0.95)))
	return maxf(angle, 0.1)


func pose(elapsed: float) -> Transform3D:
	var t := clampf(elapsed / DROP_SECONDS, 0.0, 1.0)
	var turn := _angle * (0.12 * t + 0.88 * t * t)
	var rebound := clampf((elapsed - DROP_SECONDS) / SETTLE_SECONDS, 0.0, 1.0)
	turn -= 0.045 * sin(rebound * PI) * (1.0 - rebound)
	var base := _standing.origin + Vector3.UP * _lift * t * t
	return Transform3D(Basis(_axis, turn) * _standing.basis, base)
