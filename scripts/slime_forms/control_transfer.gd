extends RefCounted

## Called at the physics boundary with the two bindings observed at selection.
## A rebound view is a different request even when the entity survives.
const Runtime := preload("res://scripts/activity/runtime.gd")
const Objects := preload("res://scripts/world/world_object.gd")
const Water := preload("res://scripts/slime_forms/water.gd")
const Stone := preload("res://scripts/slime_forms/stone.gd")
const MotionInput := preload("res://scripts/slime/motion_input.gd")


static func transfer(world: Runtime, current: Objects, target: Objects) -> bool:
	if not world or not current or not target or current.entity == target.entity:
		return false
	var source := _motor(world, current)
	var destination := _motor(world, target)
	if not source or not destination:
		return false
	var device: MotionInput = source.motion_input
	var goals: MotionInput = destination.motion_input
	if not device or not goals or not device.uses_device() or goals.uses_device():
		return false
	# Retire the old goal input. A late decision holding it must not reach the
	# released body. Its own AI can submit a fresh goal on the next step.
	device.discard_for_transfer()
	source.motion_input = MotionInput.new(MotionInput.Source.GOAL)
	destination.motion_input = device
	return true


static func _motor(world: Runtime, view: Objects) -> Node3D:
	var id := view.node_id()
	if not id or not world.entities.alive(view.entity):
		return null
	var body := instance_from_id(id) as Node3D
	if not body or not body.is_inside_tree() or Runtime.find(body) != world:
		return null
	if not view.valid(body) and not view.valid(body.get_parent()):
		return null
	if world.entities.read(view.entity, &"view") != id:
		if not world.entities.has_component(view.entity, &"SlimePhysics") \
				or world.entities.read(view.entity, &"SlimePhysics.motor") != id:
			return null
	if body is Stone:
		return body
	if body is Water and is_instance_valid(body._slime) and body._slime.get_parent() == body \
			and body._slime._initialized and not body._slime.is_queued_for_deletion():
		return body._slime
	return null
