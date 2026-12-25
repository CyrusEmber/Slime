extends RefCounted

var error := ""


static func build(preset: String) -> Node:
	var builder := new()
	var root := builder.assemble(preset)
	if root == null:
		push_error(builder.error)
	return root


## Keep the graph detached until all rows are valid. Nested builds own their resources.
func assemble(preset: String, sources := {}, ancestors: Array = []) -> Node:
	error = ""
	if preset in ancestors:
		error = "Preset cycle: " + " -> ".join(ancestors + [preset])
		return null
	var rows: Variant = sources.get(preset)
	if not sources.has(preset):
		var path := "res://data/presets/%s.json" % preset
		var json := JSON.new()
		if not preset.is_valid_filename() or not FileAccess.file_exists(path):
			error = "Missing preset: " + preset
			return null
		if json.parse(FileAccess.get_file_as_string(path)) != OK:
			error = "%s:%d %s" % [path, json.get_error_line(), json.get_error_message()]
			return null
		rows = json.data
	if not rows is Array:
		error = preset + " must contain an array"
		return null

	var resources := {}
	var root: Node
	for index in rows.size():
		var row: Variant = rows[index]
		var location := "%s[%d]" % [preset, index]
		if not row is Dictionary or not row.get("properties", {}) is Dictionary:
			error = location + " invalid row or properties"
			break
		var resource: bool = row.has("resource")
		var id: Variant = row.get("resource" if resource else "name")
		if not id is String or id.is_empty() or id.validate_node_name() != id:
			error = location + " invalid or missing name"
			break
		var target: Object
		if row.has("preset") and not resource and row.preset is String and not row.has("type"):
			target = assemble(row.preset, sources, ancestors + [preset])
			if target == null:
				error = location + " " + error
				break
		else:
			var kind: Variant = row.get("type")
			var base := "Resource" if resource else "Node"
			if row.has("preset") or not kind is String or not ClassDB.can_instantiate(kind) \
					or not ClassDB.is_parent_class(kind, base):
				error = location + " invalid " + base + " type"
				break
			target = ClassDB.instantiate(kind)
		if resource:
			if resources.has(id):
				error = location + " duplicate resource " + id
				break
		else:
			var node := target as Node
			node.name = id
			if root == null and not row.has("parent"):
				root = node
			else:
				var parent: Node
				if root != null and row.get("parent") is String:
					parent = root.get_node_or_null(NodePath(row.parent))
				if parent == null or parent.has_node(NodePath(id)):
					node.free()
					error = location + " missing parent or duplicate child " + id
					break
				parent.add_child(node)
				node.owner = root
		var issue := _configure(target, row.get("properties", {}), resources)
		if not issue.is_empty():
			error = location + " " + id + "." + issue
			break
		if preset in ["crawl_playground", "test_room"] and target is PhysicsBody3D \
				and target.collision_layer == PhysicsLayers.WORLD:
			target.collision_layer = PhysicsLayers.SOLID_WORLD
		if resource:
			resources[id] = target
	if not error.is_empty() and root != null:
		root.free()
		return null
	if root == null and error.is_empty():
		error = preset + " has no root node"
	return root


func _configure(target: Object, properties: Dictionary, resources: Dictionary) -> String:
	# Script exports and dynamic shader/mesh properties depend on their owner.
	var keys := properties.keys()
	for first in ["mesh", "shader", "script"]:
		if properties.has(first):
			keys.erase(first)
			keys.push_front(first)
	for key: String in keys:
		var value: Variant = properties[key]
		if value is Dictionary:
			if value.size() != 1 or not value.values()[0] is String:
				return key + " invalid property descriptor"
			if value.has("asset") and ResourceLoader.exists(value.asset):
				value = load(value.asset)
			elif value.has("ref") and resources.has(value.ref):
				value = resources[value.ref]
			elif value.has("variant"):
				value = str_to_var(value.variant)
			else:
				return key + " unresolved " + str(value)
		var issue := _assign(target, key, value)
		if not issue.is_empty():
			return key + " " + issue
	return ""


func _assign(target: Object, key: String, value: Variant) -> String:
	if value == null:
		return "invalid value"
	if key == "script" and (not value is Script or not target.is_class(value.get_instance_base_type())):
		return "incompatible script"
	target.set(key, value)
	return ""
