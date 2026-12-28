@tool
extends RefCounted

const Queries := preload("res://scripts/activity/physics_batch.gd")

## Map one baked leg (origin at the hip/shoulder) onto three skin transforms.
## Each instance has its own bones. Only the vertex weights are shared.
var pivot: Vector3
var sole: Vector3
var rest: Vector3
var anchor: Vector3
var support := 1.0
var yaw: float
var takeoff: Vector3
var takeoff_yaw: float
var rig := Skeleton3D.new()
var front: bool
var _ankle: Vector3
var _knee: Vector3
var _bend: Vector3
var _upper: float
var _lower: float
var _upper_axis: Vector3
var _lower_axis: Vector3


func _init(part: MeshInstance3D, profile: Dictionary, cache: Dictionary, is_front: bool) -> void:
	front = is_front
	pivot = part.position
	var prefix := "front_" if front else "rear_"
	var outside := signf(pivot.x) * float(profile.get(prefix + "out", 0.0))
	sole = Vector3(outside, -pivot.y, profile.get(prefix + "toe", profile.toe))
	rest = pivot + sole
	_ankle = Vector3(outside, float(profile.get(prefix + "ankle", profile.ankle)) - pivot.y, 0)
	var pole: float = profile.front_bend if front else profile.rear_bend
	_bend = Vector3.BACK * signf(pole)
	_knee = _ankle * 0.5 + Vector3.BACK * (pole * pivot.y)
	_upper = _knee.length()
	_lower = _ankle.distance_to(_knee)
	_upper_axis = _knee.normalized()
	_lower_axis = (_ankle - _knee).normalized()
	if not cache.has(part.name):
		cache[part.name] = _bind(part.mesh)
	part.mesh = cache[part.name]
	rig.name = "Rig"
	part.add_child(rig)
	var skin := Skin.new()
	for joint in ["upper", "lower", "sole"]:
		var index := rig.add_bone(joint)
		skin.add_bind(index, Transform3D.IDENTITY)
	part.skin = skin
	part.skeleton = ^"Rig"


func _bind(source: ArrayMesh) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	bones.resize(4 * vertices.size())
	weights.resize(bones.size())
	for i in vertices.size():
		var y := vertices[i].y
		var upper := smoothstep(_knee.y - pivot.y * 0.14, _knee.y + pivot.y * 0.14, y)
		var foot := 1.0 - smoothstep(_ankle.y, _ankle.y + pivot.y * 0.14, y)
		bones[i * 4 + 1] = 1
		bones[i * 4 + 2] = 2
		weights[i * 4] = upper
		weights[i * 4 + 1] = 1.0 - upper - foot
		weights[i * 4 + 2] = foot
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	result.surface_set_material(0, source.surface_get_material(0))
	return result


func solve(hip: Vector3, contact: Vector3, twist: float, release: float) -> void:
	if not Engine.is_editor_hint() and Queries.simulation:
		Queries.simulation.animal_leg(rig, hip, contact, twist, release, _ankle, sole, _knee, _bend)
		return
	var paw := Basis(Vector3.UP, twist)
	var ankle := contact + paw * (_ankle - sole)
	var axis := ankle - hip
	var length := maxf(axis.length(), 0.001)
	axis /= length
	# The two links meet on a circle perpendicular to the hip-ankle line.
	var along := (length * length + _upper * _upper - _lower * _lower) / (2.0 * length)
	var radius := sqrt(maxf(0.0, _upper * _upper - along * along))
	var knee := hip + axis * along + _bend.slide(axis).normalized() * radius
	rig.set_bone_pose(0, _link(Vector3.ZERO, _upper_axis, _upper, hip, knee))
	rig.set_bone_pose(1, _link(_knee, _lower_axis, _lower, knee, ankle))
	rig.set_bone_pose(2, Transform3D(paw, contact - paw * sole))
	# Authored gestures move the entire part around its original pivot.
	if release > 0.0:
		for i in 3:
			rig.set_bone_pose(i, rig.get_bone_pose(i).interpolate_with(Transform3D.IDENTITY, release))


func _link(start: Vector3, axis: Vector3, length: float, a: Vector3, b: Vector3) -> Transform3D:
	var posed := b - a
	var rotation := Basis(Quaternion(axis, posed.normalized()))
	var basis := rotation.scaled(Vector3.ONE * (posed.length() / length))
	return Transform3D(basis, a - basis * start)
