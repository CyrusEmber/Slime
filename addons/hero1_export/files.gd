extends RefCounted

const SOURCES := {
	"assembly": "res://production/models/hero1/assembly/",
	"vespers": "res://production/models/hero1/parts/vespers/",
}
const RUNTIME := "res://production/runtime/hero1/"
const ASSETS := "res://assets/models/hero1/"
const PREBUILT := "res://production/.local/hero1/prebuilt/"
const RECIPE := [
	"scripts/hero1/hero1_assembly.gd", "scripts/hero1/hero1_cloth.gd", "scripts/hero1/hero1_vespers.gd",
	"scripts/hero1/hero1_necklace.gd", "scripts/hero1/hero1_shadow.gd", "scripts/hero1/hero1_prebuilt.gd",
	"assets/textures/hero1/pauldron_inlay.res", "tools/prebuild_hero1.gd",
]


static func build_key(parts: Dictionary) -> String:
	var inputs := [1, Engine.get_version_info().hex]
	for id in SOURCES:
		var part: Dictionary = parts[id]
		inputs.append([id, part.version, part.digest, part.get("runtime_digest", "")])
	return JSON.stringify(inputs).sha256_text()


static func recipe_key() -> String:
	var hashes := [Engine.get_version_info().hex]
	for file in RECIPE:
		hashes.append(FileAccess.get_sha256("res://" + file))
	for id in SOURCES:
		hashes.append(FileAccess.get_sha256(SOURCES[id] + "part.json"))
		var manifest := RUNTIME + String(id) + ".json"
		hashes.append(FileAccess.get_sha256(manifest) if FileAccess.file_exists(manifest) else "")
	return JSON.stringify(hashes).sha256_text()


## The editor only reads the small inputs here. The game still checks both
## source digests and the native resource before using it.
static func prepare_for_play() -> bool:
	var index := PREBUILT + "pilgrim.json"
	if FileAccess.file_exists(index) and FileAccess.file_exists(PREBUILT + "pilgrim.res"):
		var data = JSON.parse_string(FileAccess.get_file_as_string(index))
		if data is Dictionary and data.get("recipe") == recipe_key():
			return true
	var output := []
	var exit_code := OS.execute(OS.get_executable_path(), ["--headless", "--path",
			ProjectSettings.globalize_path("res://"), "--script", "res://tools/prebuild_hero1.gd"], output, true, false)
	if exit_code != 0:
		push_warning("Hero1 prebuild failed. Using the verified GLB fallback. " + str(output))
		return false
	return true


static func prebuilt_path(parts: Dictionary, local: bool) -> String:
	var base := PREBUILT if local else ASSETS
	var index := base + "pilgrim.json"
	var path := base + "pilgrim.res"
	if not FileAccess.file_exists(index) or not FileAccess.file_exists(path):
		return ""
	var data = JSON.parse_string(FileAccess.get_file_as_string(index))
	if not data is Dictionary or data.get("key") != build_key(parts) \
			or (local and data.get("recipe") != recipe_key()) or data.get("sha256") != FileAccess.get_sha256(path):
		return ""
	return path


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
			result.runtime_digest = index.sha256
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
