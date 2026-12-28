@tool
extends Resource
## Convert exported fields to an isolated snapshot for existing generators.
## Double underscores delimit nested keys. Groups only affect the Inspector.


func to_row() -> Dictionary:
	var result := {}
	for field in get_property_list():
		if not (field.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and field.usage & PROPERTY_USAGE_EDITOR):
			continue
		var key := String(field.name)
		var value: Variant = get(key)
		if _omit(key, value):
			continue
		var path := key.split("__")
		var target := result
		for i in path.size() - 1:
			if not target.has(path[i]):
				target[path[i]] = {}
			target = target[path[i]]
		target[path[-1]] = _snapshot(value)
	return result


func _omit(_key: String, _value: Variant) -> bool:
	return false


static func _snapshot(value: Variant) -> Variant:
	if value is Resource:
		return value.to_row()
	if value is Array:
		var rows := []
		for item in value:
			rows.append(_snapshot(item))
		return rows
	if value is Dictionary:
		return value.duplicate(true)
	if value is Color:
		return "#" + value.to_html(false)
	if value is Vector2:
		return [value.x, value.y]
	if value is Vector3:
		return [value.x, value.y, value.z]
	if value is Vector4:
		return [value.x, value.y, value.z, value.w]
	return value
