@tool
extends Resource

const VariantDef := preload("res://scripts/world/species_variant_def.gd")

@export_group("物种信息")
@export var id: StringName
## Reuse an existing body and its action vocabulary while retaining this definition's ID.
@export var body_id: StringName
@export_enum("animal", "tree", "monster", "form") var kind := "animal"
@export var name_key: String
@export var layer: StringName
@export_group("年龄与变体")
@export var variants: Array[VariantDef] = []


## Godot resolves Auto against the OS before exposing the active tool locale.
static func chinese_editor(locale: String = TranslationServer.get_tool_locale()) -> bool:
	return locale.get_slice("_", 0).get_slice("-", 0) == "zh"


func _validate_property(property: Dictionary) -> void:
	if not Engine.is_editor_hint() or not (property.usage & PROPERTY_USAGE_GROUP):
		return
	if not chinese_editor():
		var groups := {
			"物种信息": "Species", "年龄与变体": "Age and Variants",
			"模型与体型": "Model and Size", "行走动画": "Locomotion",
			"高级设置 · 四足关节": "Advanced · Leg Joints", "吃草动画": "Grazing",
			"受惊动画": "Startle", "警戒与栖息": "Alert and Habitat",
			"动作参数": "Animation", "行为": "Behaviour",
		}
		property.name = groups.get(property.name, property.name)


func body_key() -> StringName:
	return body_id if not body_id.is_empty() else id


func variant_ids() -> Array[String]:
	var ids: Array[String] = []
	for entry in variants:
		ids.append(String(entry.id))
	return ids
