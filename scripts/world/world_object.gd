@tool
extends RefCounted

## A binding belongs to one owner. The node's lifetime invalidates old handles.
## Batched placements use describe() directly and never allocate a binding per slot.
const META := &"_world_object"
const NO_ACTIONS := {}

var _owner: Node
var _node: Node
var _definition: StringName
var _key: Variant
var _variant: Variant
var _actions: Dictionary = NO_ACTIONS


static func describe(record: Dictionary, member := -1) -> Dictionary:
	var id := StringName(record.get("definition_id", record.get("species", record.get("asset", ""))))
	var pose: Transform3D = record.get("transform", Transform3D.IDENTITY)
	var key: Variant = record.get("key", record.get("id", record.get("candidate")))
	if key == null or ((key is String or key is StringName) and (key == "" or key == id)):
		key = [id, pose.origin, record.get("seed", 0)]
	if member >= 0:
		key = [key, member]
	return {"definition": id, "key": key, "transform": pose, "variant": record.get("variant")}


## Only the providers selected for this mode may claim a channel.
static func capability_error(definition: StringName, providers: Array, needs_feet := false) -> String:
	var claimed := {}
	for provider: Dictionary in providers:
		for channel in provider:
			if claimed.has(channel):
				return "%s: %s claimed by %s and %s" % [
					definition, channel, claimed[channel], provider[channel]]
			claimed[channel] = provider[channel]
	if needs_feet:
		for channel in [&"skeleton", &"ground", &"foot_solver"]:
			if not claimed.get(channel):
				return "%s: foot IK requires %s" % [definition, channel]
	return ""


static func bind(host: Node, node: Node, definition: StringName, key: Variant,
		actions := {}, variant: Variant = null, providers: Array = [], needs_feet := false) -> bool:
	if not is_instance_valid(host) or not is_instance_valid(node) or node.has_meta(META):
		return false
	if definition.is_empty() or key == null or node.is_queued_for_deletion() or host.is_queued_for_deletion():
		return false
	if needs_feet or not providers.is_empty():
		if not capability_error(definition, providers, needs_feet).is_empty():
			return false
	for action in actions:
		if not actions[action] is Callable or not actions[action].is_valid():
			return false
	var binding := new()
	binding._owner = host
	binding._node = node
	binding._definition = definition
	binding._variant = variant
	binding._key = key.duplicate(true) if key is Array or key is Dictionary else key
	if not actions.is_empty():
		binding._actions = actions.duplicate()
	node.set_meta(META, binding)
	return true


static func mount(host: Node, node: Node, record: Dictionary, member := -1, actions := {}) -> void:
	var info := describe(record, member)
	var providers: Array = record.get("providers", [])
	var needs_feet: bool = record.get("requires_foot_ik", false)
	if node.get_parent() or not bind(host, node, info.definition, info.key, actions, info.variant, providers, needs_feet):
		var issue := capability_error(info.definition, providers, needs_feet)
		if not issue.is_empty():
			push_error(issue)
			return
		push_error("Invalid world placement: %s" % [info])
		return
	host.add_child(node)
	if node.get_parent() != host:
		lookup(node).release(host)


static func lookup(node: Node):
	if is_instance_valid(node) and node.has_meta(META):
		return node.get_meta(META)
	return null


func valid(host: Node) -> bool:
	return is_instance_valid(host) and host == _owner and not host.is_queued_for_deletion() \
			and is_instance_valid(_node) and not _node.is_queued_for_deletion() and lookup(_node) == self


func query(host: Node) -> Dictionary:
	if not valid(host):
		return {}
	var result := {"definition": _definition, "key": _key, "variant": _variant, "actions": _actions.keys()}
	if _node is Node3D:
		result.transform = _node.global_transform if _node.is_inside_tree() else _node.transform
	return result.duplicate(true)


func invoke(host: Node, action: StringName, args: Array) -> bool:
	if not valid(host):
		return false
	var callback: Callable = _actions.get(action, Callable())
	return callback.is_valid() and callback.callv(args) == true


func release(host: Node) -> bool:
	if not valid(host):
		return false
	_node.remove_meta(META)
	_actions = NO_ACTIONS
	_node = null
	_owner = null
	return true
