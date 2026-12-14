@tool
class_name CrestWaterPreset
extends Resource
## Use the same local slots as Tab > Sea > Presets. No plugin registration required.
const Store := preload("res://scripts/environment/crest_presets.gd")
@export_enum("Island", "Wakes", "Main", "Boat", "Boats", "Storm", "Ripples", "Stylized", "Waterfall")
var renderer := "Island"
@export_range(1, 5) var slot := 1
@export_tool_button("Read local slot") var read_action := read_slot
@export_tool_button("Write local slot") var write_action := write_slot
@export_storage var record: Dictionary = {}


func read_slot() -> bool:
	var incoming := Store.read_slot(renderer, slot - 1)
	if not incoming.get("tuning") is Dictionary or not incoming.get("inputs") is Array:
		push_warning("Empty or incompatible Crest slot. Save a preset from Sea first.")
		return false
	record = incoming
	notify_property_list_changed()
	emit_changed()
	return true


func write_slot() -> bool:
	if record.get("sample") != renderer:
		push_warning("Read a slot for this renderer before writing.")
		return false
	var result := Store.write_slot(renderer, slot - 1, record)
	if result != OK:
		push_error(error_string(result))
	return result == OK


func _get_property_list() -> Array[Dictionary]:
	var props: Array[Dictionary] = []
	if record.is_empty():
		return props
	_properties(props, "tuning", record.tuning)
	_properties(props, "inputs", record.inputs)
	return props


func _properties(props: Array[Dictionary], path: String, value: Variant) -> void:
	if value is Dictionary:
		for key in value:
			_properties(props, path + "/" + str(key), value[key])
	elif value is Array:
		for i in value.size():
			_properties(props, path + "/" + str(i), value[i])
	elif typeof(value) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_COLOR, TYPE_TRANSFORM3D, TYPE_VECTOR4]:
		var info := {"name": path, "type": typeof(value), "usage": PROPERTY_USAGE_EDITOR}
		if path.contains("/_PowerLogarithmicScales/"):
			info.hint = PROPERTY_HINT_RANGE
			info.hint_string = "-8,5,0.01"
		if path.contains("/_PowerDisabled/"):
			info.type = TYPE_BOOL
		props.append(info)


func _get(property: StringName) -> Variant:
	var path := String(property).split("/")
	if path.size() < 2 or not record.has(path[0]):
		return null
	var node: Variant = record
	for key in path:
		if node is Array and key.is_valid_int() and int(key) >= 0 and int(key) < node.size():
			node = node[int(key)]
		elif node is Dictionary and node.has(key):
			node = node[key]
		else:
			return null
	return bool(node) if String(property).contains("/_PowerDisabled/") else node


func _set(property: StringName, value: Variant) -> bool:
	var previous: Variant = _get(property)
	if previous == null or typeof(previous) != typeof(value):
		return false
	if value is float and not is_finite(value):
		return false
	if value is Transform3D and (not value.is_finite() or is_zero_approx(value.basis.determinant())):
		return false
	if value is Vector4 and not value.is_finite():
		return false
	var path := String(property).split("/")
	var node: Variant = record
	for i in path.size() - 1:
		node = node[int(path[i])] if node is Array else node[path[i]]
	if node is Array:
		node[int(path[-1])] = int(value) if String(property).contains("/_PowerDisabled/") else value
	else:
		node[path[-1]] = value
	emit_changed()
	return true
