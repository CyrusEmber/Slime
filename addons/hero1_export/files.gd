extends RefCounted

const SOURCES := {
	"assembly": "res://production/models/hero1/assembly/",
	"vespers": "res://production/models/hero1/parts/vespers/",
}
const RUNTIME := "res://production/runtime/hero1/"
const ASSETS := "res://assets/models/hero1/"


## Review snapshots are local. A clean checkout and a packaged game both
## identify the adopted mesh by its part profile and runtime manifest.
static func resolve(part: String) -> Dictionary:
	var editor := OS.has_feature("editor") and FileAccess.file_exists(SOURCES[part] + "part.json")
	var folder: String = SOURCES[part] if editor else ASSETS + part + "/"
	var derived := RUNTIME + part if editor else folder + "runtime"
	return select_files(part, folder, derived)


static func select_files(part: String, folder: String, derived: String) -> Dictionary:
	var profile = JSON.parse_string(FileAccess.get_file_as_string(folder + "part.json"))
	if not profile is Dictionary or not profile.get("current") or not profile.get("exports"):
		return {}
	var entry: Dictionary = profile.exports.center
	var source := folder + String(entry.file)
	var original := FileAccess.file_exists(source)
	if original and FileAccess.get_sha256(source) != entry.sha256:
		push_error("Hero1 source changed during loading: " + source)
		return {}
	var result := {"folder": folder, "source": folder + "part.json", "version": profile.current,
			"digest": entry.sha256, "file": source, "batched": false}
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
	# The optional intermediate has no mesh count in the part profile.
	var file := FileAccess.open(source, FileAccess.READ)
	file.seek(12)
	var size := file.get_32()
	if file.get_32() != 0x4e4f534a or size > file.get_length() - 20:
		return {}
	var header = JSON.parse_string(file.get_buffer(size).get_string_from_utf8())
	if not header is Dictionary or not header.get("meshes"):
		return {}
	result.meshes = header.meshes.size()
	push_warning("Using original Hero1 " + part + ". Rebuild with python tools/hero1_runtime.py --part " + part)
	return result
