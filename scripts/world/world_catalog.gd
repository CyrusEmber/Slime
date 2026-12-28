@tool
extends Resource

const SpeciesDef := preload("res://scripts/world/species_def.gd")
const Animal := preload("res://scripts/world/animal_def.gd")
const Biome := preload("res://scripts/world/biome_def.gd")
const World := preload("res://scripts/world/world_def.gd")
const Forms := preload("res://scripts/slime_forms/form_table.gd")

@export var species: Array[SpeciesDef] = []
@export var biomes: Array[Biome]
@export var mainland: World
@export var player_forms: Forms


func meadow_recipes() -> Dictionary:
	var recipes := {}
	for definition in species:
		if definition is Animal:
			recipes[String(definition.id)] = definition.resolve_recipe()
	return recipes


func get_species(id: StringName) -> SpeciesDef:
	for entry in species:
		if entry.id == id:
			return entry
	return null
