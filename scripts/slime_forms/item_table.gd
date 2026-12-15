extends RefCounted

const Item := preload("res://scripts/slime_forms/item_data.gd")
const DIRECTORY := "res://data/items"
const COURSE_ITEMS := ["water", "stone", "clay", "fired_shell"]


## Keep duplicate rows until catalog validation so a collision cannot overwrite an item.
static func read_rows(folder := DIRECTORY) -> Array:
	var rows := []
	var names := ResourceLoader.list_directory(folder)
	names.sort()
	for name in names:
		var path := folder.path_join(name)
		if name.ends_with("/"):
			rows.append_array(read_rows(path.trim_suffix("/")))
		elif name.get_extension() == "tres":
			var item := load(path) as Item
			if item == null:
				push_error("Expected a SlimeItemData resource at " + path)
				return [path]
			rows.append(item.to_row())
	return rows


## Standalone physics courses use the four basic shapes without island models.
static func course_items() -> Dictionary:
	var items := {}
	for row in read_rows(DIRECTORY.path_join("shared")):
		if not row is Dictionary or row.id not in COURSE_ITEMS:
			continue
		if items.has(row.id) or not row.has("tint"):
			push_error("Duplicate or uncolored course item: " + row.id)
			return {}
		row.color = row.tint
		row.erase("model_id")
		items[row.id] = row
	return items
