@tool
extends Resource

const Species := preload("res://scripts/world/species_def.gd")
const Animal := preload("res://scripts/world/animal_def.gd")

const BiomeEnvironment := preload("res://scripts/config/biome_environment.gd")

@export var id: StringName
@export var trees: Array[Species]
@export var animals: Array[Species]
@export var monsters: Array[Species]
@export var environment_settings: BiomeEnvironment

var environment: Dictionary:
	get:
		return environment_settings.to_row() if environment_settings else {}


func member(key: StringName) -> Species:
	for item in trees + animals + monsters:
		if item.id == key:
			return item
	return null


## Placement rules are keyed by the original body. Compatible definitions share
## the same habitat and clearance envelope without consuming another RNG draw.
func placement_options() -> Dictionary:
	var options := {}
	for item in trees + animals + monsters:
		if item.body_id.is_empty() or item.body_id == item.id:
			continue
		var base := member(item.body_id)
		if not base or base.kind != item.kind or base.body_key() != base.id \
				or base.get_script() != item.get_script() or base.variant_ids() != item.variant_ids():
			push_error("%s/%s: incompatible body_id %s" % [id, item.id, item.body_id])
			continue
		if item is Animal:
			if item.radius_m > base.radius_m or item.height_m > base.height_m:
				push_error("%s/%s: body_id clearance exceeded" % [id, item.id])
				continue
		else:
			var candidate: Dictionary = item.row()
			var original: Dictionary = base.row()
			var compatible := true
			for field in ["radius", "height", "clearance", "layer", "actions"]:
				if candidate.get(field) != original.get(field):
					push_error("%s/%s: incompatible %s" % [id, item.id, field])
					compatible = false
					break
			if not compatible:
				continue
		options.get_or_add(String(base.id), [base]).append(item)
	for choices: Array in options.values():
		choices.sort_custom(func(a, b): return a.id < b.id)
	return options


static func assign_definitions(records: Array, options: Dictionary) -> void:
	if options.is_empty():
		return
	for record: Dictionary in records:
		if not options.has(record.species):
			continue
		var choices: Array = options[record.species]
		var key: String = record.get("key", record.get("id", record.get("candidate", "")))
		var selected: Species = choices[hash([key]) % choices.size()]
		if selected.id != selected.body_key():
			record.definition_id = String(selected.id)


func actor_recipe(record: Dictionary, original: Dictionary) -> Dictionary:
	if not record.has("definition_id"):
		return original
	var item := member(record.definition_id)
	if item is Animal:
		var recipe := original.duplicate()
		recipe.stride = item.stride
		recipe.radius = item.radius_m
		return recipe
	return item.row()


func roster(placements_only := false) -> Dictionary:
	var result := environment.duplicate(true)
	for group in ["trees", "animals", "monsters"]:
		var entries := {}
		for item: Species in get(group):
			if placements_only and item.body_key() != item.id:
				continue
			var key := String(item.id)
			if id == &"meadow":
				entries[key] = [key] if item.variants.is_empty() else Array(item.variant_ids())
			elif item is Animal:
				entries[key] = {"radius": item.radius_m, "height": item.height_m,
						"stride": item.stride, "source": item.model.resource_path,
						"actions": item.forest_actions.duplicate()}
			else:
				entries[key] = item.row()
		result[group] = entries
	return result
