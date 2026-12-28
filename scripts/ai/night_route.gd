extends RefCounted

## Points and bed pose are in the actor's parent frame. Walk the same lane
## backwards on waking, even when interrupted halfway through the journey.
var lane := Curve3D.new()
var bed: Transform3D
var along := 0.0
var asleep := false


func _init(frame: Transform3D, points: Array, mattress: Transform3D) -> void:
	# Only positions are sampled. Grid steps can have collinear tangents.
	lane.up_vector_enabled = false
	for point: Vector3 in points:
		lane.add_point(frame * point)
	bed = frame * mattress


## The frame is centred on the whole bed, including its headboard.
## Support the feet on the blanket and lift the head toward the pillow.
static func sleeping_pose(frame: Transform3D) -> Transform3D:
	return frame * Transform3D(Basis(Vector3.RIGHT, -PI / 2 + 0.14), Vector3(0, 0.215, 0.8))


func advance(actor: Node3D, delta: float, retiring: bool, pace: float) -> void:
	var end := lane.get_baked_length()
	var step := pace * delta
	var before := actor.position
	if along == 0.0 and not before.is_equal_approx(lane.get_point_position(0)):
		actor.position = before.move_toward(lane.get_point_position(0), step)
	else:
		along = move_toward(along, end if retiring else 0.0, step)
		actor.position = lane.sample_baked(along)
	var offset := actor.position - before
	if offset.length_squared() > 0.000001:
		actor.rotation.y = rotate_toward(actor.rotation.y, atan2(offset.x, offset.z), 5.5 * delta)
	asleep = retiring and along == end
