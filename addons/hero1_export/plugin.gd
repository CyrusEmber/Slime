@tool
extends EditorPlugin

# production/.gdignore also excludes these files from preset include filters.
class AssemblyExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "Hero1Assembly"

	func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
		const Files := preload("res://addons/hero1_export/files.gd")
		var parts := {}
		for part: String in Files.SOURCES:
			var selected := Files.resolve(part)
			if selected.is_empty():
				push_error("Invalid Hero1 source for " + part)
				return
			parts[part] = selected
			var files := {"part.json": selected.folder + "part.json"}
			if selected.batched:
				files["runtime.json"] = selected.manifest
				files["runtime.glb"] = selected.file
			else:
				files["model.glb"] = selected.file
			for file in files:
				var source: String = files[file]
				var data := FileAccess.get_file_as_bytes(source)
				if data.is_empty():
					push_error("Missing Hero1 file: " + source)
					return
				add_file(Files.ASSETS + part + "/" + file, data, false)
		if Files.prepare_for_play() and not Files.prebuilt_path(parts, true).is_empty():
			for file in ["pilgrim.json", "pilgrim.res"]:
				add_file(Files.ASSETS + file, FileAccess.get_file_as_bytes(Files.PREBUILT + file), false)


var assembly := AssemblyExport.new()


func _build() -> bool:
	preload("res://addons/hero1_export/files.gd").prepare_for_play()
	return true


func _enter_tree() -> void:
	add_export_plugin(assembly)


func _exit_tree() -> void:
	remove_export_plugin(assembly)
