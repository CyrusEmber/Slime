extends SceneTree

const CATALOG := preload("res://data/world/catalog.tres")
var failures := 0


func check(ok: bool, context: String) -> void:
	if not ok:
		push_error(context)
		failures += 1


func _initialize() -> void:
	var ids := {}
	for resource in CATALOG.species:
		check(not ids.has(resource.id) and not resource.id.is_empty(), resource.resource_path)
		ids[resource.id] = resource
		var variants := {}
		for entry in resource.variants:
			check(not variants.has(entry.id) and not entry.id.is_empty(), resource.resource_path)
			variants[entry.id] = true
	for biome in CATALOG.biomes:
		_check_aliases(biome)
		var roster := biome.roster()
		for kind in ["trees", "animals", "monsters"]:
			check(roster[kind].size() == biome.get(kind).size(), biome.resource_path)
			for item in biome.get(kind):
				check(ids.get(item.id) == item and item.kind + "s" == kind, item.resource_path)
	var recipes := CATALOG.meadow_recipes()
	for key in recipes:
		var recipe: Dictionary = recipes[key]
		check(recipe.model != null and recipe.radius > 0 and recipe.shape.height > 0, key)
		check(not recipe.has("predator") or recipes.has(recipe.predator), key)
	for rule in CATALOG.mainland.wildlife:
		check(recipes.has_all(rule.pair), rule.id)
	for pairs in CATALOG.mainland.pairs.values():
		for pair in pairs:
			check(recipes.has_all(pair), str(pair))
	var bear := CATALOG.get_species(&"brown_bear").duplicate()
	bear.set("traits/radius", 1.25)
	check(bear.row().radius == 1.25 and CATALOG.get_species(&"brown_bear").row().radius != 1.25,
			"Inspector fields must update the local recipe only")
	var args := OS.get_cmdline_user_args()
	if args.size() == 1:
		var path := args[0].path_join("bear.tres")
		check(ResourceSaver.save(bear, path) == OK, "save")
		var reloaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		check(reloaded.row() == bear.row(), "round trip")
	print("PASS_WORLD_CATALOG=", failures == 0)
	quit(0 if failures == 0 else 1)


func _check_aliases(biome: Resource) -> void:
	var copy: Resource = biome.duplicate()
	for group in ["trees", "animals", "monsters"]:
		var entries: Array = biome.get(group).duplicate()
		copy.set(group, entries)
		for source in biome.get(group):
			if source.body_key() != source.id:
				continue
			var alias: Resource = source.duplicate()
			alias.body_id = source.id
			alias.id = "probe_" + String(source.id)
			entries.append(alias)
	var options: Dictionary = copy.placement_options()
	check(copy.roster(true) == biome.roster(true), "same placement rules " + str(biome.id))
	for source in biome.trees + biome.animals + biome.monsters:
		if source.body_key() != source.id:
			continue
		var records := []
		for i in 64:
			records.append({"key": str(i), "species": String(source.id)})
		copy.assign_definitions(records, options)
		var reversed := records.duplicate(true)
		reversed.reverse()
		for record in reversed:
			record.erase("definition_id")
		copy.assign_definitions(reversed, options)
		reversed.reverse()
		check(records == reversed, "order independent " + str(source.id))
		var expected := "probe_" + String(source.id)
		check(records.any(func(row): return row.get("definition_id") == expected), expected)
