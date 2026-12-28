@tool
extends "res://scripts/world/species_def.gd"

## Preserve each generator's exact field set, including absent dimensions.
@export_storage var traits: Dictionary


func _get_property_list() -> Array[Dictionary]:
	var fields: Array[Dictionary] = []
	for key: String in traits:
		fields.append({"name": "traits/" + key, "type": typeof(traits[key]),
				"usage": PROPERTY_USAGE_EDITOR})
	return fields


func _get(property: StringName) -> Variant:
	if property.begins_with("traits/"):
		return traits.get(property.trim_prefix("traits/"))
	return null


func _set(property: StringName, value: Variant) -> bool:
	if not property.begins_with("traits/"):
		return false
	traits = traits.duplicate()
	traits[property.trim_prefix("traits/")] = value
	emit_changed()
	return true


func row() -> Dictionary:
	var result := traits.duplicate(true)
	if not layer.is_empty():
		result.layer = String(layer)
	if not variants.is_empty():
		result.variants = Array(variant_ids())
	return result
