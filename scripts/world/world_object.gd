@tool
extends RefCounted

## A view binding expires with its node. A logical actor can outlive many views.
## Batched placements use describe() directly and never allocate a binding per slot.
signal retiring

const Capabilities := preload("res://scripts/world/capabilities.gd")
const META := &"_world_object"
const NO_ACTIONS := {}

var _owner: Node
var _node: Node
var _definition: StringName
var _key: Variant
var _variant: Variant
var _actions: Dictionary = NO_ACTIONS
var entity := 0
var _store: SlimeECS
var _attachment := 0


## The gameplay owner keeps this object. Only the disposable binding goes on a node.
static func logical_actor(store: SlimeECS, parts: Array):
	if parts.is_empty() or StringName(parts[0]).is_empty():
		return null
	var logic := new()
	logic._store = store
	logic._definition = StringName(parts[0])
	logic._key = parts.duplicate(true)
	logic.entity = store.spawn({&"agent": null})
	return logic if logic.entity else null


func _attach_view(store: SlimeECS, actor: Node3D, scheduler: Node) -> bool:
	if store != _store or not valid() or _attachment or not actor.is_inside_tree() \
			or scheduler.get_parent() != actor or not scheduler.is_inside_tree():
		return false
	if not bind(actor, actor, _definition, _key):
		return false
	var view = lookup(actor)
	if not store.change(entity, {&"view": actor.get_instance_id(), &"scheduled": scheduler.get_instance_id()}, []):
		view.release(actor)
		return false
	view.entity = entity
	view._store = store
	_attachment = view.get_instance_id()
	view.retiring.connect(_detach_view.bind(_attachment), CONNECT_ONE_SHOT)
	actor.tree_exiting.connect(view._expire, CONNECT_ONE_SHOT)
	return true


func _detach_view(token: int) -> void:
	if token != _attachment:
		return
	_attachment = 0
	if _store.alive(entity) and not _store.change(entity, {}, [&"scheduled", &"view"]):
		push_error("Failed to detach actor view")


static func describe(record: Dictionary, member := -1) -> Dictionary:
	var id := StringName(record.get("definition_id", record.get("species", record.get("asset", ""))))
	var pose: Transform3D = record.get("transform", Transform3D.IDENTITY)
	var key: Variant = record.get("key", record.get("id", record.get("candidate")))
	if key == null or ((key is String or key is StringName) and (key == "" or key == id)):
		key = [id, pose.origin, record.get("seed", 0)]
	if member >= 0:
		key = [key, member]
	return {"definition": id, "key": key, "transform": pose, "variant": record.get("variant")}


static func bind(host: Node, node: Node, definition: StringName, key: Variant,
		actions := {}, variant: Variant = null, providers: Array = [], requirements: Array = []) -> bool:
	if not is_instance_valid(host) or not is_instance_valid(node) or node.has_meta(META):
		return false
	if definition.is_empty() or key == null or node.is_queued_for_deletion() or host.is_queued_for_deletion():
		return false
	if not providers.is_empty() or not requirements.is_empty():
		if not Capabilities.conflict(definition, providers, requirements).is_empty():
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


## On failure the caller still owns the candidate, including any preexisting parent.
static func mount(host: Node, node: Node, record: Dictionary, member := -1, actions := {}) -> bool:
	if not is_instance_valid(node) or node.get_parent():
		return false
	var info := describe(record, member)
	var providers: Array = record.get("providers", [])
	var required := Capabilities.requirements(record)
	if not bind(host, node, info.definition, info.key, actions, info.variant, providers, required):
		var issue := Capabilities.conflict(info.definition, providers, required)
		push_error(issue if not issue.is_empty() else "Invalid world placement: %s" % [info])
		return false
	host.add_child(node)
	if is_instance_valid(node) and node.get_parent() == host:
		return true
	var binding = lookup(node)
	if binding:
		binding.release(host)
	return false


static func lookup(node: Node):
	if is_instance_valid(node):
		if node.has_meta(META):
			return node.get_meta(META)
		if node.has_method(&"world_binding"):
			return node.world_binding()
	return null


## Resolve and validate the current unclaimed view together. There is no
## gameplay callback between the metadata read and the ownership check.
static func unclaimed(node: Node, host: Node):
	if not is_instance_valid(node) or not is_instance_valid(host) or node.is_queued_for_deletion() or host.is_queued_for_deletion():
		return null
	var view = lookup(node)
	if not view or view.entity or view._store or view._owner != host or view._node != node:
		return null
	return view


func node_id() -> int:
	return _node.get_instance_id() if is_instance_valid(_node) else 0


func valid(host: Node = null) -> bool:
	if _store:
		if not _store.alive(entity):
			return false
		if _node == null:
			return host == null
	return is_instance_valid(host) and host == _owner and not host.is_queued_for_deletion() \
			and is_instance_valid(_node) and not _node.is_queued_for_deletion() and lookup(_node) == self


func query(host: Node = null) -> Dictionary:
	if not valid(host):
		return {}
	var result := {"definition": _definition, "key": _key, "variant": _variant, "actions": _actions.keys()}
	if entity:
		result.entity = entity
	if _node is Node3D:
		result.transform = _node.global_transform if _node.is_inside_tree() else _node.transform
	return result.duplicate(true)


func invoke(host: Node, action: StringName, args: Array) -> bool:
	if not valid(host):
		return false
	var callback: Callable = _actions.get(action, Callable())
	return callback.is_valid() and callback.callv(args) == true


func release(host: Node = null) -> bool:
	if not valid(host):
		return false
	if _store and _node == null:
		if _attachment:
			var view = instance_from_id(_attachment)
			if view:
				view._expire()
		return _store.destroy(entity)
	_expire()
	return true


func _expire() -> void:
	if is_instance_valid(_node) and lookup(_node) == self:
		_node.remove_meta(META)
		if _node.tree_exiting.is_connected(_expire):
			_node.tree_exiting.disconnect(_expire)
	if entity:
		retiring.emit()
	entity = 0
	_actions = NO_ACTIONS
	_node = null
	_owner = null
