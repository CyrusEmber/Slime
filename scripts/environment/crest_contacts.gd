extends Node
## Game bindings only. Crest owns wave propagation and contact history.
var sea: Node
var target: SoftBody3D
var radius := 0.0
var level := 0.0
var wet := false
var lift := 0.0
var hulls := {}
var boiling: Array[Dictionary] = []


func track_player(slime: SoftBody3D, height: float) -> void:
	if is_instance_valid(target):
		_release_player()
	target = slime
	level = height
	wet = false
	lift = 0.0
	target.water_sampler = sea
	target.tree_exiting.connect(_release_player)


func _release_player() -> void:
	wet = false
	boiling.clear()
	target.tree_exiting.disconnect(_release_player)
	if is_instance_valid(sea):
		sea.crest_preview.forget_body(target)
	target.water_sampler = null
	target = null


func submit_body(body: RigidBody3D, pose: Transform3D, size: Vector3) -> void:
	var preview = sea.crest_preview
	# Boats_Probes has an identity interaction parent. Convert its two sockets
	# from Unity forward (+Z) into the collider frame used by the probes.
	var align: bool = bool(preview.tuning.lift.model)
	var inputs: Array = preview.align_inputs if align else preview.hull_inputs
	var width: float = preview.align._ObjectWidth if align else 5.0
	var length: float = preview.align._ObjectLength if align else 12.0
	for i in inputs.size():
		var input: Dictionary = inputs[i]
		var p: Dictionary = input.transform.position
		var arm := pose.basis * (Vector3(p.x / width, p.y, -p.z / length) * size)
		var position := pose.origin + arm
		var radius: float = input.settings._Radius * size.x / width
		var probe: int = 1000 + i
		var key := Vector2i(body.get_instance_id() & 0x7fffffff, probe)
		preview.sample_fields(body, Vector2(position.x, position.z), radius, probe)
		var sphere: Dictionary = input.settings.duplicate()
		sphere.merge({"query_id": key, "position": position, "radius": radius,
				"velocity": body.linear_velocity + body.angular_velocity.cross(position - body.global_position)})
		hulls[key] = sphere
