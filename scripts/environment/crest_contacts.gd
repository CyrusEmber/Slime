extends Node
## Game bindings only. Crest owns wave propagation and contact history.
const Preview := preload("res://scripts/environment/crest_preview.gd")
const Floating := preload("res://scripts/environment/crest_floating.gd")

var sea: Node
var target: SoftBody3D
var radius := 0.0
var level := 0.0
var wet := false
var lift := 0.0
var hulls := {}
var boiling: Array[Dictionary] = []


static func bind_view(ocean: ShaderMaterial, materials: Array) -> bool:
	var waves := ocean.get_shader_parameter("crest_displacement") != null
	for material in materials:
		material.set_shader_parameter("crest_underwater_enabled",
				waves and ocean.get_shader_parameter("crest_underwater_enabled"))
	if waves:
		for key in ["crest_displacement", "water_level", "crest_center", "crest_base_scale",
				"crest_mesh_alpha", "crest_last_pair", "crest_waterline", "crest_line_center",
				"crest_line_texel", "crest_view_depth"]:
			var value = ocean.get_shader_parameter(key)
			for material in materials:
				material.set_shader_parameter(key, value)
	return waves


func track_player(slime: SoftBody3D, height: float) -> void:
	_release_player()
	if not is_instance_valid(slime):
		return
	target = slime
	level = height
	target.water_sampler = sea
	if not target.tree_exiting.is_connected(_release_player):
		target.tree_exiting.connect(_release_player)


func _release_player() -> void:
	wet = false
	lift = 0.0
	boiling.clear()
	if not is_instance_valid(target):
		target = null
		return
	if target.tree_exiting.is_connected(_release_player):
		target.tree_exiting.disconnect(_release_player)
	if is_instance_valid(sea):
		sea.crest_preview.forget_body(target)
	target.water_sampler = null
	target = null


static func hull_key(body: RigidBody3D, index: int) -> Vector2i:
	return Preview.probe_key(body, Floating.HULL_PROBE_BASE + index)


func submit_body(body: RigidBody3D, pose: Transform3D, size: Vector3, pickup := false) -> void:
	var preview = sea.crest_preview
	# Boats_Probes has an identity interaction parent. Convert its two sockets
	# from Unity forward (+Z) into the collider frame used by the probes.
	var align: bool = bool(preview.tuning.lift.model)
	var inputs: Array = preview.align_inputs if align else preview.hull_inputs
	if pickup and not align and Floating.Queries.hulls and Floating.Queries.hulls.pickup_hulls(
			body, pose, size, inputs, Floating.HULL_PROBE_BASE, preview._requests, hulls):
		return
	var width: float = preview.align._ObjectWidth if align else 5.0
	var length: float = preview.align._ObjectLength if align else 12.0
	for i in inputs.size():
		var input: Dictionary = inputs[i]
		var p: Dictionary = input.transform.position
		var arm := pose.basis * (Vector3(p.x / width, p.y, -p.z / length) * size)
		var position := pose.origin + arm
		var radius: float = input.settings._Radius * size.x / width
		var key := hull_key(body, i)
		preview.sample_fields(body, Vector2(position.x, position.z), radius, key.y)
		var sphere: Dictionary = input.settings.duplicate()
		sphere.merge({"query_id": key, "position": position, "radius": radius,
				"velocity": body.linear_velocity + body.angular_velocity.cross(position - body.global_position)})
		hulls[key] = sphere
