extends "res://scripts/gen/model_read.gd"
## Load the offline fit first. The importer is a fallback for clean checkouts.
const Files := preload("res://addons/hero1_export/files.gd")
var preassembled := false


class Anchor extends Node3D:
	var presentation: RefCounted
	var wind_receiver: Node:
		get:
			return presentation.visual.wind_receiver if presentation and presentation.visual else null


func decode() -> Dictionary:
	preassembled = false
	var result := {"hero": load("res://scripts/hero1.gd")}
	var args := OS.get_cmdline_user_args()
	if not (OS.is_debug_build() and (args.has("--hero1-finish") or args.has("--hero1-shoulders"))):
		result.merge(_parts())
	return result


func _parts() -> Dictionary:
	var parts := {}
	for id in ["assembly", "vespers"]:
		var selected := Files.resolve(id)
		if selected.is_empty():
			return {}
		parts[id] = selected
	var native := Files.prebuilt_path(parts, OS.has_feature("editor"))
	if not native.is_empty():
		var fit := ResourceLoader.load(native, "Resource", ResourceLoader.CACHE_MODE_IGNORE)
		if fit and fit.get_meta("key", "") == Files.build_key(parts):
			preassembled = true
			return {"fit": fit}
	var result := {}
	for id in parts:
		var selected: Dictionary = parts[id]
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(selected.file, state) != OK:
			return {}
		result[id] = {"selected": selected, "doc": doc, "state": state}
	return result


func build(data: Dictionary) -> Node3D:
	var hero: Node3D = data.hero.new()
	hero.prepared = data
	return hero
