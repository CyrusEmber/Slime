extends RefCounted

const SOURCES := {
	"assembly": "res://production/models/hero1/assembly/latest/",
	"vespers": "res://production/models/hero1/parts/vespers/latest/",
}
const RUNTIME := "res://production/runtime/hero1/"
const ASSETS := "res://assets/models/hero1/"


## A board preview remains the source of identity. A packaged game only needs
## the selected GLB, the original revision/index and the batching manifest.
static func resolve(part: String) -> Dictionary:
	var editor := OS.has_feature("editor") and FileAccess.file_exists(SOURCES[part] + "revision.json")
	var folder: String = SOURCES[part] if editor else ASSETS + part + "/"
	var derived := RUNTIME + part if editor else folder + "runtime"
	return select_files(part, folder, derived)


static func select_files(part: String, folder: String, derived: String) -> Dictionary:
	var marker = JSON.parse_string(FileAccess.get_file_as_string(folder + "revision.json"))
	var preview = JSON.parse_string(FileAccess.get_file_as_string(folder + "preview.json"))
	if not marker or not preview or not String(preview.source).ends_with(
			"/" + part + "/" + marker.version + "/model.blend"):
		return {}
	var entry: Dictionary = preview.files.center
	var source := folder + String(entry.file)
	var original := FileAccess.file_exists(source)
	if original and FileAccess.get_sha256(source) != entry.sha256:
		push_error("Hero1 source changed during loading: " + source)
		return {}
	var result := {"folder": folder, "source": preview.source, "version": marker.version,
			"digest": entry.sha256, "file": source, "meshes": int(entry.meshes), "batched": false}
	if FileAccess.file_exists(derived + ".json") and FileAccess.file_exists(derived + ".glb"):
		var index = JSON.parse_string(FileAccess.get_file_as_string(derived + ".json"))
		if index is Dictionary and index.get("runtime") is Dictionary \
				and int(index.runtime.get("meshes", 0)) > 0 and index.get("source_sha256") == entry.sha256 \
				and FileAccess.get_sha256(derived + ".glb") == index.get("sha256"):
			result.file = derived + ".glb"
			result.meshes = int(index.runtime.meshes)
			result.batched = true
			result.manifest = derived + ".json"
			return result
	if not original:
		push_error("Missing or invalid Hero1 runtime GLB: " + part)
		return {}
	push_warning("Using original Hero1 " + part + ". Rebuild with python tools/hero1_runtime.py")
	return result
